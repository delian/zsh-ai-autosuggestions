use async_trait::async_trait;
use futures_util::Stream;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::time::{Duration, SystemTime};
use tracing::{debug, error, info, warn};

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext, ChatMessage, Choice};
use super::{AIProvider, ProviderCapabilities, ProviderConfig, ProviderHealthInfo, ProviderHealth};

/// Anthropic provider configuration
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AnthropicConfig {
    pub api_key: String,
    pub base_url: String,
    pub model: String,
    pub max_tokens: u32,
    pub timeout_seconds: u64,
    pub max_retries: u32,
}

impl Default for AnthropicConfig {
    fn default() -> Self {
        Self {
            api_key: String::new(),
            base_url: "https://api.anthropic.com".to_string(),
            model: "claude-3-haiku-20240307".to_string(),
            max_tokens: 100,
            timeout_seconds: 30,
            max_retries: 3,
        }
    }
}

impl ProviderConfig for AnthropicConfig {
    fn validate(&self) -> Result<(), String> {
        if self.api_key.is_empty() {
            return Err("Anthropic API key is required".to_string());
        }
        
        if !self.api_key.starts_with("sk-ant-") {
            return Err("Anthropic API key must start with 'sk-ant-'".to_string());
        }
        
        if self.base_url.is_empty() {
            return Err("Anthropic base URL is required".to_string());
        }
        
        if self.model.is_empty() {
            return Err("Anthropic model is required".to_string());
        }
        
        if self.max_tokens == 0 || self.max_tokens > 4096 {
            return Err("Anthropic max_tokens must be between 1 and 4096".to_string());
        }
        
        if self.timeout_seconds == 0 || self.timeout_seconds > 300 {
            return Err("Anthropic timeout must be between 1 and 300 seconds".to_string());
        }
        
        Ok(())
    }
    
    fn get_provider_name(&self) -> &str {
        "anthropic"
    }
    
    fn is_configured(&self) -> bool {
        !self.api_key.is_empty() && !self.model.is_empty()
    }
}

/// Anthropic API request format
#[derive(Debug, Serialize)]
struct AnthropicRequest {
    model: String,
    max_tokens: u32,
    messages: Vec<AnthropicMessage>,
    system: Option<String>,
    stream: bool,
}

/// Anthropic message format
#[derive(Debug, Serialize, Deserialize)]
struct AnthropicMessage {
    role: String,
    content: String,
}

/// Anthropic API response format
#[derive(Debug, Deserialize)]
struct AnthropicResponse {
    content: Vec<AnthropicContent>,
    #[serde(default)]
    stop_reason: Option<String>,
    #[serde(default)]
    usage: Option<AnthropicUsage>,
}

/// Anthropic content block
#[derive(Debug, Deserialize)]
struct AnthropicContent {
    #[serde(rename = "type")]
    content_type: String,
    text: String,
}

/// Anthropic usage statistics
#[derive(Debug, Deserialize)]
struct AnthropicUsage {
    input_tokens: u32,
    output_tokens: u32,
}

/// Anthropic streaming response
#[derive(Debug, Deserialize)]
struct AnthropicStreamResponse {
    #[serde(rename = "type")]
    event_type: String,
    #[serde(default)]
    delta: Option<AnthropicDelta>,
    #[serde(default)]
    content_block: Option<AnthropicContent>,
}

/// Anthropic streaming delta
#[derive(Debug, Deserialize)]
struct AnthropicDelta {
    #[serde(rename = "type")]
    delta_type: String,
    text: String,
}

/// Anthropic provider implementation
pub struct AnthropicProvider {
    config: AnthropicConfig,
    client: Client,
    metrics: HashMap<String, serde_json::Value>,
}

impl AnthropicProvider {
    /// Create a new Anthropic provider
    pub fn new(config: AnthropicConfig) -> Result<Self, DaemonError> {
        config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("Anthropic config validation failed: {}", e)))?;
        
        let client = Client::builder()
            .timeout(Duration::from_secs(config.timeout_seconds))
            .build()
            .map_err(|e| DaemonError::ApiError(format!("Failed to create Anthropic HTTP client: {}", e)))?;
        
        Ok(Self {
            config,
            client,
            metrics: HashMap::new(),
        })
    }
    
    /// Build messages for Anthropic API
    fn build_messages(&self, context: &CommandContext) -> (Option<String>, Vec<AnthropicMessage>) {
        let system_message = "You are a helpful assistant that completes shell commands. Given the context and command prefix, suggest the most likely command completion. Return only the completion text without explanation.".to_string();
        
        let context_str = self.format_context(context);
        let user_message = AnthropicMessage {
            role: "user".to_string(),
            content: format!("Context: {}\nCommand prefix: {}\nComplete this command:", context_str, context.prefix),
        };
        
        (Some(system_message), vec![user_message])
    }
    
    /// Format context for Anthropic API
    fn format_context(&self, context: &CommandContext) -> String {
        let mut context_str = format!("Current directory: {}\n", context.cwd.display());
        
        if !context.history.is_empty() {
            context_str.push_str("Recent commands:\n");
            for (i, cmd) in context.history.iter().enumerate() {
                context_str.push_str(&format!("  {}: {}\n", i + 1, cmd));
            }
        }
        
        if !context.env_vars.is_empty() {
            context_str.push_str("Environment variables:\n");
            for (key, value) in &context.env_vars {
                context_str.push_str(&format!("  {}={}\n", key, value));
            }
        }
        
        if let Some(git) = &context.git_status {
            context_str.push_str("Git status:\n");
            if let Some(branch) = &git.branch {
                context_str.push_str(&format!("  Branch: {}\n", branch));
            }
            context_str.push_str(&format!("  Has changes: {}\n", git.has_changes));
            context_str.push_str(&format!("  Has staged: {}\n", git.has_staged));
        }
        
        context_str
    }
    
    /// Execute Anthropic API request with error handling
    async fn execute_request(&self, request: &AnthropicRequest) -> Result<AnthropicResponse, DaemonError> {
        debug!("Sending Anthropic completion request for model: {}", request.model);
        
        let response = self.client
            .post(&format!("{}/v1/messages", self.config.base_url))
            .header("x-api-key", &self.config.api_key)
            .header("anthropic-version", "2023-06-01")
            .header("Content-Type", "application/json")
            .json(request)
            .send()
            .await
            .map_err(|e| {
                error!("Anthropic API request failed: {}", e);
                if e.is_timeout() {
                    DaemonError::ApiError("Anthropic API request timed out".to_string())
                } else if e.is_connect() {
                    DaemonError::ApiError("Failed to connect to Anthropic API".to_string())
                } else {
                    DaemonError::ApiError(format!("Anthropic API request failed: {}", e))
                }
            })?;
        
        let status = response.status();
        if !status.is_success() {
            let error_text = response.text().await.unwrap_or_default();
            error!("Anthropic API returned error {}: {}", status, error_text);
            
            return Err(match status.as_u16() {
                401 => DaemonError::ApiError("Anthropic API authentication failed - check API key".to_string()),
                403 => DaemonError::ApiError("Anthropic API access forbidden - check API key permissions".to_string()),
                429 => DaemonError::ApiError("Anthropic API rate limit exceeded - please try again later".to_string()),
                500..=599 => DaemonError::ApiError(format!("Anthropic API server error ({}): {}", status, error_text)),
                _ => DaemonError::ApiError(format!("Anthropic API request failed with status {}: {}", status, error_text)),
            });
        }
        
        let anthropic_response: AnthropicResponse = response
            .json()
            .await
            .map_err(|e| {
                error!("Failed to parse Anthropic API response: {}", e);
                DaemonError::ApiError(format!("Failed to parse Anthropic API response: {}", e))
            })?;
        
        debug!("Anthropic API request completed successfully");
        Ok(anthropic_response)
    }
    
    /// Convert Anthropic response to standard CompletionResponse
    fn convert_response(&self, anthropic_response: AnthropicResponse) -> Result<CompletionResponse, DaemonError> {
        if let Some(content) = anthropic_response.content.first() {
            if content.content_type == "text" {
                let suggestion = content.text.trim().to_string();
                if suggestion.is_empty() {
                    return Err(DaemonError::ApiError("Anthropic returned empty suggestion".to_string()));
                }
                
                info!("Anthropic generated suggestion: {}", suggestion);
                
                return Ok(CompletionResponse {
                    choices: vec![Choice {
                        message: Some(ChatMessage {
                            role: "assistant".to_string(),
                            content: suggestion,
                        }),
                        delta: None,
                        finish_reason: anthropic_response.stop_reason,
                    }],
                    usage: anthropic_response.usage.map(|u| crate::types::Usage {
                        prompt_tokens: u.input_tokens,
                        completion_tokens: u.output_tokens,
                        total_tokens: u.input_tokens + u.output_tokens,
                    }),
                });
            }
        }
        
        Err(DaemonError::ApiError("No text content found in Anthropic response".to_string()))
    }
}

#[async_trait]
impl AIProvider for AnthropicProvider {
    fn provider_name(&self) -> &str {
        "anthropic"
    }
    
    fn capabilities(&self) -> ProviderCapabilities {
        ProviderCapabilities {
            supports_streaming: true,
            supports_context: true,
            max_context_length: Some(200000), // Claude has a large context window
            max_tokens: Some(self.config.max_tokens),
            supports_system_messages: true,
            is_local: false,
            requires_api_key: true,
        }
    }
    
    fn is_configured(&self) -> bool {
        self.config.is_configured()
    }
    
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        // Convert standard request to Anthropic format
        let (system, messages) = if !request.messages.is_empty() {
            let system_msg = request.messages.iter()
                .find(|m| m.role == "system")
                .map(|m| m.content.clone());
            
            let user_messages: Vec<AnthropicMessage> = request.messages.iter()
                .filter(|m| m.role != "system")
                .map(|m| AnthropicMessage {
                    role: m.role.clone(),
                    content: m.content.clone(),
                })
                .collect();
            
            (system_msg, user_messages)
        } else {
            (None, vec![])
        };
        
        let anthropic_request = AnthropicRequest {
            model: request.model,
            max_tokens: request.max_tokens,
            messages,
            system,
            stream: false,
        };
        
        let mut last_error = None;
        
        for attempt in 0..=self.config.max_retries {
            match self.execute_request(&anthropic_request).await {
                Ok(response) => return self.convert_response(response),
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Don't retry on authentication or client errors
                    if matches!(e, DaemonError::ApiError(ref msg) if msg.contains("authentication") || msg.contains("forbidden")) {
                        break;
                    }
                    
                    if attempt < self.config.max_retries {
                        let delay = Duration::from_millis(100 * (2_u64.pow(attempt)));
                        warn!("Anthropic request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        tokio::time::sleep(delay).await;
                    }
                }
            }
        }
        
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("Anthropic request failed with unknown error".to_string())))
    }
    
    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        use futures_util::stream::StreamExt;
        
        debug!("Starting Anthropic streaming completion request");
        
        // Convert standard request to Anthropic format
        let (system, messages) = if !request.messages.is_empty() {
            let system_msg = request.messages.iter()
                .find(|m| m.role == "system")
                .map(|m| m.content.clone());
            
            let user_messages: Vec<AnthropicMessage> = request.messages.iter()
                .filter(|m| m.role != "system")
                .map(|m| AnthropicMessage {
                    role: m.role.clone(),
                    content: m.content.clone(),
                })
                .collect();
            
            (system_msg, user_messages)
        } else {
            (None, vec![])
        };
        
        let anthropic_request = AnthropicRequest {
            model: request.model,
            max_tokens: request.max_tokens,
            messages,
            system,
            stream: true,
        };
        
        let response = self.client
            .post(&format!("{}/v1/messages", self.config.base_url))
            .header("x-api-key", &self.config.api_key)
            .header("anthropic-version", "2023-06-01")
            .header("Content-Type", "application/json")
            .json(&anthropic_request)
            .send()
            .await
            .map_err(|e| {
                error!("Anthropic streaming API request failed: {}", e);
                DaemonError::ApiError(format!("Anthropic streaming request failed: {}", e))
            })?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Anthropic streaming API request failed with status {}: {}", 
                status, 
                error_text
            )));
        }
        
        let stream = response.bytes_stream()
            .filter_map(|chunk_result| async move {
                match chunk_result {
                    Ok(bytes) => {
                        let chunk_str = String::from_utf8_lossy(&bytes);
                        
                        // Parse Server-Sent Events format
                        for line in chunk_str.lines() {
                            if line.starts_with("data: ") {
                                let data = &line[6..]; // Remove "data: " prefix
                                
                                if data == "[DONE]" {
                                    return None; // End of stream
                                }
                                
                                // Parse JSON chunk
                                match serde_json::from_str::<AnthropicStreamResponse>(data) {
                                    Ok(response) => {
                                        match response.event_type.as_str() {
                                            "content_block_delta" => {
                                                if let Some(delta) = response.delta {
                                                    if delta.delta_type == "text_delta" && !delta.text.is_empty() {
                                                        return Some(Ok(delta.text));
                                                    }
                                                }
                                            }
                                            "message_stop" => {
                                                return None; // End of stream
                                            }
                                            _ => {
                                                // Ignore other event types
                                            }
                                        }
                                    }
                                    Err(e) => {
                                        debug!("Failed to parse Anthropic streaming chunk: {}", e);
                                    }
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("Anthropic stream error: {}", e)))),
                }
            });
        
        Ok(Box::new(Box::pin(stream)))
    }
    
    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError> {
        let start_time = SystemTime::now();
        
        let health_request = AnthropicRequest {
            model: self.config.model.clone(),
            max_tokens: 1,
            messages: vec![AnthropicMessage {
                role: "user".to_string(),
                content: "test".to_string(),
            }],
            system: None,
            stream: false,
        };
        
        let result = tokio::time::timeout(
            Duration::from_secs(10),
            self.execute_request(&health_request)
        ).await;
        
        let latency = start_time.elapsed().ok();
        
        match result {
            Ok(Ok(_)) => Ok(ProviderHealthInfo {
                provider: "anthropic".to_string(),
                status: ProviderHealth::Healthy,
                latency,
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            }),
            Ok(Err(e)) => Ok(ProviderHealthInfo {
                provider: "anthropic".to_string(),
                status: ProviderHealth::Unhealthy,
                latency,
                last_check: SystemTime::now(),
                error_message: Some(e.to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
            Err(_) => Ok(ProviderHealthInfo {
                provider: "anthropic".to_string(),
                status: ProviderHealth::Unhealthy,
                latency: Some(Duration::from_secs(10)),
                last_check: SystemTime::now(),
                error_message: Some("Health check timed out".to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
        }
    }
    
    fn format_request(&self, context: &CommandContext) -> CompletionRequest {
        let (system, messages) = self.build_messages(context);
        
        let mut chat_messages = vec![];
        
        if let Some(system_content) = system {
            chat_messages.push(ChatMessage {
                role: "system".to_string(),
                content: system_content,
            });
        }
        
        for msg in messages {
            chat_messages.push(ChatMessage {
                role: msg.role,
                content: msg.content,
            });
        }
        
        CompletionRequest {
            model: self.config.model.clone(),
            messages: chat_messages,
            max_tokens: self.config.max_tokens,
            temperature: 0.3,
            stream: false,
        }
    }
    
    fn get_metrics(&self) -> HashMap<String, serde_json::Value> {
        let mut metrics = HashMap::new();
        metrics.insert("provider".to_string(), serde_json::Value::String("anthropic".to_string()));
        metrics.insert("model".to_string(), serde_json::Value::String(self.config.model.clone()));
        metrics.insert("max_tokens".to_string(), serde_json::Value::Number(self.config.max_tokens.into()));
        metrics.insert("base_url".to_string(), serde_json::Value::String(self.config.base_url.clone()));
        metrics.insert("timeout_seconds".to_string(), serde_json::Value::Number(self.config.timeout_seconds.into()));
        metrics
    }
    
    async fn reset(&self) -> Result<(), DaemonError> {
        // For Anthropic, reset just means clearing any cached state
        // Since we don't maintain persistent connections, there's nothing to reset
        info!("Anthropic provider reset completed");
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    #[test]
    fn test_anthropic_config_default() {
        let config = AnthropicConfig::default();
        assert_eq!(config.base_url, "https://api.anthropic.com");
        assert_eq!(config.model, "claude-3-haiku-20240307");
        assert_eq!(config.max_tokens, 100);
        assert_eq!(config.timeout_seconds, 30);
        assert_eq!(config.max_retries, 3);
        assert!(config.api_key.is_empty());
    }

    #[test]
    fn test_anthropic_config_validation() {
        let mut config = AnthropicConfig::default();
        
        // Empty API key should fail
        assert!(config.validate().is_err());
        
        // Invalid API key format should fail
        config.api_key = "invalid-key".to_string();
        assert!(config.validate().is_err());
        
        // Valid API key should pass
        config.api_key = "sk-ant-test123".to_string();
        assert!(config.validate().is_ok());
        
        // Invalid max_tokens should fail
        config.max_tokens = 0;
        assert!(config.validate().is_err());
        config.max_tokens = 5000;
        assert!(config.validate().is_err());
        
        // Valid max_tokens should pass
        config.max_tokens = 100;
        assert!(config.validate().is_ok());
        
        // Invalid timeout should fail
        config.timeout_seconds = 0;
        assert!(config.validate().is_err());
        config.timeout_seconds = 400;
        assert!(config.validate().is_err());
        
        // Valid timeout should pass
        config.timeout_seconds = 45;
        assert!(config.validate().is_ok());
    }

    #[test]
    fn test_anthropic_config_provider_config_trait() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        assert_eq!(config.get_provider_name(), "anthropic");
        assert!(config.is_configured());
        
        let empty_config = AnthropicConfig::default();
        assert!(!empty_config.is_configured());
    }

    #[test]
    fn test_anthropic_provider_creation() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "anthropic");
        assert!(provider.is_configured());
    }

    #[test]
    fn test_anthropic_provider_capabilities() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        let capabilities = provider.capabilities();
        
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert_eq!(capabilities.max_context_length, Some(200000));
        assert_eq!(capabilities.max_tokens, Some(100));
        assert!(capabilities.supports_system_messages);
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_format_context() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "npm install".to_string(),
            cwd: PathBuf::from("/home/user/project"),
            history: vec!["npm init".to_string(), "npm list".to_string()],
            env_vars: [("NODE_ENV".to_string(), "development".to_string())].into_iter().collect(),
            git_status: Some(crate::types::GitStatus {
                branch: Some("feature/new-feature".to_string()),
                has_changes: true,
                has_staged: true,
            }),
            timestamp: SystemTime::now(),
        };
        
        let formatted = provider.format_context(&context);
        
        assert!(formatted.contains("Current directory: /home/user/project"));
        assert!(formatted.contains("Recent commands:"));
        assert!(formatted.contains("npm init"));
        assert!(formatted.contains("npm list"));
        assert!(formatted.contains("Environment variables:"));
        assert!(formatted.contains("NODE_ENV=development"));
        assert!(formatted.contains("Git status:"));
        assert!(formatted.contains("Branch: feature/new-feature"));
        assert!(formatted.contains("Has changes: true"));
        assert!(formatted.contains("Has staged: true"));
    }

    #[test]
    fn test_build_messages() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "python -m".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let (system, messages) = provider.build_messages(&context);
        
        assert!(system.is_some());
        assert!(system.unwrap().contains("helpful assistant"));
        assert_eq!(messages.len(), 1);
        assert_eq!(messages[0].role, "user");
        assert!(messages[0].content.contains("python -m"));
        assert!(messages[0].content.contains("/home/user"));
    }

    #[test]
    fn test_format_request() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            model: "claude-3-sonnet-20240229".to_string(),
            max_tokens: 200,
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "curl -X POST".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let request = provider.format_request(&context);
        
        assert_eq!(request.model, "claude-3-sonnet-20240229");
        assert_eq!(request.max_tokens, 200);
        assert_eq!(request.temperature, 0.3);
        assert!(!request.stream);
        assert_eq!(request.messages.len(), 2); // system + user
        assert_eq!(request.messages[0].role, "system");
        assert_eq!(request.messages[1].role, "user");
        assert!(request.messages[1].content.contains("curl -X POST"));
    }

    #[test]
    fn test_get_metrics() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            model: "claude-3-opus-20240229".to_string(),
            max_tokens: 300,
            base_url: "https://api.anthropic.com".to_string(),
            timeout_seconds: 60,
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        let metrics = provider.get_metrics();
        
        assert_eq!(metrics.get("provider").unwrap(), &serde_json::Value::String("anthropic".to_string()));
        assert_eq!(metrics.get("model").unwrap(), &serde_json::Value::String("claude-3-opus-20240229".to_string()));
        assert_eq!(metrics.get("max_tokens").unwrap(), &serde_json::Value::Number(300.into()));
        assert_eq!(metrics.get("base_url").unwrap(), &serde_json::Value::String("https://api.anthropic.com".to_string()));
        assert_eq!(metrics.get("timeout_seconds").unwrap(), &serde_json::Value::Number(60.into()));
    }

    #[test]
    fn test_convert_response() {
        let config = AnthropicConfig {
            api_key: "sk-ant-test123".to_string(),
            ..Default::default()
        };
        
        let provider = AnthropicProvider::new(config).unwrap();
        
        let anthropic_response = AnthropicResponse {
            content: vec![AnthropicContent {
                content_type: "text".to_string(),
                text: "pip install requests".to_string(),
            }],
            stop_reason: Some("end_turn".to_string()),
            usage: Some(AnthropicUsage {
                input_tokens: 50,
                output_tokens: 10,
            }),
        };
        
        let converted = provider.convert_response(anthropic_response).unwrap();
        
        assert_eq!(converted.choices.len(), 1);
        assert!(converted.choices[0].message.is_some());
        assert_eq!(converted.choices[0].message.as_ref().unwrap().role, "assistant");
        assert_eq!(converted.choices[0].message.as_ref().unwrap().content, "pip install requests");
        assert_eq!(converted.choices[0].finish_reason, Some("end_turn".to_string()));
        assert!(converted.usage.is_some());
        assert_eq!(converted.usage.unwrap().total_tokens, 60);
    }
}
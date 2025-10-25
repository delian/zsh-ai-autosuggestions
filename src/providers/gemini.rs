use async_trait::async_trait;
use futures_util::Stream;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::time::{Duration, SystemTime};
use tracing::{debug, error, info, warn};

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext, ChatMessage, Choice};
use super::{AIProvider, ProviderCapabilities, ProviderConfig, ProviderHealthInfo, ProviderHealth};

/// Google Gemini provider configuration
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GeminiConfig {
    pub api_key: String,
    pub base_url: String,
    pub model: String,
    pub max_tokens: u32,
    pub timeout_seconds: u64,
    pub max_retries: u32,
    pub temperature: f32,
}

impl Default for GeminiConfig {
    fn default() -> Self {
        Self {
            api_key: String::new(),
            base_url: "https://generativelanguage.googleapis.com".to_string(),
            model: "gemini-pro".to_string(),
            max_tokens: 100,
            timeout_seconds: 30,
            max_retries: 3,
            temperature: 0.3,
        }
    }
}

impl ProviderConfig for GeminiConfig {
    fn validate(&self) -> Result<(), String> {
        if self.api_key.is_empty() {
            return Err("Gemini API key is required".to_string());
        }
        
        if !self.api_key.starts_with("AIza") {
            return Err("Gemini API key must start with 'AIza'".to_string());
        }
        
        if self.base_url.is_empty() {
            return Err("Gemini base URL is required".to_string());
        }
        
        if self.model.is_empty() {
            return Err("Gemini model is required".to_string());
        }
        
        if self.max_tokens == 0 || self.max_tokens > 8192 {
            return Err("Gemini max_tokens must be between 1 and 8192".to_string());
        }
        
        if self.temperature < 0.0 || self.temperature > 2.0 {
            return Err("Gemini temperature must be between 0.0 and 2.0".to_string());
        }
        
        if self.timeout_seconds == 0 || self.timeout_seconds > 300 {
            return Err("Gemini timeout must be between 1 and 300 seconds".to_string());
        }
        
        Ok(())
    }
    
    fn get_provider_name(&self) -> &str {
        "gemini"
    }
    
    fn is_configured(&self) -> bool {
        !self.api_key.is_empty() && !self.model.is_empty()
    }
}

/// Gemini API request format
#[derive(Debug, Serialize)]
struct GeminiRequest {
    contents: Vec<GeminiContent>,
    #[serde(rename = "generationConfig")]
    generation_config: GeminiGenerationConfig,
}

/// Gemini content structure
#[derive(Debug, Serialize)]
struct GeminiContent {
    parts: Vec<GeminiPart>,
    role: Option<String>,
}

/// Gemini part structure
#[derive(Debug, Serialize)]
struct GeminiPart {
    text: String,
}

/// Gemini generation configuration
#[derive(Debug, Serialize)]
struct GeminiGenerationConfig {
    temperature: f32,
    #[serde(rename = "maxOutputTokens")]
    max_output_tokens: u32,
    #[serde(rename = "stopSequences")]
    stop_sequences: Vec<String>,
}

/// Gemini API response format
#[derive(Debug, Deserialize)]
struct GeminiResponse {
    candidates: Vec<GeminiCandidate>,
    #[serde(rename = "usageMetadata")]
    usage_metadata: Option<GeminiUsageMetadata>,
}

/// Gemini candidate structure
#[derive(Debug, Deserialize)]
struct GeminiCandidate {
    content: GeminiResponseContent,
    #[serde(rename = "finishReason")]
    finish_reason: Option<String>,
}

/// Gemini response content
#[derive(Debug, Deserialize)]
struct GeminiResponseContent {
    parts: Vec<GeminiResponsePart>,
}

/// Gemini response part
#[derive(Debug, Deserialize)]
struct GeminiResponsePart {
    text: String,
}

/// Gemini usage metadata
#[derive(Debug, Deserialize)]
struct GeminiUsageMetadata {
    #[serde(rename = "promptTokenCount")]
    prompt_token_count: u32,
    #[serde(rename = "candidatesTokenCount")]
    candidates_token_count: u32,
    #[serde(rename = "totalTokenCount")]
    total_token_count: u32,
}

/// Gemini streaming response
#[derive(Debug, Deserialize)]
struct GeminiStreamResponse {
    candidates: Vec<GeminiCandidate>,
}

/// Gemini provider implementation
pub struct GeminiProvider {
    config: GeminiConfig,
    client: Client,
    metrics: HashMap<String, serde_json::Value>,
}

impl GeminiProvider {
    /// Create a new Gemini provider
    pub fn new(config: GeminiConfig) -> Result<Self, DaemonError> {
        config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("Gemini config validation failed: {}", e)))?;
        
        let client = Client::builder()
            .timeout(Duration::from_secs(config.timeout_seconds))
            .build()
            .map_err(|e| DaemonError::ApiError(format!("Failed to create Gemini HTTP client: {}", e)))?;
        
        Ok(Self {
            config,
            client,
            metrics: HashMap::new(),
        })
    }
    
    /// Build contents for Gemini API
    fn build_contents(&self, context: &CommandContext) -> Vec<GeminiContent> {
        let context_str = self.format_context(context);
        let prompt = format!(
            "You are a helpful assistant that completes shell commands. Given the context and command prefix, suggest the most likely command completion. Return only the completion text without explanation.\n\nContext: {}\nCommand prefix: {}\nComplete this command:",
            context_str,
            context.prefix
        );
        
        vec![GeminiContent {
            parts: vec![GeminiPart { text: prompt }],
            role: Some("user".to_string()),
        }]
    }
    
    /// Format context for Gemini API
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
    
    /// Execute Gemini API request with error handling
    async fn execute_request(&self, request: &GeminiRequest, stream: bool) -> Result<GeminiResponse, DaemonError> {
        debug!("Sending Gemini completion request for model: {}", self.config.model);
        
        let endpoint = if stream {
            format!("{}/v1beta/models/{}:streamGenerateContent", self.config.base_url, self.config.model)
        } else {
            format!("{}/v1beta/models/{}:generateContent", self.config.base_url, self.config.model)
        };
        
        let response = self.client
            .post(&endpoint)
            .query(&[("key", &self.config.api_key)])
            .header("Content-Type", "application/json")
            .json(request)
            .send()
            .await
            .map_err(|e| {
                error!("Gemini API request failed: {}", e);
                if e.is_timeout() {
                    DaemonError::ApiError("Gemini API request timed out".to_string())
                } else if e.is_connect() {
                    DaemonError::ApiError("Failed to connect to Gemini API".to_string())
                } else {
                    DaemonError::ApiError(format!("Gemini API request failed: {}", e))
                }
            })?;
        
        let status = response.status();
        if !status.is_success() {
            let error_text = response.text().await.unwrap_or_default();
            error!("Gemini API returned error {}: {}", status, error_text);
            
            return Err(match status.as_u16() {
                400 => DaemonError::ApiError(format!("Gemini API bad request: {}", error_text)),
                401 => DaemonError::ApiError("Gemini API authentication failed - check API key".to_string()),
                403 => DaemonError::ApiError("Gemini API access forbidden - check API key permissions".to_string()),
                429 => DaemonError::ApiError("Gemini API rate limit exceeded - please try again later".to_string()),
                500..=599 => DaemonError::ApiError(format!("Gemini API server error ({}): {}", status, error_text)),
                _ => DaemonError::ApiError(format!("Gemini API request failed with status {}: {}", status, error_text)),
            });
        }
        
        let gemini_response: GeminiResponse = response
            .json()
            .await
            .map_err(|e| {
                error!("Failed to parse Gemini API response: {}", e);
                DaemonError::ApiError(format!("Failed to parse Gemini API response: {}", e))
            })?;
        
        debug!("Gemini API request completed successfully");
        Ok(gemini_response)
    }
    
    /// Convert Gemini response to standard CompletionResponse
    fn convert_response(&self, gemini_response: GeminiResponse) -> Result<CompletionResponse, DaemonError> {
        if let Some(candidate) = gemini_response.candidates.first() {
            if let Some(part) = candidate.content.parts.first() {
                let suggestion = part.text.trim().to_string();
                if suggestion.is_empty() {
                    return Err(DaemonError::ApiError("Gemini returned empty suggestion".to_string()));
                }
                
                info!("Gemini generated suggestion: {}", suggestion);
                
                return Ok(CompletionResponse {
                    choices: vec![Choice {
                        message: Some(ChatMessage {
                            role: "assistant".to_string(),
                            content: suggestion,
                        }),
                        delta: None,
                        finish_reason: candidate.finish_reason.clone(),
                    }],
                    usage: gemini_response.usage_metadata.map(|u| crate::types::Usage {
                        prompt_tokens: u.prompt_token_count,
                        completion_tokens: u.candidates_token_count,
                        total_tokens: u.total_token_count,
                    }),
                });
            }
        }
        
        Err(DaemonError::ApiError("No content found in Gemini response".to_string()))
    }
}

#[async_trait]
impl AIProvider for GeminiProvider {
    fn provider_name(&self) -> &str {
        "gemini"
    }
    
    fn capabilities(&self) -> ProviderCapabilities {
        ProviderCapabilities {
            supports_streaming: true,
            supports_context: true,
            max_context_length: Some(32768), // Gemini Pro has a large context window
            max_tokens: Some(self.config.max_tokens),
            supports_system_messages: false, // Gemini uses a different format
            is_local: false,
            requires_api_key: true,
        }
    }
    
    fn is_configured(&self) -> bool {
        self.config.is_configured()
    }
    
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        // Convert standard request to Gemini format
        let contents = if !request.messages.is_empty() {
            request.messages.into_iter().map(|msg| {
                GeminiContent {
                    parts: vec![GeminiPart { text: msg.content }],
                    role: Some(if msg.role == "assistant" { "model".to_string() } else { msg.role }),
                }
            }).collect()
        } else {
            vec![]
        };
        
        let gemini_request = GeminiRequest {
            contents,
            generation_config: GeminiGenerationConfig {
                temperature: request.temperature,
                max_output_tokens: request.max_tokens,
                stop_sequences: vec!["\n".to_string(), "```".to_string()],
            },
        };
        
        let mut last_error = None;
        
        for attempt in 0..=self.config.max_retries {
            match self.execute_request(&gemini_request, false).await {
                Ok(response) => return self.convert_response(response),
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Don't retry on authentication or client errors
                    if matches!(e, DaemonError::ApiError(ref msg) if msg.contains("authentication") || msg.contains("forbidden")) {
                        break;
                    }
                    
                    if attempt < self.config.max_retries {
                        let delay = Duration::from_millis(100 * (2_u64.pow(attempt)));
                        warn!("Gemini request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        tokio::time::sleep(delay).await;
                    }
                }
            }
        }
        
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("Gemini request failed with unknown error".to_string())))
    }
    
    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        use futures_util::stream::StreamExt;
        
        debug!("Starting Gemini streaming completion request");
        
        // Convert standard request to Gemini format
        let contents = if !request.messages.is_empty() {
            request.messages.into_iter().map(|msg| {
                GeminiContent {
                    parts: vec![GeminiPart { text: msg.content }],
                    role: Some(if msg.role == "assistant" { "model".to_string() } else { msg.role }),
                }
            }).collect()
        } else {
            vec![]
        };
        
        let gemini_request = GeminiRequest {
            contents,
            generation_config: GeminiGenerationConfig {
                temperature: request.temperature,
                max_output_tokens: request.max_tokens,
                stop_sequences: vec!["\n".to_string(), "```".to_string()],
            },
        };
        
        let endpoint = format!("{}/v1beta/models/{}:streamGenerateContent", self.config.base_url, self.config.model);
        
        let response = self.client
            .post(&endpoint)
            .query(&[("key", &self.config.api_key)])
            .header("Content-Type", "application/json")
            .json(&gemini_request)
            .send()
            .await
            .map_err(|e| {
                error!("Gemini streaming API request failed: {}", e);
                DaemonError::ApiError(format!("Gemini streaming request failed: {}", e))
            })?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Gemini streaming API request failed with status {}: {}", 
                status, 
                error_text
            )));
        }
        
        let stream = response.bytes_stream()
            .filter_map(|chunk_result| async move {
                match chunk_result {
                    Ok(bytes) => {
                        let chunk_str = String::from_utf8_lossy(&bytes);
                        
                        // Parse each line as a separate JSON response
                        for line in chunk_str.lines() {
                            if line.trim().is_empty() {
                                continue;
                            }
                            
                            // Remove any data: prefix if present
                            let json_line = if line.starts_with("data: ") {
                                &line[6..]
                            } else {
                                line
                            };
                            
                            if json_line == "[DONE]" {
                                return None; // End of stream
                            }
                            
                            match serde_json::from_str::<GeminiStreamResponse>(json_line) {
                                Ok(response) => {
                                    if let Some(candidate) = response.candidates.first() {
                                        if let Some(part) = candidate.content.parts.first() {
                                            if !part.text.is_empty() {
                                                return Some(Ok(part.text.clone()));
                                            }
                                        }
                                    }
                                }
                                Err(e) => {
                                    debug!("Failed to parse Gemini streaming chunk: {}", e);
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("Gemini stream error: {}", e)))),
                }
            });
        
        Ok(Box::new(Box::pin(stream)))
    }
    
    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError> {
        let start_time = SystemTime::now();
        
        let health_request = GeminiRequest {
            contents: vec![GeminiContent {
                parts: vec![GeminiPart { text: "test".to_string() }],
                role: Some("user".to_string()),
            }],
            generation_config: GeminiGenerationConfig {
                temperature: 0.0,
                max_output_tokens: 1,
                stop_sequences: vec![],
            },
        };
        
        let result = tokio::time::timeout(
            Duration::from_secs(10),
            self.execute_request(&health_request, false)
        ).await;
        
        let latency = start_time.elapsed().ok();
        
        match result {
            Ok(Ok(_)) => Ok(ProviderHealthInfo {
                provider: "gemini".to_string(),
                status: ProviderHealth::Healthy,
                latency,
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            }),
            Ok(Err(e)) => Ok(ProviderHealthInfo {
                provider: "gemini".to_string(),
                status: ProviderHealth::Unhealthy,
                latency,
                last_check: SystemTime::now(),
                error_message: Some(e.to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
            Err(_) => Ok(ProviderHealthInfo {
                provider: "gemini".to_string(),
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
        let contents = self.build_contents(context);
        
        let messages = contents.into_iter().map(|content| {
            let text = content.parts.into_iter()
                .map(|part| part.text)
                .collect::<Vec<_>>()
                .join(" ");
            
            ChatMessage {
                role: content.role.unwrap_or_else(|| "user".to_string()),
                content: text,
            }
        }).collect();
        
        CompletionRequest {
            model: self.config.model.clone(),
            messages,
            max_tokens: self.config.max_tokens,
            temperature: self.config.temperature,
            stream: false,
        }
    }
    
    fn get_metrics(&self) -> HashMap<String, serde_json::Value> {
        let mut metrics = HashMap::new();
        metrics.insert("provider".to_string(), serde_json::Value::String("gemini".to_string()));
        metrics.insert("model".to_string(), serde_json::Value::String(self.config.model.clone()));
        metrics.insert("max_tokens".to_string(), serde_json::Value::Number(self.config.max_tokens.into()));
        metrics.insert("temperature".to_string(), serde_json::json!(self.config.temperature));
        metrics.insert("base_url".to_string(), serde_json::Value::String(self.config.base_url.clone()));
        metrics.insert("timeout_seconds".to_string(), serde_json::Value::Number(self.config.timeout_seconds.into()));
        metrics
    }
    
    async fn reset(&self) -> Result<(), DaemonError> {
        // For Gemini, reset just means clearing any cached state
        // Since we don't maintain persistent connections, there's nothing to reset
        info!("Gemini provider reset completed");
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    #[test]
    fn test_gemini_config_default() {
        let config = GeminiConfig::default();
        assert_eq!(config.base_url, "https://generativelanguage.googleapis.com");
        assert_eq!(config.model, "gemini-pro");
        assert_eq!(config.max_tokens, 100);
        assert_eq!(config.temperature, 0.3);
        assert_eq!(config.timeout_seconds, 30);
        assert_eq!(config.max_retries, 3);
        assert!(config.api_key.is_empty());
    }

    #[test]
    fn test_gemini_config_validation() {
        let mut config = GeminiConfig::default();
        
        // Empty API key should fail
        assert!(config.validate().is_err());
        
        // Invalid API key format should fail
        config.api_key = "invalid-key".to_string();
        assert!(config.validate().is_err());
        
        // Valid API key should pass
        config.api_key = "AIzaTest123".to_string();
        assert!(config.validate().is_ok());
        
        // Invalid max_tokens should fail
        config.max_tokens = 0;
        assert!(config.validate().is_err());
        config.max_tokens = 10000;
        assert!(config.validate().is_err());
        
        // Valid max_tokens should pass
        config.max_tokens = 100;
        assert!(config.validate().is_ok());
        
        // Invalid temperature should fail
        config.temperature = -1.0;
        assert!(config.validate().is_err());
        config.temperature = 3.0;
        assert!(config.validate().is_err());
        
        // Valid temperature should pass
        config.temperature = 0.7;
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
    fn test_gemini_config_provider_config_trait() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        assert_eq!(config.get_provider_name(), "gemini");
        assert!(config.is_configured());
        
        let empty_config = GeminiConfig::default();
        assert!(!empty_config.is_configured());
    }

    #[test]
    fn test_gemini_provider_creation() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "gemini");
        assert!(provider.is_configured());
    }

    #[test]
    fn test_gemini_provider_capabilities() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        let capabilities = provider.capabilities();
        
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert_eq!(capabilities.max_context_length, Some(32768));
        assert_eq!(capabilities.max_tokens, Some(100));
        assert!(!capabilities.supports_system_messages);
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_format_context() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "gcloud compute".to_string(),
            cwd: PathBuf::from("/home/user/project"),
            history: vec!["gcloud auth login".to_string(), "gcloud config list".to_string()],
            env_vars: [("GOOGLE_CLOUD_PROJECT".to_string(), "my-project".to_string())].into_iter().collect(),
            git_status: Some(crate::types::GitStatus {
                branch: Some("main".to_string()),
                has_changes: false,
                has_staged: false,
            }),
            timestamp: SystemTime::now(),
        };
        
        let formatted = provider.format_context(&context);
        
        assert!(formatted.contains("Current directory: /home/user/project"));
        assert!(formatted.contains("Recent commands:"));
        assert!(formatted.contains("gcloud auth login"));
        assert!(formatted.contains("gcloud config list"));
        assert!(formatted.contains("Environment variables:"));
        assert!(formatted.contains("GOOGLE_CLOUD_PROJECT=my-project"));
        assert!(formatted.contains("Git status:"));
        assert!(formatted.contains("Branch: main"));
        assert!(formatted.contains("Has changes: false"));
    }

    #[test]
    fn test_build_contents() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "terraform plan".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let contents = provider.build_contents(&context);
        
        assert_eq!(contents.len(), 1);
        assert_eq!(contents[0].role, Some("user".to_string()));
        assert_eq!(contents[0].parts.len(), 1);
        assert!(contents[0].parts[0].text.contains("helpful assistant"));
        assert!(contents[0].parts[0].text.contains("terraform plan"));
        assert!(contents[0].parts[0].text.contains("/home/user"));
    }

    #[test]
    fn test_format_request() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            model: "gemini-pro-vision".to_string(),
            max_tokens: 200,
            temperature: 0.5,
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "aws s3 cp".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let request = provider.format_request(&context);
        
        assert_eq!(request.model, "gemini-pro-vision");
        assert_eq!(request.max_tokens, 200);
        assert_eq!(request.temperature, 0.5);
        assert!(!request.stream);
        assert_eq!(request.messages.len(), 1);
        assert_eq!(request.messages[0].role, "user");
        assert!(request.messages[0].content.contains("aws s3 cp"));
    }

    #[test]
    fn test_get_metrics() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            model: "gemini-pro-vision".to_string(),
            max_tokens: 500,
            temperature: 0.8,
            base_url: "https://generativelanguage.googleapis.com".to_string(),
            timeout_seconds: 60,
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        let metrics = provider.get_metrics();
        
        assert_eq!(metrics.get("provider").unwrap(), &serde_json::Value::String("gemini".to_string()));
        assert_eq!(metrics.get("model").unwrap(), &serde_json::Value::String("gemini-pro-vision".to_string()));
        assert_eq!(metrics.get("max_tokens").unwrap(), &serde_json::Value::Number(500.into()));
        // Use approximate comparison for floating point values
        if let Some(temp_value) = metrics.get("temperature") {
            if let Some(temp_num) = temp_value.as_f64() {
                assert!((temp_num - 0.8).abs() < 0.001);
            } else {
                panic!("Temperature should be a number");
            }
        } else {
            panic!("Temperature metric should exist");
        }
        assert_eq!(metrics.get("base_url").unwrap(), &serde_json::Value::String("https://generativelanguage.googleapis.com".to_string()));
        assert_eq!(metrics.get("timeout_seconds").unwrap(), &serde_json::Value::Number(60.into()));
    }

    #[test]
    fn test_convert_response() {
        let config = GeminiConfig {
            api_key: "AIzaTest123".to_string(),
            ..Default::default()
        };
        
        let provider = GeminiProvider::new(config).unwrap();
        
        let gemini_response = GeminiResponse {
            candidates: vec![GeminiCandidate {
                content: GeminiResponseContent {
                    parts: vec![GeminiResponsePart {
                        text: "ls -la | grep .git".to_string(),
                    }],
                },
                finish_reason: Some("STOP".to_string()),
            }],
            usage_metadata: Some(GeminiUsageMetadata {
                prompt_token_count: 25,
                candidates_token_count: 8,
                total_token_count: 33,
            }),
        };
        
        let converted = provider.convert_response(gemini_response).unwrap();
        
        assert_eq!(converted.choices.len(), 1);
        assert!(converted.choices[0].message.is_some());
        assert_eq!(converted.choices[0].message.as_ref().unwrap().role, "assistant");
        assert_eq!(converted.choices[0].message.as_ref().unwrap().content, "ls -la | grep .git");
        assert_eq!(converted.choices[0].finish_reason, Some("STOP".to_string()));
        assert!(converted.usage.is_some());
        assert_eq!(converted.usage.unwrap().total_tokens, 33);
    }
}
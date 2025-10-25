use async_trait::async_trait;
use futures_util::Stream;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::time::{Duration, SystemTime};
use tracing::{debug, error, info, warn};

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext, ChatMessage, Choice};
use super::{AIProvider, ProviderCapabilities, ProviderConfig, ProviderHealthInfo, ProviderHealth};

/// Ollama provider configuration
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OllamaConfig {
    pub base_url: String,
    pub model: String,
    pub timeout_seconds: u64,
    pub max_retries: u32,
    pub is_local: bool,
    pub auth_token: Option<String>,
    pub context_window: Option<usize>,
    /// Available models for this Ollama instance
    pub available_models: Vec<String>,
    /// Connection timeout for initial connection
    pub connect_timeout_seconds: u64,
    /// Read timeout for streaming responses
    pub read_timeout_seconds: u64,
    /// Custom headers for authentication or other purposes
    pub custom_headers: HashMap<String, String>,
    /// Whether to verify SSL certificates (useful for self-signed certs)
    pub verify_ssl: bool,
    /// Temperature override for this provider
    pub temperature: Option<f32>,
    /// Max tokens override for this provider
    pub max_tokens: Option<u32>,
    /// Keep alive duration for connections (in seconds)
    pub keep_alive_seconds: Option<u64>,
    /// Number of threads to use for inference (local only)
    pub num_threads: Option<u32>,
    /// GPU layers to use (local only)
    pub num_gpu_layers: Option<u32>,
}

impl Default for OllamaConfig {
    fn default() -> Self {
        Self {
            base_url: "http://localhost:11434".to_string(),
            model: "codellama:7b".to_string(),
            timeout_seconds: 60,
            max_retries: 2,
            is_local: true,
            auth_token: None,
            context_window: Some(4096),
            available_models: vec![
                "codellama:7b".to_string(),
                "codellama:13b".to_string(),
                "codellama:34b".to_string(),
                "llama2:7b".to_string(),
                "llama2:13b".to_string(),
                "llama2:70b".to_string(),
                "mistral:7b".to_string(),
                "mixtral:8x7b".to_string(),
                "deepseek-coder:6.7b".to_string(),
                "starcoder2:7b".to_string(),
            ],
            connect_timeout_seconds: 10,
            read_timeout_seconds: 120,
            custom_headers: HashMap::new(),
            verify_ssl: true,
            temperature: None,
            max_tokens: None,
            keep_alive_seconds: Some(300), // 5 minutes
            num_threads: None,
            num_gpu_layers: None,
        }
    }
}

impl ProviderConfig for OllamaConfig {
    fn validate(&self) -> Result<(), String> {
        if self.base_url.is_empty() {
            return Err("Ollama base URL is required".to_string());
        }
        
        if !self.base_url.starts_with("http://") && !self.base_url.starts_with("https://") {
            return Err("Ollama base URL must start with http:// or https://".to_string());
        }
        
        if self.model.is_empty() {
            return Err("Ollama model is required".to_string());
        }
        
        // Validate model is in available models list if list is not empty
        if !self.available_models.is_empty() && !self.available_models.contains(&self.model) {
            return Err(format!(
                "Model '{}' is not in the available models list: {:?}",
                self.model, self.available_models
            ));
        }
        
        if self.timeout_seconds == 0 || self.timeout_seconds > 600 {
            return Err("Ollama timeout must be between 1 and 600 seconds".to_string());
        }
        
        if self.connect_timeout_seconds == 0 || self.connect_timeout_seconds > 60 {
            return Err("Ollama connect timeout must be between 1 and 60 seconds".to_string());
        }
        
        if self.read_timeout_seconds == 0 || self.read_timeout_seconds > 1800 {
            return Err("Ollama read timeout must be between 1 and 1800 seconds".to_string());
        }
        
        if let Some(context_window) = self.context_window {
            if context_window == 0 || context_window > 32768 {
                return Err("Ollama context window must be between 1 and 32768".to_string());
            }
        }
        
        if let Some(temperature) = self.temperature {
            if temperature < 0.0 || temperature > 2.0 {
                return Err("Ollama temperature must be between 0.0 and 2.0".to_string());
            }
        }
        
        if let Some(max_tokens) = self.max_tokens {
            if max_tokens == 0 || max_tokens > 8192 {
                return Err("Ollama max_tokens must be between 1 and 8192".to_string());
            }
        }
        
        if let Some(keep_alive) = self.keep_alive_seconds {
            if keep_alive > 3600 {
                return Err("Ollama keep_alive must not exceed 3600 seconds (1 hour)".to_string());
            }
        }
        
        if let Some(threads) = self.num_threads {
            if threads == 0 || threads > 64 {
                return Err("Ollama num_threads must be between 1 and 64".to_string());
            }
        }
        
        if let Some(gpu_layers) = self.num_gpu_layers {
            if gpu_layers > 100 {
                return Err("Ollama num_gpu_layers must not exceed 100".to_string());
            }
        }
        
        Ok(())
    }
    
    fn get_provider_name(&self) -> &str {
        "ollama"
    }
    
    fn is_configured(&self) -> bool {
        !self.base_url.is_empty() && !self.model.is_empty()
    }
}

impl OllamaConfig {
    /// Create configuration for a local Ollama instance
    pub fn for_local_instance(model: String) -> Self {
        Self {
            base_url: "http://localhost:11434".to_string(),
            model,
            is_local: true,
            auth_token: None,
            verify_ssl: false,
            timeout_seconds: 120,
            connect_timeout_seconds: 10,
            read_timeout_seconds: 180,
            ..Default::default()
        }
    }
    
    /// Create configuration for a remote Ollama instance
    pub fn for_remote_instance(base_url: String, model: String, auth_token: Option<String>) -> Self {
        Self {
            base_url,
            model,
            is_local: false,
            auth_token,
            verify_ssl: true,
            timeout_seconds: 60,
            connect_timeout_seconds: 10,
            read_timeout_seconds: 120,
            ..Default::default()
        }
    }
    
    /// Create configuration optimized for code completion
    pub fn for_code_completion() -> Self {
        Self {
            model: "codellama:7b".to_string(),
            available_models: vec![
                "codellama:7b".to_string(),
                "codellama:13b".to_string(),
                "codellama:34b".to_string(),
                "deepseek-coder:6.7b".to_string(),
                "starcoder2:7b".to_string(),
            ],
            temperature: Some(0.1), // Lower temperature for more deterministic code completion
            max_tokens: Some(150),
            context_window: Some(8192),
            ..Default::default()
        }
    }
    
    /// Create configuration optimized for shell command completion
    pub fn for_shell_completion() -> Self {
        Self {
            model: "codellama:7b".to_string(),
            available_models: vec![
                "codellama:7b".to_string(),
                "llama2:7b".to_string(),
                "mistral:7b".to_string(),
            ],
            temperature: Some(0.2), // Low temperature for consistent shell commands
            max_tokens: Some(50),   // Short completions for shell commands
            context_window: Some(2048),
            ..Default::default()
        }
    }
    
    /// Get recommended models for different use cases
    pub fn get_recommended_models_for_use_case(use_case: &str) -> Vec<String> {
        match use_case.to_lowercase().as_str() {
            "code" | "coding" | "programming" => vec![
                "codellama:7b".to_string(),
                "codellama:13b".to_string(),
                "deepseek-coder:6.7b".to_string(),
                "starcoder2:7b".to_string(),
            ],
            "shell" | "command" | "terminal" => vec![
                "codellama:7b".to_string(),
                "llama2:7b".to_string(),
                "mistral:7b".to_string(),
            ],
            "general" | "chat" => vec![
                "llama2:7b".to_string(),
                "llama2:13b".to_string(),
                "mistral:7b".to_string(),
                "mixtral:8x7b".to_string(),
            ],
            _ => vec![
                "codellama:7b".to_string(),
                "llama2:7b".to_string(),
            ],
        }
    }
    
    /// Check if the model is suitable for code completion
    pub fn is_code_model(&self) -> bool {
        self.model.contains("codellama") || 
        self.model.contains("deepseek-coder") || 
        self.model.contains("starcoder")
    }
    
    /// Get estimated memory requirements for the model
    pub fn get_estimated_memory_gb(&self) -> Option<f32> {
        if self.model.contains(":7b") {
            Some(4.0)
        } else if self.model.contains(":13b") {
            Some(8.0)
        } else if self.model.contains(":34b") {
            Some(20.0)
        } else if self.model.contains(":70b") {
            Some(40.0)
        } else if self.model.contains("8x7b") {
            Some(26.0)
        } else {
            None
        }
    }
}

/// Ollama API request format
#[derive(Debug, Serialize)]
struct OllamaRequest {
    model: String,
    prompt: String,
    stream: bool,
    options: OllamaOptions,
}

/// Ollama API options
#[derive(Debug, Serialize)]
struct OllamaOptions {
    temperature: f32,
    num_predict: i32,
    stop: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    num_keep: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    seed: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    num_ctx: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    repeat_last_n: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    repeat_penalty: Option<f32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    top_k: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    top_p: Option<f32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    num_thread: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    num_gpu: Option<i32>,
}

/// Ollama API response format
#[derive(Debug, Deserialize)]
struct OllamaResponse {
    response: String,
    done: bool,
    #[serde(default)]
    error: Option<String>,
}

/// Ollama provider implementation
pub struct OllamaProvider {
    config: OllamaConfig,
    client: Client,
    metrics: HashMap<String, serde_json::Value>,
}

impl OllamaProvider {
    /// Create a new Ollama provider
    pub fn new(config: OllamaConfig) -> Result<Self, DaemonError> {
        config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("Ollama config validation failed: {}", e)))?;
        
        let mut client_builder = Client::builder()
            .timeout(Duration::from_secs(config.timeout_seconds))
            .connect_timeout(Duration::from_secs(config.connect_timeout_seconds));
        
        // Configure SSL verification
        if !config.verify_ssl {
            client_builder = client_builder.danger_accept_invalid_certs(true);
        }
        
        // Add custom headers if specified
        let mut default_headers = reqwest::header::HeaderMap::new();
        for (key, value) in &config.custom_headers {
            if let (Ok(header_name), Ok(header_value)) = (
                reqwest::header::HeaderName::from_bytes(key.as_bytes()),
                reqwest::header::HeaderValue::from_str(value)
            ) {
                default_headers.insert(header_name, header_value);
            }
        }
        
        if !default_headers.is_empty() {
            client_builder = client_builder.default_headers(default_headers);
        }
        
        let client = client_builder
            .build()
            .map_err(|e| DaemonError::ApiError(format!("Failed to create Ollama HTTP client: {}", e)))?;
        
        Ok(Self {
            config,
            client,
            metrics: HashMap::new(),
        })
    }
    
    /// Format context for Ollama API
    fn format_context(&self, context: &CommandContext) -> String {
        let mut prompt = String::new();
        
        prompt.push_str("You are a helpful assistant that completes shell commands. ");
        prompt.push_str("Given the context and command prefix, suggest the most likely command completion. ");
        prompt.push_str("Return only the completion text without explanation.\n\n");
        
        prompt.push_str(&format!("Current directory: {}\n", context.cwd.display()));
        
        if !context.history.is_empty() {
            prompt.push_str("Recent commands:\n");
            for (i, cmd) in context.history.iter().enumerate() {
                prompt.push_str(&format!("  {}: {}\n", i + 1, cmd));
            }
        }
        
        if !context.env_vars.is_empty() {
            prompt.push_str("Environment variables:\n");
            for (key, value) in &context.env_vars {
                prompt.push_str(&format!("  {}={}\n", key, value));
            }
        }
        
        if let Some(git) = &context.git_status {
            prompt.push_str("Git status:\n");
            if let Some(branch) = &git.branch {
                prompt.push_str(&format!("  Branch: {}\n", branch));
            }
            prompt.push_str(&format!("  Has changes: {}\n", git.has_changes));
            prompt.push_str(&format!("  Has staged: {}\n", git.has_staged));
        }
        
        prompt.push_str(&format!("\nCommand prefix: {}\nComplete this command:", context.prefix));
        
        prompt
    }
    
    /// Execute Ollama API request with error handling
    async fn execute_request(&self, prompt: &str, stream: bool, temperature: f32, max_tokens: u32) -> Result<OllamaResponse, DaemonError> {
        debug!("Sending Ollama completion request for model: {}", self.config.model);
        
        let request = OllamaRequest {
            model: self.config.model.clone(),
            prompt: prompt.to_string(),
            stream,
            options: OllamaOptions {
                temperature: self.config.temperature.unwrap_or(temperature),
                num_predict: self.config.max_tokens.unwrap_or(max_tokens) as i32,
                stop: vec!["\n".to_string(), "```".to_string()],
                num_keep: None,
                seed: None,
                num_ctx: self.config.context_window.map(|w| w as i32),
                repeat_last_n: Some(64),
                repeat_penalty: Some(1.1),
                top_k: Some(40),
                top_p: Some(0.9),
                num_thread: self.config.num_threads.map(|t| t as i32),
                num_gpu: self.config.num_gpu_layers.map(|g| g as i32),
            },
        };
        
        let mut request_builder = self.client
            .post(&format!("{}/api/generate", self.config.base_url))
            .header("Content-Type", "application/json");
        
        // Add keep-alive header if configured
        if let Some(keep_alive) = self.config.keep_alive_seconds {
            request_builder = request_builder.header("Keep-Alive", format!("{}s", keep_alive));
        }
        
        // Add authentication if configured
        if let Some(token) = &self.config.auth_token {
            request_builder = request_builder.header("Authorization", format!("Bearer {}", token));
        }
        
        let response = request_builder
            .json(&request)
            .send()
            .await
            .map_err(|e| {
                error!("Ollama API request failed: {}", e);
                if e.is_timeout() {
                    DaemonError::ApiError("Ollama API request timed out".to_string())
                } else if e.is_connect() {
                    DaemonError::ApiError("Failed to connect to Ollama API - ensure Ollama is running".to_string())
                } else {
                    DaemonError::ApiError(format!("Ollama API request failed: {}", e))
                }
            })?;
        
        let status = response.status();
        if !status.is_success() {
            let error_text = response.text().await.unwrap_or_default();
            error!("Ollama API returned error {}: {}", status, error_text);
            
            return Err(match status.as_u16() {
                401 => DaemonError::ApiError("Ollama API authentication failed - check auth token".to_string()),
                404 => DaemonError::ApiError(format!("Ollama model '{}' not found - ensure model is pulled", self.config.model)),
                500..=599 => DaemonError::ApiError(format!("Ollama API server error ({}): {}", status, error_text)),
                _ => DaemonError::ApiError(format!("Ollama API request failed with status {}: {}", status, error_text)),
            });
        }
        
        let ollama_response: OllamaResponse = response
            .json()
            .await
            .map_err(|e| {
                error!("Failed to parse Ollama API response: {}", e);
                DaemonError::ApiError(format!("Failed to parse Ollama API response: {}", e))
            })?;
        
        if let Some(error) = &ollama_response.error {
            return Err(DaemonError::ApiError(format!("Ollama API error: {}", error)));
        }
        
        debug!("Ollama API request completed successfully");
        Ok(ollama_response)
    }
    
    /// Convert Ollama response to standard CompletionResponse
    fn convert_response(&self, ollama_response: OllamaResponse) -> CompletionResponse {
        CompletionResponse {
            choices: vec![Choice {
                message: Some(ChatMessage {
                    role: "assistant".to_string(),
                    content: ollama_response.response,
                }),
                delta: None,
                finish_reason: if ollama_response.done { Some("stop".to_string()) } else { None },
            }],
            usage: None, // Ollama doesn't provide token usage in the same format
        }
    }
    
    /// Check if Ollama service is available
    async fn check_service_availability(&self) -> Result<bool, DaemonError> {
        let response = self.client
            .get(&format!("{}/api/tags", self.config.base_url))
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to check Ollama service: {}", e)))?;
        
        Ok(response.status().is_success())
    }
    
    /// Check if the configured model is available
    async fn check_model_availability(&self) -> Result<bool, DaemonError> {
        #[derive(Deserialize)]
        struct TagsResponse {
            models: Vec<ModelInfo>,
        }
        
        #[derive(Deserialize)]
        struct ModelInfo {
            name: String,
        }
        
        let response = self.client
            .get(&format!("{}/api/tags", self.config.base_url))
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to check Ollama models: {}", e)))?;
        
        if !response.status().is_success() {
            return Ok(false);
        }
        
        let tags: TagsResponse = response
            .json()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to parse Ollama tags response: {}", e)))?;
        
        Ok(tags.models.iter().any(|model| model.name == self.config.model))
    }
}

#[async_trait]
impl AIProvider for OllamaProvider {
    fn provider_name(&self) -> &str {
        "ollama"
    }
    
    fn capabilities(&self) -> ProviderCapabilities {
        ProviderCapabilities {
            supports_streaming: true,
            supports_context: true,
            max_context_length: self.config.context_window,
            max_tokens: Some(100), // Default limit for command completion
            supports_system_messages: false, // Ollama uses prompt format instead
            is_local: self.config.is_local,
            requires_api_key: self.config.auth_token.is_some(),
        }
    }
    
    fn is_configured(&self) -> bool {
        self.config.is_configured()
    }
    
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        // Extract the prompt from the request messages
        let prompt = if let Some(message) = request.messages.first() {
            message.content.clone()
        } else {
            return Err(DaemonError::ApiError("No messages in completion request".to_string()));
        };
        
        let mut last_error = None;
        
        for attempt in 0..=self.config.max_retries {
            match self.execute_request(&prompt, false, request.temperature, request.max_tokens).await {
                Ok(response) => {
                    let suggestion = response.response.trim().to_string();
                    if suggestion.is_empty() {
                        return Err(DaemonError::ApiError("Ollama returned empty suggestion".to_string()));
                    }
                    info!("Ollama generated suggestion: {}", suggestion);
                    return Ok(self.convert_response(response));
                }
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Don't retry on model not found or authentication errors
                    if matches!(e, DaemonError::ApiError(ref msg) if msg.contains("not found") || msg.contains("authentication")) {
                        break;
                    }
                    
                    if attempt < self.config.max_retries {
                        let delay = Duration::from_millis(500 * (2_u64.pow(attempt)));
                        warn!("Ollama request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        tokio::time::sleep(delay).await;
                    }
                }
            }
        }
        
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("Ollama request failed with unknown error".to_string())))
    }
    
    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        use futures_util::stream::StreamExt;
        
        // Extract the prompt from the request messages
        let prompt = if let Some(message) = request.messages.first() {
            message.content.clone()
        } else {
            return Err(DaemonError::ApiError("No messages in completion request".to_string()));
        };
        
        debug!("Starting Ollama streaming completion request");
        
        let ollama_request = OllamaRequest {
            model: self.config.model.clone(),
            prompt,
            stream: true,
            options: OllamaOptions {
                temperature: request.temperature,
                num_predict: request.max_tokens as i32,
                stop: vec!["\n".to_string(), "```".to_string()],
                num_keep: None,
                seed: None,
                num_ctx: self.config.context_window.map(|w| w as i32),
                repeat_last_n: Some(64),
                repeat_penalty: Some(1.1),
                top_k: Some(40),
                top_p: Some(0.9),
                num_thread: self.config.num_threads.map(|t| t as i32),
                num_gpu: self.config.num_gpu_layers.map(|g| g as i32),
            },
        };
        
        let mut request_builder = self.client
            .post(&format!("{}/api/generate", self.config.base_url))
            .header("Content-Type", "application/json")
            .json(&ollama_request);
        
        if let Some(token) = &self.config.auth_token {
            request_builder = request_builder.header("Authorization", format!("Bearer {}", token));
        }
        
        let response = request_builder
            .send()
            .await
            .map_err(|e| {
                error!("Ollama streaming API request failed: {}", e);
                DaemonError::ApiError(format!("Ollama streaming request failed: {}", e))
            })?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Ollama streaming API request failed with status {}: {}", 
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
                            
                            match serde_json::from_str::<OllamaResponse>(line) {
                                Ok(response) => {
                                    if let Some(error) = response.error {
                                        return Some(Err(DaemonError::ApiError(format!("Ollama stream error: {}", error))));
                                    }
                                    
                                    if !response.response.is_empty() {
                                        return Some(Ok(response.response));
                                    }
                                    
                                    if response.done {
                                        return None; // End of stream
                                    }
                                }
                                Err(e) => {
                                    debug!("Failed to parse Ollama streaming chunk: {}", e);
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("Ollama stream error: {}", e)))),
                }
            });
        
        Ok(Box::new(Box::pin(stream)))
    }
    
    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError> {
        let start_time = SystemTime::now();
        
        // First check if service is available
        let service_check = tokio::time::timeout(
            Duration::from_secs(5),
            self.check_service_availability()
        ).await;
        
        let latency = start_time.elapsed().ok();
        
        match service_check {
            Ok(Ok(true)) => {
                // Service is available, now check if model is available
                match self.check_model_availability().await {
                    Ok(true) => Ok(ProviderHealthInfo {
                        provider: "ollama".to_string(),
                        status: ProviderHealth::Healthy,
                        latency,
                        last_check: SystemTime::now(),
                        error_message: None,
                        consecutive_failures: 0,
                        last_success: Some(SystemTime::now()),
                    }),
                    Ok(false) => Ok(ProviderHealthInfo {
                        provider: "ollama".to_string(),
                        status: ProviderHealth::Unhealthy,
                        latency,
                        last_check: SystemTime::now(),
                        error_message: Some(format!("Model '{}' not found", self.config.model)),
                        consecutive_failures: 1,
                        last_success: None,
                    }),
                    Err(e) => Ok(ProviderHealthInfo {
                        provider: "ollama".to_string(),
                        status: ProviderHealth::Degraded,
                        latency,
                        last_check: SystemTime::now(),
                        error_message: Some(format!("Model check failed: {}", e)),
                        consecutive_failures: 1,
                        last_success: None,
                    }),
                }
            }
            Ok(Ok(false)) => Ok(ProviderHealthInfo {
                provider: "ollama".to_string(),
                status: ProviderHealth::Unhealthy,
                latency,
                last_check: SystemTime::now(),
                error_message: Some("Ollama service not available".to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
            Ok(Err(e)) => Ok(ProviderHealthInfo {
                provider: "ollama".to_string(),
                status: ProviderHealth::Unhealthy,
                latency,
                last_check: SystemTime::now(),
                error_message: Some(e.to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
            Err(_) => Ok(ProviderHealthInfo {
                provider: "ollama".to_string(),
                status: ProviderHealth::Unhealthy,
                latency: Some(Duration::from_secs(5)),
                last_check: SystemTime::now(),
                error_message: Some("Health check timed out".to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
        }
    }
    
    fn format_request(&self, context: &CommandContext) -> CompletionRequest {
        // This is a workaround - Ollama doesn't use the standard format
        // We'll store the context in the messages for later use
        let prompt = self.format_context(context);
        
        CompletionRequest {
            model: self.config.model.clone(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: prompt,
            }],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        }
    }
    
    fn get_metrics(&self) -> HashMap<String, serde_json::Value> {
        let mut metrics = HashMap::new();
        metrics.insert("provider".to_string(), serde_json::Value::String("ollama".to_string()));
        metrics.insert("model".to_string(), serde_json::Value::String(self.config.model.clone()));
        metrics.insert("available_models".to_string(), serde_json::json!(self.config.available_models));
        metrics.insert("base_url".to_string(), serde_json::Value::String(self.config.base_url.clone()));
        metrics.insert("is_local".to_string(), serde_json::Value::Bool(self.config.is_local));
        metrics.insert("timeout_seconds".to_string(), serde_json::Value::Number(self.config.timeout_seconds.into()));
        metrics.insert("connect_timeout_seconds".to_string(), serde_json::Value::Number(self.config.connect_timeout_seconds.into()));
        metrics.insert("read_timeout_seconds".to_string(), serde_json::Value::Number(self.config.read_timeout_seconds.into()));
        metrics.insert("max_retries".to_string(), serde_json::Value::Number(self.config.max_retries.into()));
        metrics.insert("has_auth".to_string(), serde_json::Value::Bool(self.config.auth_token.is_some()));
        metrics.insert("verify_ssl".to_string(), serde_json::Value::Bool(self.config.verify_ssl));
        metrics.insert("custom_headers_count".to_string(), serde_json::Value::Number(self.config.custom_headers.len().into()));
        
        if let Some(context_window) = self.config.context_window {
            metrics.insert("context_window".to_string(), serde_json::Value::Number(context_window.into()));
        }
        
        if let Some(temperature) = self.config.temperature {
            metrics.insert("temperature".to_string(), serde_json::json!(temperature));
        }
        
        if let Some(max_tokens) = self.config.max_tokens {
            metrics.insert("max_tokens".to_string(), serde_json::Value::Number(max_tokens.into()));
        }
        
        if let Some(keep_alive) = self.config.keep_alive_seconds {
            metrics.insert("keep_alive_seconds".to_string(), serde_json::Value::Number(keep_alive.into()));
        }
        
        if let Some(threads) = self.config.num_threads {
            metrics.insert("num_threads".to_string(), serde_json::Value::Number(threads.into()));
        }
        
        if let Some(gpu_layers) = self.config.num_gpu_layers {
            metrics.insert("num_gpu_layers".to_string(), serde_json::Value::Number(gpu_layers.into()));
        }
        
        metrics
    }
    
    async fn reset(&self) -> Result<(), DaemonError> {
        // For Ollama, we could potentially clear any cached models or connections
        // For now, just log the reset
        info!("Ollama provider reset completed");
        Ok(())
    }
}

// Additional methods specific to Ollama
impl OllamaProvider {
    /// Update the model for this provider instance
    pub fn set_model(&mut self, model: String) -> Result<(), DaemonError> {
        if !self.config.available_models.is_empty() && !self.config.available_models.contains(&model) {
            return Err(DaemonError::ConfigError(format!(
                "Model '{}' is not available. Available models: {:?}",
                model, self.config.available_models
            )));
        }
        
        self.config.model = model;
        info!("Updated Ollama model to: {}", self.config.model);
        Ok(())
    }
    
    /// Get list of available models
    pub fn get_available_models(&self) -> &[String] {
        &self.config.available_models
    }
    
    /// Add a custom header for requests
    pub fn add_custom_header(&mut self, key: String, value: String) {
        self.config.custom_headers.insert(key, value);
    }
    
    /// Remove a custom header
    pub fn remove_custom_header(&mut self, key: &str) {
        self.config.custom_headers.remove(key);
    }
    
    /// Update configuration for local vs remote instance
    pub fn configure_for_instance(&mut self, is_local: bool, base_url: String) -> Result<(), DaemonError> {
        self.config.is_local = is_local;
        self.config.base_url = base_url;
        
        // Adjust defaults based on instance type
        if is_local {
            // Local instances typically don't need authentication
            self.config.auth_token = None;
            // Local instances can have longer timeouts
            self.config.timeout_seconds = self.config.timeout_seconds.max(120);
            // Disable SSL verification for local HTTP instances
            if self.config.base_url.starts_with("http://") {
                self.config.verify_ssl = false;
            }
        } else {
            // Remote instances might need shorter timeouts
            self.config.timeout_seconds = self.config.timeout_seconds.min(60);
            // Enable SSL verification for remote instances
            self.config.verify_ssl = true;
        }
        
        // Validate the new configuration
        self.config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("Invalid configuration after update: {}", e)))?;
        
        info!("Configured Ollama provider for {} instance at {}", 
              if is_local { "local" } else { "remote" }, 
              self.config.base_url);
        
        Ok(())
    }
    
    /// Set authentication token for remote instances
    pub fn set_auth_token(&mut self, token: Option<String>) {
        let has_token = token.is_some();
        self.config.auth_token = token;
        if has_token {
            info!("Authentication token configured for Ollama provider");
        } else {
            info!("Authentication token removed from Ollama provider");
        }
    }
    
    /// Configure performance settings for local instances
    pub fn configure_performance(&mut self, num_threads: Option<u32>, num_gpu_layers: Option<u32>) -> Result<(), DaemonError> {
        if !self.config.is_local {
            return Err(DaemonError::ConfigError("Performance settings only apply to local instances".to_string()));
        }
        
        self.config.num_threads = num_threads;
        self.config.num_gpu_layers = num_gpu_layers;
        
        // Validate the settings
        self.config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("Invalid performance configuration: {}", e)))?;
        
        info!("Updated Ollama performance settings: threads={:?}, gpu_layers={:?}", 
              num_threads, num_gpu_layers);
        
        Ok(())
    }
    /// Complete command using Ollama with context
    pub async fn complete_with_context(&self, context: &CommandContext) -> Result<String, DaemonError> {
        let prompt = self.format_context(context);
        let temperature = self.config.temperature.unwrap_or(0.3);
        let max_tokens = self.config.max_tokens.unwrap_or(100);
        
        let mut last_error = None;
        
        for attempt in 0..=self.config.max_retries {
            match self.execute_request(&prompt, false, temperature, max_tokens).await {
                Ok(response) => {
                    let suggestion = response.response.trim().to_string();
                    if suggestion.is_empty() {
                        return Err(DaemonError::ApiError("Ollama returned empty suggestion".to_string()));
                    }
                    info!("Ollama generated suggestion: {}", suggestion);
                    return Ok(suggestion);
                }
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Don't retry on model not found or authentication errors
                    if matches!(e, DaemonError::ApiError(ref msg) if msg.contains("not found") || msg.contains("authentication")) {
                        break;
                    }
                    
                    if attempt < self.config.max_retries {
                        let delay = Duration::from_millis(500 * (2_u64.pow(attempt)));
                        warn!("Ollama request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        tokio::time::sleep(delay).await;
                    }
                }
            }
        }
        
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("Ollama request failed with unknown error".to_string())))
    }
    
    /// Stream complete command using Ollama with context
    pub async fn stream_complete_with_context(&self, context: &CommandContext) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        use futures_util::stream::StreamExt;
        
        let prompt = self.format_context(context);
        
        debug!("Starting Ollama streaming completion request");
        
        let request = OllamaRequest {
            model: self.config.model.clone(),
            prompt,
            stream: true,
            options: OllamaOptions {
                temperature: 0.3,
                num_predict: 100,
                stop: vec!["\n".to_string(), "```".to_string()],
                num_keep: None,
                seed: None,
                num_ctx: self.config.context_window.map(|w| w as i32),
                repeat_last_n: Some(64),
                repeat_penalty: Some(1.1),
                top_k: Some(40),
                top_p: Some(0.9),
                num_thread: self.config.num_threads.map(|t| t as i32),
                num_gpu: self.config.num_gpu_layers.map(|g| g as i32),
            },
        };
        
        let mut request_builder = self.client
            .post(&format!("{}/api/generate", self.config.base_url))
            .header("Content-Type", "application/json")
            .json(&request);
        
        if let Some(token) = &self.config.auth_token {
            request_builder = request_builder.header("Authorization", format!("Bearer {}", token));
        }
        
        let response = request_builder
            .send()
            .await
            .map_err(|e| {
                error!("Ollama streaming API request failed: {}", e);
                DaemonError::ApiError(format!("Ollama streaming request failed: {}", e))
            })?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Ollama streaming API request failed with status {}: {}", 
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
                            
                            match serde_json::from_str::<OllamaResponse>(line) {
                                Ok(response) => {
                                    if let Some(error) = response.error {
                                        return Some(Err(DaemonError::ApiError(format!("Ollama stream error: {}", error))));
                                    }
                                    
                                    if !response.response.is_empty() {
                                        return Some(Ok(response.response));
                                    }
                                    
                                    if response.done {
                                        return None; // End of stream
                                    }
                                }
                                Err(e) => {
                                    debug!("Failed to parse Ollama streaming chunk: {}", e);
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("Ollama stream error: {}", e)))),
                }
            });
        
        Ok(Box::new(Box::pin(stream)))
    }
    
    /// Pull a model if it's not available
    pub async fn pull_model(&self, model: &str) -> Result<(), DaemonError> {
        #[derive(Serialize)]
        struct PullRequest {
            name: String,
        }
        
        info!("Pulling Ollama model: {}", model);
        
        let request = PullRequest {
            name: model.to_string(),
        };
        
        let response = self.client
            .post(&format!("{}/api/pull", self.config.base_url))
            .header("Content-Type", "application/json")
            .json(&request)
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to pull Ollama model: {}", e)))?;
        
        if !response.status().is_success() {
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Failed to pull Ollama model '{}': {}", 
                model, 
                error_text
            )));
        }
        
        info!("Successfully pulled Ollama model: {}", model);
        Ok(())
    }
    
    /// List available models
    pub async fn list_models(&self) -> Result<Vec<String>, DaemonError> {
        #[derive(Deserialize)]
        struct TagsResponse {
            models: Vec<ModelInfo>,
        }
        
        #[derive(Deserialize)]
        struct ModelInfo {
            name: String,
        }
        
        let response = self.client
            .get(&format!("{}/api/tags", self.config.base_url))
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to list Ollama models: {}", e)))?;
        
        if !response.status().is_success() {
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "Failed to list Ollama models: {}", 
                error_text
            )));
        }
        
        let tags: TagsResponse = response
            .json()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to parse Ollama models response: {}", e)))?;
        
        Ok(tags.models.into_iter().map(|model| model.name).collect())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    #[test]
    fn test_ollama_config_default() {
        let config = OllamaConfig::default();
        assert_eq!(config.base_url, "http://localhost:11434");
        assert_eq!(config.model, "codellama:7b");
        assert_eq!(config.timeout_seconds, 60);
        assert_eq!(config.connect_timeout_seconds, 10);
        assert_eq!(config.read_timeout_seconds, 120);
        assert_eq!(config.max_retries, 2);
        assert!(config.is_local);
        assert!(config.auth_token.is_none());
        assert_eq!(config.context_window, Some(4096));
        assert!(!config.available_models.is_empty());
        assert!(config.available_models.contains(&"codellama:7b".to_string()));
        assert!(config.custom_headers.is_empty());
        assert!(config.verify_ssl);
        assert_eq!(config.keep_alive_seconds, Some(300));
    }

    #[test]
    fn test_ollama_config_validation() {
        let mut config = OllamaConfig::default();
        
        // Valid config should pass
        assert!(config.validate().is_ok());
        
        // Empty base URL should fail
        config.base_url = String::new();
        assert!(config.validate().is_err());
        
        // Invalid URL format should fail
        config.base_url = "invalid-url".to_string();
        assert!(config.validate().is_err());
        
        // Valid URL should pass
        config.base_url = "https://ollama.example.com".to_string();
        assert!(config.validate().is_ok());
        
        // Empty model should fail
        config.model = String::new();
        assert!(config.validate().is_err());
        
        // Valid model should pass
        config.model = "llama2:7b".to_string();
        assert!(config.validate().is_ok());
        
        // Invalid timeout should fail
        config.timeout_seconds = 0;
        assert!(config.validate().is_err());
        config.timeout_seconds = 700;
        assert!(config.validate().is_err());
        
        // Valid timeout should pass
        config.timeout_seconds = 30;
        assert!(config.validate().is_ok());
        
        // Invalid context window should fail
        config.context_window = Some(0);
        assert!(config.validate().is_err());
        config.context_window = Some(50000);
        assert!(config.validate().is_err());
        
        // Valid context window should pass
        config.context_window = Some(8192);
        assert!(config.validate().is_ok());
    }

    #[test]
    fn test_ollama_config_provider_config_trait() {
        let config = OllamaConfig::default();
        
        assert_eq!(config.get_provider_name(), "ollama");
        assert!(config.is_configured());
        
        let empty_config = OllamaConfig {
            base_url: String::new(),
            model: String::new(),
            ..Default::default()
        };
        assert!(!empty_config.is_configured());
    }

    #[test]
    fn test_ollama_provider_creation() {
        let config = OllamaConfig::default();
        
        let provider = OllamaProvider::new(config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "ollama");
        assert!(provider.is_configured());
    }

    #[test]
    fn test_ollama_provider_capabilities() {
        let config = OllamaConfig::default();
        
        let provider = OllamaProvider::new(config).unwrap();
        let capabilities = provider.capabilities();
        
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert_eq!(capabilities.max_context_length, Some(4096));
        assert_eq!(capabilities.max_tokens, Some(100));
        assert!(!capabilities.supports_system_messages);
        assert!(capabilities.is_local);
        assert!(!capabilities.requires_api_key);
    }

    #[test]
    fn test_format_context() {
        let config = OllamaConfig::default();
        let provider = OllamaProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "docker run".to_string(),
            cwd: PathBuf::from("/home/user/project"),
            history: vec!["docker ps".to_string(), "docker images".to_string()],
            env_vars: [("USER".to_string(), "testuser".to_string())].into_iter().collect(),
            git_status: Some(crate::types::GitStatus {
                branch: Some("develop".to_string()),
                has_changes: false,
                has_staged: true,
            }),
            timestamp: SystemTime::now(),
        };
        
        let formatted = provider.format_context(&context);
        
        assert!(formatted.contains("helpful assistant"));
        assert!(formatted.contains("Current directory: /home/user/project"));
        assert!(formatted.contains("Recent commands:"));
        assert!(formatted.contains("docker ps"));
        assert!(formatted.contains("docker images"));
        assert!(formatted.contains("Environment variables:"));
        assert!(formatted.contains("USER=testuser"));
        assert!(formatted.contains("Git status:"));
        assert!(formatted.contains("Branch: develop"));
        assert!(formatted.contains("Has changes: false"));
        assert!(formatted.contains("Command prefix: docker run"));
        assert!(formatted.contains("Complete this command:"));
    }

    #[test]
    fn test_format_request() {
        let config = OllamaConfig {
            model: "llama2:13b".to_string(),
            ..Default::default()
        };
        
        let provider = OllamaProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "kubectl get".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let request = provider.format_request(&context);
        
        assert_eq!(request.model, "llama2:13b");
        assert_eq!(request.max_tokens, 100);
        assert_eq!(request.temperature, 0.3);
        assert!(!request.stream);
        assert_eq!(request.messages.len(), 1);
        assert!(request.messages[0].content.contains("kubectl get"));
    }

    #[test]
    fn test_get_metrics() {
        let config = OllamaConfig {
            model: "codellama:13b".to_string(),
            base_url: "https://ollama.example.com".to_string(),
            is_local: false,
            auth_token: Some("token123".to_string()),
            timeout_seconds: 90,
            context_window: Some(8192),
            ..Default::default()
        };
        
        let provider = OllamaProvider::new(config).unwrap();
        let metrics = provider.get_metrics();
        
        assert_eq!(metrics.get("provider").unwrap(), &serde_json::Value::String("ollama".to_string()));
        assert_eq!(metrics.get("model").unwrap(), &serde_json::Value::String("codellama:13b".to_string()));
        assert_eq!(metrics.get("base_url").unwrap(), &serde_json::Value::String("https://ollama.example.com".to_string()));
        assert_eq!(metrics.get("is_local").unwrap(), &serde_json::Value::Bool(false));
        assert_eq!(metrics.get("timeout_seconds").unwrap(), &serde_json::Value::Number(90.into()));
        assert_eq!(metrics.get("has_auth").unwrap(), &serde_json::Value::Bool(true));
        assert_eq!(metrics.get("context_window").unwrap(), &serde_json::Value::Number(8192.into()));
    }

    #[test]
    fn test_ollama_config_for_local_instance() {
        let config = OllamaConfig::for_local_instance("llama2:7b".to_string());
        
        assert_eq!(config.model, "llama2:7b");
        assert_eq!(config.base_url, "http://localhost:11434");
        assert!(config.is_local);
        assert!(config.auth_token.is_none());
        assert!(!config.verify_ssl);
        assert_eq!(config.timeout_seconds, 120);
    }

    #[test]
    fn test_ollama_config_for_remote_instance() {
        let config = OllamaConfig::for_remote_instance(
            "https://ollama.example.com".to_string(),
            "mistral:7b".to_string(),
            Some("token123".to_string())
        );
        
        assert_eq!(config.model, "mistral:7b");
        assert_eq!(config.base_url, "https://ollama.example.com");
        assert!(!config.is_local);
        assert_eq!(config.auth_token, Some("token123".to_string()));
        assert!(config.verify_ssl);
        assert_eq!(config.timeout_seconds, 60);
    }

    #[test]
    fn test_ollama_config_for_code_completion() {
        let config = OllamaConfig::for_code_completion();
        
        assert_eq!(config.model, "codellama:7b");
        assert!(config.available_models.contains(&"codellama:7b".to_string()));
        assert!(config.available_models.contains(&"deepseek-coder:6.7b".to_string()));
        assert_eq!(config.temperature, Some(0.1));
        assert_eq!(config.max_tokens, Some(150));
        assert_eq!(config.context_window, Some(8192));
    }

    #[test]
    fn test_ollama_config_for_shell_completion() {
        let config = OllamaConfig::for_shell_completion();
        
        assert_eq!(config.model, "codellama:7b");
        assert_eq!(config.temperature, Some(0.2));
        assert_eq!(config.max_tokens, Some(50));
        assert_eq!(config.context_window, Some(2048));
    }

    #[test]
    fn test_get_recommended_models_for_use_case() {
        let code_models = OllamaConfig::get_recommended_models_for_use_case("code");
        assert!(code_models.contains(&"codellama:7b".to_string()));
        assert!(code_models.contains(&"deepseek-coder:6.7b".to_string()));
        
        let shell_models = OllamaConfig::get_recommended_models_for_use_case("shell");
        assert!(shell_models.contains(&"codellama:7b".to_string()));
        assert!(shell_models.contains(&"llama2:7b".to_string()));
        
        let general_models = OllamaConfig::get_recommended_models_for_use_case("general");
        assert!(general_models.contains(&"llama2:7b".to_string()));
        assert!(general_models.contains(&"mistral:7b".to_string()));
    }

    #[test]
    fn test_is_code_model() {
        let code_config = OllamaConfig {
            model: "codellama:7b".to_string(),
            ..Default::default()
        };
        assert!(code_config.is_code_model());
        
        let general_config = OllamaConfig {
            model: "llama2:7b".to_string(),
            ..Default::default()
        };
        assert!(!general_config.is_code_model());
        
        let deepseek_config = OllamaConfig {
            model: "deepseek-coder:6.7b".to_string(),
            ..Default::default()
        };
        assert!(deepseek_config.is_code_model());
    }

    #[test]
    fn test_get_estimated_memory_gb() {
        let config_7b = OllamaConfig {
            model: "codellama:7b".to_string(),
            ..Default::default()
        };
        assert_eq!(config_7b.get_estimated_memory_gb(), Some(4.0));
        
        let config_13b = OllamaConfig {
            model: "llama2:13b".to_string(),
            ..Default::default()
        };
        assert_eq!(config_13b.get_estimated_memory_gb(), Some(8.0));
        
        let config_mixtral = OllamaConfig {
            model: "mixtral:8x7b".to_string(),
            ..Default::default()
        };
        assert_eq!(config_mixtral.get_estimated_memory_gb(), Some(26.0));
        
        let config_unknown = OllamaConfig {
            model: "unknown-model".to_string(),
            ..Default::default()
        };
        assert_eq!(config_unknown.get_estimated_memory_gb(), None);
    }

    #[test]
    fn test_provider_model_management() {
        let config = OllamaConfig::default();
        let mut provider = OllamaProvider::new(config).unwrap();
        
        // Test setting valid model
        assert!(provider.set_model("llama2:7b".to_string()).is_ok());
        assert_eq!(provider.config.model, "llama2:7b");
        
        // Test setting invalid model
        assert!(provider.set_model("invalid-model".to_string()).is_err());
        
        // Test getting available models
        let models = provider.get_available_models();
        assert!(!models.is_empty());
        assert!(models.contains(&"codellama:7b".to_string()));
    }

    #[test]
    fn test_provider_configuration_management() {
        let config = OllamaConfig::default();
        let mut provider = OllamaProvider::new(config).unwrap();
        
        // Test configuring for local instance
        assert!(provider.configure_for_instance(true, "http://localhost:11434".to_string()).is_ok());
        assert!(provider.config.is_local);
        assert!(!provider.config.verify_ssl);
        
        // Test configuring for remote instance
        assert!(provider.configure_for_instance(false, "https://ollama.example.com".to_string()).is_ok());
        assert!(!provider.config.is_local);
        assert!(provider.config.verify_ssl);
        
        // Test setting auth token
        provider.set_auth_token(Some("test-token".to_string()));
        assert_eq!(provider.config.auth_token, Some("test-token".to_string()));
        
        provider.set_auth_token(None);
        assert!(provider.config.auth_token.is_none());
    }

    #[test]
    fn test_provider_performance_configuration() {
        let config = OllamaConfig::for_local_instance("codellama:7b".to_string());
        let mut provider = OllamaProvider::new(config).unwrap();
        
        // Test configuring performance settings for local instance
        assert!(provider.configure_performance(Some(8), Some(32)).is_ok());
        assert_eq!(provider.config.num_threads, Some(8));
        assert_eq!(provider.config.num_gpu_layers, Some(32));
        
        // Test configuring performance settings for remote instance (should fail)
        provider.config.is_local = false;
        assert!(provider.configure_performance(Some(4), Some(16)).is_err());
    }

    #[test]
    fn test_custom_headers() {
        let config = OllamaConfig::default();
        let mut provider = OllamaProvider::new(config).unwrap();
        
        // Test adding custom header
        provider.add_custom_header("X-Custom-Header".to_string(), "test-value".to_string());
        assert!(provider.config.custom_headers.contains_key("X-Custom-Header"));
        
        // Test removing custom header
        provider.remove_custom_header("X-Custom-Header");
        assert!(!provider.config.custom_headers.contains_key("X-Custom-Header"));
    }

    #[test]
    fn test_convert_response() {
        let config = OllamaConfig::default();
        let provider = OllamaProvider::new(config).unwrap();
        
        let ollama_response = OllamaResponse {
            response: "git commit -m \"Initial commit\"".to_string(),
            done: true,
            error: None,
        };
        
        let converted = provider.convert_response(ollama_response);
        
        assert_eq!(converted.choices.len(), 1);
        assert!(converted.choices[0].message.is_some());
        assert_eq!(converted.choices[0].message.as_ref().unwrap().role, "assistant");
        assert_eq!(converted.choices[0].message.as_ref().unwrap().content, "git commit -m \"Initial commit\"");
        assert_eq!(converted.choices[0].finish_reason, Some("stop".to_string()));
        assert!(converted.usage.is_none());
    }
}
use async_trait::async_trait;
use futures_util::Stream;
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::Arc;
use std::time::{Duration, SystemTime};
use tokio::sync::Mutex;
use tracing::{debug, error, info, warn};

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext, ChatMessage};
use super::{AIProvider, ProviderCapabilities, ProviderConfig, ProviderHealthInfo, ProviderHealth};

/// OpenAI provider configuration
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OpenAIConfig {
    pub api_key: String,
    pub base_url: String,
    pub model: String,
    pub max_tokens: u32,
    pub temperature: f32,
    pub timeout_seconds: u64,
    pub max_retries: u32,
    /// Available models for this provider instance
    pub available_models: Vec<String>,
    /// Custom headers for OpenAI-compatible services
    pub custom_headers: HashMap<String, String>,
    /// Rate limiting configuration
    pub rate_limit: RateLimitConfig,
    /// Organization ID for OpenAI API (optional)
    pub organization_id: Option<String>,
    /// Project ID for OpenAI API (optional)
    pub project_id: Option<String>,
}

/// Rate limiting configuration for OpenAI provider
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RateLimitConfig {
    /// Maximum requests per minute
    pub requests_per_minute: u32,
    /// Maximum tokens per minute
    pub tokens_per_minute: u32,
    /// Enable automatic rate limiting
    pub enabled: bool,
    /// Backoff multiplier for retries
    pub backoff_multiplier: f64,
    /// Maximum backoff delay in seconds
    pub max_backoff_seconds: u64,
}

impl Default for OpenAIConfig {
    fn default() -> Self {
        Self {
            api_key: String::new(),
            base_url: "https://api.openai.com/v1".to_string(),
            model: "gpt-3.5-turbo".to_string(),
            max_tokens: 100,
            temperature: 0.3,
            timeout_seconds: 30,
            max_retries: 3,
            available_models: vec![
                "gpt-3.5-turbo".to_string(),
                "gpt-3.5-turbo-16k".to_string(),
                "gpt-4".to_string(),
                "gpt-4-turbo".to_string(),
                "gpt-4o".to_string(),
                "gpt-4o-mini".to_string(),
            ],
            custom_headers: HashMap::new(),
            rate_limit: RateLimitConfig::default(),
            organization_id: None,
            project_id: None,
        }
    }
}

impl Default for RateLimitConfig {
    fn default() -> Self {
        Self {
            requests_per_minute: 60,
            tokens_per_minute: 10000,
            enabled: true,
            backoff_multiplier: 2.0,
            max_backoff_seconds: 60,
        }
    }
}

impl ProviderConfig for OpenAIConfig {
    fn validate(&self) -> Result<(), String> {
        if self.api_key.is_empty() {
            return Err("OpenAI API key is required".to_string());
        }
        
        // Allow different API key formats for OpenAI-compatible services
        if self.base_url.contains("api.openai.com") && !self.api_key.starts_with("sk-") {
            return Err("OpenAI API key must start with 'sk-' for official OpenAI API".to_string());
        }
        
        if self.base_url.is_empty() {
            return Err("OpenAI base URL is required".to_string());
        }
        
        if self.model.is_empty() {
            return Err("OpenAI model is required".to_string());
        }
        
        // Validate model is in available models list
        if !self.available_models.is_empty() && !self.available_models.contains(&self.model) {
            return Err(format!(
                "Model '{}' is not in the available models list: {:?}",
                self.model, self.available_models
            ));
        }
        
        // Adjust max_tokens validation based on model
        let max_tokens_limit = self.get_model_max_tokens();
        if self.max_tokens == 0 || self.max_tokens > max_tokens_limit {
            return Err(format!(
                "OpenAI max_tokens must be between 1 and {} for model '{}'",
                max_tokens_limit, self.model
            ));
        }
        
        if self.temperature < 0.0 || self.temperature > 2.0 {
            return Err("OpenAI temperature must be between 0.0 and 2.0".to_string());
        }
        
        if self.timeout_seconds == 0 || self.timeout_seconds > 300 {
            return Err("OpenAI timeout must be between 1 and 300 seconds".to_string());
        }
        
        if self.max_retries > 10 {
            return Err("OpenAI max_retries should not exceed 10".to_string());
        }
        
        // Validate rate limiting configuration
        if self.rate_limit.enabled {
            if self.rate_limit.requests_per_minute == 0 {
                return Err("Rate limit requests_per_minute must be greater than 0".to_string());
            }
            
            if self.rate_limit.tokens_per_minute == 0 {
                return Err("Rate limit tokens_per_minute must be greater than 0".to_string());
            }
            
            if self.rate_limit.backoff_multiplier <= 1.0 {
                return Err("Rate limit backoff_multiplier must be greater than 1.0".to_string());
            }
            
            if self.rate_limit.max_backoff_seconds == 0 {
                return Err("Rate limit max_backoff_seconds must be greater than 0".to_string());
            }
        }
        
        Ok(())
    }
    
    fn get_provider_name(&self) -> &str {
        "openai"
    }
    
    fn is_configured(&self) -> bool {
        !self.api_key.is_empty() && !self.model.is_empty()
    }
}

impl OpenAIConfig {
    /// Get maximum tokens for the configured model
    pub fn get_model_max_tokens(&self) -> u32 {
        match self.model.as_str() {
            "gpt-3.5-turbo" => 4096,
            "gpt-3.5-turbo-16k" => 16384,
            "gpt-4" => 8192,
            "gpt-4-32k" => 32768,
            "gpt-4-turbo" => 128000,
            "gpt-4o" => 128000,
            "gpt-4o-mini" => 128000,
            _ => 4096, // Default for unknown models
        }
    }
    
    /// Check if model supports function calling
    pub fn supports_function_calling(&self) -> bool {
        matches!(self.model.as_str(), 
            "gpt-3.5-turbo" | "gpt-3.5-turbo-16k" | 
            "gpt-4" | "gpt-4-32k" | "gpt-4-turbo" | 
            "gpt-4o" | "gpt-4o-mini"
        )
    }
    
    /// Check if model supports vision
    pub fn supports_vision(&self) -> bool {
        matches!(self.model.as_str(), 
            "gpt-4-turbo" | "gpt-4o" | "gpt-4o-mini"
        )
    }
    
    /// Get recommended context window for the model
    pub fn get_recommended_context_window(&self) -> u32 {
        match self.model.as_str() {
            "gpt-3.5-turbo" => 3000,
            "gpt-3.5-turbo-16k" => 12000,
            "gpt-4" => 6000,
            "gpt-4-32k" => 24000,
            "gpt-4-turbo" => 100000,
            "gpt-4o" => 100000,
            "gpt-4o-mini" => 100000,
            _ => 3000,
        }
    }
    
    /// Create configuration for a specific OpenAI-compatible service
    pub fn for_service(service_name: &str, api_key: String, base_url: String) -> Self {
        let mut config = Self {
            api_key,
            base_url,
            ..Default::default()
        };
        
        match service_name.to_lowercase().as_str() {
            "azure" => {
                config.available_models = vec![
                    "gpt-35-turbo".to_string(),
                    "gpt-4".to_string(),
                    "gpt-4-32k".to_string(),
                ];
                config.model = "gpt-35-turbo".to_string();
            }
            "anthropic" => {
                config.available_models = vec![
                    "claude-3-haiku".to_string(),
                    "claude-3-sonnet".to_string(),
                    "claude-3-opus".to_string(),
                ];
                config.model = "claude-3-haiku".to_string();
            }
            "local" | "ollama" => {
                config.available_models = vec![
                    "llama2".to_string(),
                    "codellama".to_string(),
                    "mistral".to_string(),
                ];
                config.model = "llama2".to_string();
                config.rate_limit.enabled = false; // No rate limiting for local models
            }
            _ => {
                // Keep defaults for unknown services
            }
        }
        
        config
    }
}

/// Rate limiter for OpenAI API requests
#[derive(Debug)]
struct RateLimiter {
    requests: Arc<Mutex<Vec<SystemTime>>>,
    tokens: Arc<Mutex<Vec<(SystemTime, u32)>>>,
    config: RateLimitConfig,
}

impl RateLimiter {
    fn new(config: RateLimitConfig) -> Self {
        Self {
            requests: Arc::new(Mutex::new(Vec::new())),
            tokens: Arc::new(Mutex::new(Vec::new())),
            config,
        }
    }
    
    async fn check_and_wait(&self, estimated_tokens: u32) -> Result<(), DaemonError> {
        if !self.config.enabled {
            return Ok(());
        }
        
        let now = SystemTime::now();
        let minute_ago = now - Duration::from_secs(60);
        
        // Check request rate limit
        {
            let mut requests = self.requests.lock().await;
            requests.retain(|&time| time > minute_ago);
            
            if requests.len() >= self.config.requests_per_minute as usize {
                if let Some(&oldest_request) = requests.first() {
                    let wait_until = oldest_request + Duration::from_secs(60);
                    if let Ok(wait_time) = wait_until.duration_since(now) {
                        warn!("Rate limit exceeded, waiting {:?}", wait_time);
                        tokio::time::sleep(wait_time).await;
                    }
                }
            }
            
            requests.push(now);
        }
        
        // Check token rate limit
        {
            let mut tokens = self.tokens.lock().await;
            tokens.retain(|(time, _)| *time > minute_ago);
            
            let current_tokens: u32 = tokens.iter().map(|(_, count)| count).sum();
            
            if current_tokens + estimated_tokens > self.config.tokens_per_minute {
                if let Some((oldest_time, _)) = tokens.first() {
                    let wait_until = *oldest_time + Duration::from_secs(60);
                    if let Ok(wait_time) = wait_until.duration_since(now) {
                        warn!("Token rate limit exceeded, waiting {:?}", wait_time);
                        tokio::time::sleep(wait_time).await;
                    }
                }
            }
            
            tokens.push((now, estimated_tokens));
        }
        
        Ok(())
    }
}

/// OpenAI provider implementation
pub struct OpenAIProvider {
    config: OpenAIConfig,
    client: Client,
    metrics: HashMap<String, serde_json::Value>,
    rate_limiter: Option<RateLimiter>,
}

impl OpenAIProvider {
    /// Create a new OpenAI provider
    pub fn new(config: OpenAIConfig) -> Result<Self, DaemonError> {
        config.validate()
            .map_err(|e| DaemonError::ConfigError(format!("OpenAI config validation failed: {}", e)))?;
        
        let mut client_builder = Client::builder()
            .timeout(Duration::from_secs(config.timeout_seconds));
        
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
            .map_err(|e| DaemonError::ApiError(format!("Failed to create OpenAI HTTP client: {}", e)))?;
        
        let rate_limiter = if config.rate_limit.enabled {
            Some(RateLimiter::new(config.rate_limit.clone()))
        } else {
            None
        };
        
        Ok(Self {
            config,
            client,
            metrics: HashMap::new(),
            rate_limiter,
        })
    }
    
    /// Update the model for this provider instance
    pub fn set_model(&mut self, model: String) -> Result<(), DaemonError> {
        if !self.config.available_models.is_empty() && !self.config.available_models.contains(&model) {
            return Err(DaemonError::ConfigError(format!(
                "Model '{}' is not available. Available models: {:?}",
                model, self.config.available_models
            )));
        }
        
        self.config.model = model;
        info!("Updated OpenAI model to: {}", self.config.model);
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
    
    /// Build chat messages for OpenAI API
    fn build_messages(&self, context: &CommandContext) -> Vec<ChatMessage> {
        let system_message = ChatMessage {
            role: "system".to_string(),
            content: "You are a helpful assistant that completes shell commands. Given the context and command prefix, suggest the most likely command completion. Return only the completion text without explanation.".to_string(),
        };
        
        let context_str = self.format_context(context);
        let user_message = ChatMessage {
            role: "user".to_string(),
            content: format!("Context: {}\nCommand prefix: {}\nComplete this command:", context_str, context.prefix),
        };
        
        vec![system_message, user_message]
    }
    
    /// Format context for OpenAI API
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
    
    /// Execute OpenAI API request with error handling and rate limiting
    async fn execute_request(&self, request: &CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        debug!("Sending OpenAI completion request for model: {}", request.model);
        
        // Estimate tokens for rate limiting
        let estimated_tokens = self.estimate_tokens(request);
        
        // Apply rate limiting if enabled
        if let Some(rate_limiter) = &self.rate_limiter {
            rate_limiter.check_and_wait(estimated_tokens).await?;
        }
        
        let mut request_builder = self.client
            .post(&format!("{}/chat/completions", self.config.base_url))
            .header("Authorization", format!("Bearer {}", self.config.api_key))
            .header("Content-Type", "application/json");
        
        // Add optional OpenAI headers
        if let Some(org_id) = &self.config.organization_id {
            request_builder = request_builder.header("OpenAI-Organization", org_id);
        }
        
        if let Some(project_id) = &self.config.project_id {
            request_builder = request_builder.header("OpenAI-Project", project_id);
        }
        
        let response = request_builder
            .json(request)
            .send()
            .await
            .map_err(|e| {
                error!("OpenAI API request failed: {}", e);
                if e.is_timeout() {
                    DaemonError::ApiError("OpenAI API request timed out".to_string())
                } else if e.is_connect() {
                    DaemonError::ApiError("Failed to connect to OpenAI API".to_string())
                } else {
                    DaemonError::ApiError(format!("OpenAI API request failed: {}", e))
                }
            })?;
        
        let status = response.status();
        if !status.is_success() {
            // Extract headers before consuming response
            let retry_after = response.headers()
                .get("retry-after")
                .and_then(|v| v.to_str().ok())
                .and_then(|s| s.parse::<u64>().ok())
                .unwrap_or(60);
            
            let error_text = response.text().await.unwrap_or_default();
            error!("OpenAI API returned error {}: {}", status, error_text);
            
            // Try to parse OpenAI error response for more details
            let detailed_error = self.parse_openai_error(&error_text).unwrap_or_else(|| error_text.clone());
            
            return Err(match status.as_u16() {
                400 => DaemonError::ApiError(format!("OpenAI API bad request: {}", detailed_error)),
                401 => DaemonError::ApiError("OpenAI API authentication failed - check API key".to_string()),
                403 => DaemonError::ApiError("OpenAI API access forbidden - check API key permissions".to_string()),
                404 => DaemonError::ApiError(format!("OpenAI API endpoint not found - check base URL: {}", self.config.base_url)),
                429 => {
                    DaemonError::ApiError(format!(
                        "OpenAI API rate limit exceeded - retry after {} seconds: {}", 
                        retry_after, detailed_error
                    ))
                }
                500..=599 => DaemonError::ApiError(format!("OpenAI API server error ({}): {}", status, detailed_error)),
                _ => DaemonError::ApiError(format!("OpenAI API request failed with status {}: {}", status, detailed_error)),
            });
        }
        
        let completion_response: CompletionResponse = response
            .json()
            .await
            .map_err(|e| {
                error!("Failed to parse OpenAI API response: {}", e);
                DaemonError::ApiError(format!("Failed to parse OpenAI API response: {}", e))
            })?;
        
        debug!("OpenAI API request completed successfully");
        Ok(completion_response)
    }
    
    /// Extract suggestion from OpenAI response
    fn extract_suggestion(&self, response: &CompletionResponse) -> Result<String, DaemonError> {
        if let Some(choice) = response.choices.first() {
            if let Some(message) = &choice.message {
                let suggestion = message.content.trim().to_string();
                if suggestion.is_empty() {
                    return Err(DaemonError::ApiError("OpenAI returned empty suggestion".to_string()));
                }
                info!("OpenAI generated suggestion: {}", suggestion);
                return Ok(suggestion);
            }
        }
        
        Err(DaemonError::ApiError("No completion found in OpenAI response".to_string()))
    }
    
    /// Estimate tokens for a request (rough approximation)
    fn estimate_tokens(&self, request: &CompletionRequest) -> u32 {
        let mut total_chars = 0;
        
        for message in &request.messages {
            total_chars += message.content.len();
            total_chars += message.role.len();
            total_chars += 10; // Overhead for message structure
        }
        
        // Rough approximation: 1 token ≈ 4 characters for English text
        let estimated_input_tokens = (total_chars / 4) as u32;
        
        // Add estimated output tokens
        estimated_input_tokens + request.max_tokens
    }
    
    /// Parse OpenAI error response for detailed error information
    fn parse_openai_error(&self, error_text: &str) -> Option<String> {
        #[derive(Deserialize)]
        struct OpenAIError {
            error: OpenAIErrorDetails,
        }
        
        #[derive(Deserialize)]
        struct OpenAIErrorDetails {
            message: String,
            #[serde(rename = "type")]
            error_type: Option<String>,
            code: Option<String>,
        }
        
        if let Ok(error_response) = serde_json::from_str::<OpenAIError>(error_text) {
            let mut error_msg = error_response.error.message;
            
            if let Some(error_type) = error_response.error.error_type {
                error_msg = format!("{} (type: {})", error_msg, error_type);
            }
            
            if let Some(code) = error_response.error.code {
                error_msg = format!("{} (code: {})", error_msg, code);
            }
            
            Some(error_msg)
        } else {
            None
        }
    }
    
    /// Calculate exponential backoff delay
    fn calculate_backoff_delay(&self, attempt: u32) -> Duration {
        if !self.config.rate_limit.enabled {
            return Duration::from_millis(100 * (2_u64.pow(attempt)));
        }
        
        let base_delay = 1000; // 1 second base
        let delay_ms = (base_delay as f64 * self.config.rate_limit.backoff_multiplier.powi(attempt as i32)) as u64;
        let max_delay_ms = self.config.rate_limit.max_backoff_seconds * 1000;
        
        Duration::from_millis(delay_ms.min(max_delay_ms))
    }
}

#[async_trait]
impl AIProvider for OpenAIProvider {
    fn provider_name(&self) -> &str {
        "openai"
    }
    
    fn capabilities(&self) -> ProviderCapabilities {
        ProviderCapabilities {
            supports_streaming: true,
            supports_context: true,
            max_context_length: Some(self.config.get_recommended_context_window() as usize),
            max_tokens: Some(self.config.max_tokens),
            supports_system_messages: true,
            is_local: self.config.base_url.contains("localhost") || self.config.base_url.contains("127.0.0.1"),
            requires_api_key: true,
        }
    }
    
    fn is_configured(&self) -> bool {
        self.config.is_configured()
    }
    
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        let mut last_error = None;
        
        for attempt in 0..=self.config.max_retries {
            match self.execute_request(&request).await {
                Ok(response) => return Ok(response),
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Don't retry on authentication, client errors, or bad requests
                    if matches!(e, DaemonError::ApiError(ref msg) if 
                        msg.contains("authentication") || 
                        msg.contains("forbidden") || 
                        msg.contains("bad request") ||
                        msg.contains("not found")
                    ) {
                        break;
                    }
                    
                    if attempt < self.config.max_retries {
                        let delay = self.calculate_backoff_delay(attempt);
                        warn!("OpenAI request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        tokio::time::sleep(delay).await;
                    }
                }
            }
        }
        
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("OpenAI request failed with unknown error".to_string())))
    }
    
    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        use futures_util::stream::StreamExt;
        
        debug!("Starting OpenAI streaming completion request");
        
        let mut streaming_request = request;
        streaming_request.stream = true;
        
        // Estimate tokens for rate limiting
        let estimated_tokens = self.estimate_tokens(&streaming_request);
        
        // Apply rate limiting if enabled
        if let Some(rate_limiter) = &self.rate_limiter {
            rate_limiter.check_and_wait(estimated_tokens).await?;
        }
        
        let mut request_builder = self.client
            .post(&format!("{}/chat/completions", self.config.base_url))
            .header("Authorization", format!("Bearer {}", self.config.api_key))
            .header("Content-Type", "application/json");
        
        // Add optional OpenAI headers
        if let Some(org_id) = &self.config.organization_id {
            request_builder = request_builder.header("OpenAI-Organization", org_id);
        }
        
        if let Some(project_id) = &self.config.project_id {
            request_builder = request_builder.header("OpenAI-Project", project_id);
        }
        
        let response = request_builder
            .json(&streaming_request)
            .send()
            .await
            .map_err(|e| {
                error!("OpenAI streaming API request failed: {}", e);
                DaemonError::ApiError(format!("OpenAI streaming request failed: {}", e))
            })?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            let detailed_error = self.parse_openai_error(&error_text).unwrap_or_else(|| error_text.clone());
            
            return Err(match status.as_u16() {
                400 => DaemonError::ApiError(format!("OpenAI streaming API bad request: {}", detailed_error)),
                401 => DaemonError::ApiError("OpenAI streaming API authentication failed - check API key".to_string()),
                403 => DaemonError::ApiError("OpenAI streaming API access forbidden - check API key permissions".to_string()),
                404 => DaemonError::ApiError(format!("OpenAI streaming API endpoint not found - check base URL: {}", self.config.base_url)),
                429 => DaemonError::ApiError(format!("OpenAI streaming API rate limit exceeded: {}", detailed_error)),
                500..=599 => DaemonError::ApiError(format!("OpenAI streaming API server error ({}): {}", status, detailed_error)),
                _ => DaemonError::ApiError(format!("OpenAI streaming API request failed with status {}: {}", status, detailed_error)),
            });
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
                                match serde_json::from_str::<CompletionResponse>(data) {
                                    Ok(response) => {
                                        if let Some(choice) = response.choices.first() {
                                            if let Some(delta) = &choice.delta {
                                                let content = delta.content.clone();
                                                if !content.is_empty() {
                                                    return Some(Ok(content));
                                                }
                                            }
                                        }
                                    }
                                    Err(e) => {
                                        debug!("Failed to parse OpenAI streaming chunk: {}", e);
                                    }
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("OpenAI stream error: {}", e)))),
                }
            });
        
        Ok(Box::new(Box::pin(stream)))
    }
    
    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError> {
        let start_time = SystemTime::now();
        
        let health_request = CompletionRequest {
            model: self.config.model.clone(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: "test".to_string(),
            }],
            max_tokens: 1,
            temperature: 0.0,
            stream: false,
        };
        
        let result = tokio::time::timeout(
            Duration::from_secs(10),
            self.execute_request(&health_request)
        ).await;
        
        let latency = start_time.elapsed().ok();
        
        match result {
            Ok(Ok(_)) => Ok(ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Healthy,
                latency,
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            }),
            Ok(Err(e)) => Ok(ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Unhealthy,
                latency,
                last_check: SystemTime::now(),
                error_message: Some(e.to_string()),
                consecutive_failures: 1,
                last_success: None,
            }),
            Err(_) => Ok(ProviderHealthInfo {
                provider: "openai".to_string(),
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
        CompletionRequest {
            model: self.config.model.clone(),
            messages: self.build_messages(context),
            max_tokens: self.config.max_tokens,
            temperature: self.config.temperature,
            stream: false,
        }
    }
    
    fn get_metrics(&self) -> HashMap<String, serde_json::Value> {
        let mut metrics = HashMap::new();
        metrics.insert("provider".to_string(), serde_json::Value::String("openai".to_string()));
        metrics.insert("model".to_string(), serde_json::Value::String(self.config.model.clone()));
        metrics.insert("available_models".to_string(), serde_json::json!(self.config.available_models));
        metrics.insert("max_tokens".to_string(), serde_json::Value::Number(self.config.max_tokens.into()));
        metrics.insert("temperature".to_string(), serde_json::json!(self.config.temperature));
        metrics.insert("base_url".to_string(), serde_json::Value::String(self.config.base_url.clone()));
        metrics.insert("timeout_seconds".to_string(), serde_json::Value::Number(self.config.timeout_seconds.into()));
        metrics.insert("max_retries".to_string(), serde_json::Value::Number(self.config.max_retries.into()));
        metrics.insert("supports_function_calling".to_string(), serde_json::Value::Bool(self.config.supports_function_calling()));
        metrics.insert("supports_vision".to_string(), serde_json::Value::Bool(self.config.supports_vision()));
        metrics.insert("model_max_tokens".to_string(), serde_json::Value::Number(self.config.get_model_max_tokens().into()));
        metrics.insert("recommended_context_window".to_string(), serde_json::Value::Number(self.config.get_recommended_context_window().into()));
        
        // Rate limiting metrics
        metrics.insert("rate_limit_enabled".to_string(), serde_json::Value::Bool(self.config.rate_limit.enabled));
        if self.config.rate_limit.enabled {
            metrics.insert("rate_limit_requests_per_minute".to_string(), serde_json::Value::Number(self.config.rate_limit.requests_per_minute.into()));
            metrics.insert("rate_limit_tokens_per_minute".to_string(), serde_json::Value::Number(self.config.rate_limit.tokens_per_minute.into()));
        }
        
        // Custom headers count (without exposing sensitive data)
        metrics.insert("custom_headers_count".to_string(), serde_json::Value::Number(self.config.custom_headers.len().into()));
        
        // Optional OpenAI-specific fields
        metrics.insert("has_organization_id".to_string(), serde_json::Value::Bool(self.config.organization_id.is_some()));
        metrics.insert("has_project_id".to_string(), serde_json::Value::Bool(self.config.project_id.is_some()));
        
        metrics
    }
    
    async fn reset(&self) -> Result<(), DaemonError> {
        // For OpenAI, reset just means clearing any cached state
        // Since we don't maintain persistent connections, there's nothing to reset
        info!("OpenAI provider reset completed");
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    #[test]
    fn test_openai_config_default() {
        let config = OpenAIConfig::default();
        assert_eq!(config.base_url, "https://api.openai.com/v1");
        assert_eq!(config.model, "gpt-3.5-turbo");
        assert_eq!(config.max_tokens, 100);
        assert_eq!(config.temperature, 0.3);
        assert_eq!(config.timeout_seconds, 30);
        assert_eq!(config.max_retries, 3);
        assert!(config.api_key.is_empty());
        assert!(!config.available_models.is_empty());
        assert!(config.available_models.contains(&"gpt-3.5-turbo".to_string()));
        assert!(config.available_models.contains(&"gpt-4".to_string()));
        assert!(config.custom_headers.is_empty());
        assert!(config.rate_limit.enabled);
        assert!(config.organization_id.is_none());
        assert!(config.project_id.is_none());
    }

    #[test]
    fn test_openai_config_validation() {
        let mut config = OpenAIConfig::default();
        
        // Empty API key should fail
        assert!(config.validate().is_err());
        
        // Invalid API key format for OpenAI should fail
        config.api_key = "invalid-key".to_string();
        assert!(config.validate().is_err());
        
        // Valid API key should pass
        config.api_key = "sk-test123".to_string();
        assert!(config.validate().is_ok());
        
        // Test with non-OpenAI base URL (should allow different API key formats)
        config.base_url = "http://localhost:8080/v1".to_string();
        config.api_key = "custom-key-123".to_string();
        assert!(config.validate().is_ok());
        
        // Reset to OpenAI for further tests
        config.base_url = "https://api.openai.com/v1".to_string();
        config.api_key = "sk-test123".to_string();
        
        // Invalid max_tokens should fail
        config.max_tokens = 0;
        assert!(config.validate().is_err());
        config.max_tokens = 5000;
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
        
        // Test model validation
        config.model = "invalid-model".to_string();
        assert!(config.validate().is_err());
        
        config.model = "gpt-4".to_string();
        assert!(config.validate().is_ok());
        
        // Test rate limiting validation
        config.rate_limit.requests_per_minute = 0;
        assert!(config.validate().is_err());
        
        config.rate_limit.requests_per_minute = 60;
        config.rate_limit.backoff_multiplier = 0.5;
        assert!(config.validate().is_err());
        
        config.rate_limit.backoff_multiplier = 2.0;
        assert!(config.validate().is_ok());
    }

    #[test]
    fn test_openai_config_provider_config_trait() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        assert_eq!(config.get_provider_name(), "openai");
        assert!(config.is_configured());
        
        let empty_config = OpenAIConfig::default();
        assert!(!empty_config.is_configured());
    }

    #[test]
    fn test_openai_provider_creation() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "openai");
        assert!(provider.is_configured());
    }

    #[test]
    fn test_openai_provider_capabilities() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config).unwrap();
        let capabilities = provider.capabilities();
        
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert_eq!(capabilities.max_context_length, Some(3000)); // GPT-3.5-turbo recommended context window
        assert_eq!(capabilities.max_tokens, Some(100));
        assert!(capabilities.supports_system_messages);
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_format_context() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "git commit".to_string(),
            cwd: PathBuf::from("/home/user/project"),
            history: vec!["git add .".to_string(), "git status".to_string()],
            env_vars: [("USER".to_string(), "testuser".to_string())].into_iter().collect(),
            git_status: Some(crate::types::GitStatus {
                branch: Some("main".to_string()),
                has_changes: true,
                has_staged: false,
            }),
            timestamp: SystemTime::now(),
        };
        
        let formatted = provider.format_context(&context);
        
        assert!(formatted.contains("Current directory: /home/user/project"));
        assert!(formatted.contains("Recent commands:"));
        assert!(formatted.contains("git add ."));
        assert!(formatted.contains("git status"));
        assert!(formatted.contains("Environment variables:"));
        assert!(formatted.contains("USER=testuser"));
        assert!(formatted.contains("Git status:"));
        assert!(formatted.contains("Branch: main"));
        assert!(formatted.contains("Has changes: true"));
    }

    #[test]
    fn test_build_messages() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "git commit".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let messages = provider.build_messages(&context);
        
        assert_eq!(messages.len(), 2);
        assert_eq!(messages[0].role, "system");
        assert!(messages[0].content.contains("helpful assistant"));
        assert_eq!(messages[1].role, "user");
        assert!(messages[1].content.contains("git commit"));
        assert!(messages[1].content.contains("/home/user"));
    }

    #[test]
    fn test_format_request() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            model: "gpt-4".to_string(),
            max_tokens: 150,
            temperature: 0.5,
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "docker run".to_string(),
            cwd: PathBuf::from("/home/user"),
            history: vec![],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let request = provider.format_request(&context);
        
        assert_eq!(request.model, "gpt-4");
        assert_eq!(request.max_tokens, 150);
        assert_eq!(request.temperature, 0.5);
        assert!(!request.stream);
        assert_eq!(request.messages.len(), 2);
    }

    #[test]
    fn test_get_metrics() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            model: "gpt-4".to_string(),
            max_tokens: 200,
            temperature: 0.8,
            base_url: "https://api.openai.com/v1".to_string(),
            timeout_seconds: 45,
            organization_id: Some("org-123".to_string()),
            ..Default::default()
        };
        
        let provider = OpenAIProvider::new(config).unwrap();
        let metrics = provider.get_metrics();
        
        assert_eq!(metrics.get("provider").unwrap(), &serde_json::Value::String("openai".to_string()));
        assert_eq!(metrics.get("model").unwrap(), &serde_json::Value::String("gpt-4".to_string()));
        assert_eq!(metrics.get("max_tokens").unwrap(), &serde_json::Value::Number(200.into()));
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
        assert_eq!(metrics.get("base_url").unwrap(), &serde_json::Value::String("https://api.openai.com/v1".to_string()));
        assert_eq!(metrics.get("timeout_seconds").unwrap(), &serde_json::Value::Number(45.into()));
        assert_eq!(metrics.get("has_organization_id").unwrap(), &serde_json::Value::Bool(true));
        assert_eq!(metrics.get("has_project_id").unwrap(), &serde_json::Value::Bool(false));
        assert_eq!(metrics.get("rate_limit_enabled").unwrap(), &serde_json::Value::Bool(true));
        assert!(metrics.contains_key("available_models"));
        assert!(metrics.contains_key("supports_function_calling"));
        assert!(metrics.contains_key("supports_vision"));
    }

    #[test]
    fn test_model_capabilities() {
        let config = OpenAIConfig::default();
        
        // Test GPT-3.5-turbo
        assert_eq!(config.get_model_max_tokens(), 4096);
        assert!(config.supports_function_calling());
        assert!(!config.supports_vision());
        
        // Test GPT-4o
        let mut config_4o = config.clone();
        config_4o.model = "gpt-4o".to_string();
        assert_eq!(config_4o.get_model_max_tokens(), 128000);
        assert!(config_4o.supports_function_calling());
        assert!(config_4o.supports_vision());
        
        // Test unknown model
        let mut config_unknown = config.clone();
        config_unknown.model = "unknown-model".to_string();
        assert_eq!(config_unknown.get_model_max_tokens(), 4096); // Default
    }

    #[test]
    fn test_for_service_configurations() {
        // Test Azure configuration
        let azure_config = OpenAIConfig::for_service(
            "azure",
            "test-key".to_string(),
            "https://test.openai.azure.com/".to_string()
        );
        assert!(azure_config.available_models.contains(&"gpt-35-turbo".to_string()));
        assert_eq!(azure_config.model, "gpt-35-turbo");
        
        // Test local/Ollama configuration
        let local_config = OpenAIConfig::for_service(
            "ollama",
            "not-needed".to_string(),
            "http://localhost:11434/v1".to_string()
        );
        assert!(local_config.available_models.contains(&"llama2".to_string()));
        assert!(!local_config.rate_limit.enabled);
    }

    #[test]
    fn test_provider_model_management() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let mut provider = OpenAIProvider::new(config).unwrap();
        
        // Test setting valid model
        assert!(provider.set_model("gpt-4".to_string()).is_ok());
        assert_eq!(provider.config.model, "gpt-4");
        
        // Test setting invalid model
        assert!(provider.set_model("invalid-model".to_string()).is_err());
        
        // Test getting available models
        let models = provider.get_available_models();
        assert!(!models.is_empty());
        assert!(models.contains(&"gpt-3.5-turbo".to_string()));
    }

    #[test]
    fn test_custom_headers() {
        let config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        
        let mut provider = OpenAIProvider::new(config).unwrap();
        
        // Test adding custom header
        provider.add_custom_header("X-Custom-Header".to_string(), "test-value".to_string());
        assert!(provider.config.custom_headers.contains_key("X-Custom-Header"));
        
        // Test removing custom header
        provider.remove_custom_header("X-Custom-Header");
        assert!(!provider.config.custom_headers.contains_key("X-Custom-Header"));
    }

    #[test]
    fn test_rate_limit_config() {
        let rate_limit = RateLimitConfig::default();
        
        assert!(rate_limit.enabled);
        assert_eq!(rate_limit.requests_per_minute, 60);
        assert_eq!(rate_limit.tokens_per_minute, 10000);
        assert_eq!(rate_limit.backoff_multiplier, 2.0);
        assert_eq!(rate_limit.max_backoff_seconds, 60);
    }
}
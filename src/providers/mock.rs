use async_trait::async_trait;
use futures_util::Stream;
use std::collections::HashMap;
use std::pin::Pin;
use std::task::{Context, Poll};
use std::time::{Duration, SystemTime};
use tokio::sync::Mutex;

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext, Choice, ChatMessage};
use super::{AIProvider, ProviderHealthInfo, ProviderHealth, ProviderCapabilities, ProviderConfig};

/// Mock provider configuration for testing
#[derive(Debug, Clone)]
pub struct MockProviderConfig {
    pub name: String,
    pub should_fail: bool,
    pub response_delay_ms: u64,
    pub health_status: ProviderHealth,
    pub supports_streaming: bool,
    pub is_local: bool,
}

impl Default for MockProviderConfig {
    fn default() -> Self {
        Self {
            name: "mock".to_string(),
            should_fail: false,
            response_delay_ms: 100,
            health_status: ProviderHealth::Healthy,
            supports_streaming: true,
            is_local: false,
        }
    }
}

impl ProviderConfig for MockProviderConfig {
    fn validate(&self) -> Result<(), String> {
        if self.name.is_empty() {
            return Err("Provider name cannot be empty".to_string());
        }
        if self.response_delay_ms > 10000 {
            return Err("Response delay too high".to_string());
        }
        Ok(())
    }

    fn get_provider_name(&self) -> &str {
        &self.name
    }

    fn is_configured(&self) -> bool {
        !self.name.is_empty()
    }
}

/// Mock provider for testing
pub struct MockProvider {
    config: MockProviderConfig,
    request_count: Mutex<u64>,
    last_request: Mutex<Option<CompletionRequest>>,
    metrics: Mutex<HashMap<String, serde_json::Value>>,
}

impl MockProvider {
    pub fn new(config: MockProviderConfig) -> Result<Self, DaemonError> {
        config.validate().map_err(|e| DaemonError::ConfigError(e))?;
        
        Ok(Self {
            config,
            request_count: Mutex::new(0),
            last_request: Mutex::new(None),
            metrics: Mutex::new(HashMap::new()),
        })
    }

    pub async fn get_request_count(&self) -> u64 {
        *self.request_count.lock().await
    }

    pub async fn get_last_request(&self) -> Option<CompletionRequest> {
        self.last_request.lock().await.clone()
    }

    pub async fn set_should_fail(&mut self, should_fail: bool) {
        self.config.should_fail = should_fail;
    }

    pub async fn set_health_status(&mut self, status: ProviderHealth) {
        self.config.health_status = status;
    }
}

#[async_trait]
impl AIProvider for MockProvider {
    fn provider_name(&self) -> &str {
        &self.config.name
    }

    fn capabilities(&self) -> ProviderCapabilities {
        ProviderCapabilities {
            supports_streaming: self.config.supports_streaming,
            supports_context: true,
            max_context_length: Some(4096),
            max_tokens: Some(100),
            supports_system_messages: true,
            is_local: self.config.is_local,
            requires_api_key: !self.config.is_local,
        }
    }

    fn is_configured(&self) -> bool {
        self.config.is_configured()
    }

    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        // Update request tracking
        {
            let mut count = self.request_count.lock().await;
            *count += 1;
        }
        {
            let mut last_req = self.last_request.lock().await;
            *last_req = Some(request.clone());
        }

        // Simulate response delay
        if self.config.response_delay_ms > 0 {
            tokio::time::sleep(Duration::from_millis(self.config.response_delay_ms)).await;
        }

        // Check if should fail
        if self.config.should_fail {
            return Err(DaemonError::ApiError("Mock provider configured to fail".to_string()));
        }

        // Generate mock response based on request
        let suggestion = if let Some(message) = request.messages.first() {
            format!("mock_suggestion_for_{}", message.content.replace(' ', "_"))
        } else {
            "mock_default_suggestion".to_string()
        };

        Ok(CompletionResponse {
            choices: vec![Choice {
                message: Some(ChatMessage {
                    role: "assistant".to_string(),
                    content: suggestion,
                }),
                delta: None,
                finish_reason: Some("stop".to_string()),
            }],
            usage: None,
        })
    }

    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        if !self.config.supports_streaming {
            return Err(DaemonError::ApiError("Streaming not supported".to_string()));
        }

        // Update request tracking
        {
            let mut count = self.request_count.lock().await;
            *count += 1;
        }
        {
            let mut last_req = self.last_request.lock().await;
            *last_req = Some(request.clone());
        }

        // Check if should fail
        if self.config.should_fail {
            return Err(DaemonError::ApiError("Mock provider configured to fail".to_string()));
        }

        // Generate mock streaming response
        let suggestion = if let Some(message) = request.messages.first() {
            format!("mock_stream_for_{}", message.content.replace(' ', "_"))
        } else {
            "mock_stream_default".to_string()
        };

        let tokens: Vec<String> = suggestion.split('_').map(|s| format!("{}_", s)).collect();
        let delay_ms = self.config.response_delay_ms;

        Ok(Box::new(MockStream::new(tokens, delay_ms)))
    }

    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError> {
        // Simulate health check delay
        if self.config.response_delay_ms > 0 {
            tokio::time::sleep(Duration::from_millis(self.config.response_delay_ms / 2)).await;
        }

        if self.config.should_fail {
            return Err(DaemonError::ApiError("Health check failed".to_string()));
        }

        Ok(ProviderHealthInfo {
            provider: self.config.name.clone(),
            status: self.config.health_status.clone(),
            latency: Some(Duration::from_millis(self.config.response_delay_ms)),
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 0,
            last_success: Some(SystemTime::now()),
        })
    }

    fn format_request(&self, context: &CommandContext) -> CompletionRequest {
        CompletionRequest {
            model: "mock-model".to_string(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: format!("Complete this command: {}", context.prefix),
            }],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        }
    }

    fn get_metrics(&self) -> HashMap<String, serde_json::Value> {
        let mut metrics = HashMap::new();
        metrics.insert("provider_type".to_string(), serde_json::Value::String("mock".to_string()));
        metrics.insert("configured".to_string(), serde_json::Value::Bool(self.is_configured()));
        metrics.insert("supports_streaming".to_string(), serde_json::Value::Bool(self.config.supports_streaming));
        metrics.insert("is_local".to_string(), serde_json::Value::Bool(self.config.is_local));
        metrics
    }

    async fn reset(&self) -> Result<(), DaemonError> {
        // Reset internal state
        {
            let mut count = self.request_count.lock().await;
            *count = 0;
        }
        {
            let mut last_req = self.last_request.lock().await;
            *last_req = None;
        }
        {
            let mut metrics = self.metrics.lock().await;
            metrics.clear();
        }
        
        Ok(())
    }
}

/// Mock streaming response
pub struct MockStream {
    tokens: Vec<String>,
    current_index: usize,
    delay_ms: u64,
    last_yield: Option<std::time::Instant>,
}

impl MockStream {
    pub fn new(tokens: Vec<String>, delay_ms: u64) -> Self {
        Self {
            tokens,
            current_index: 0,
            delay_ms,
            last_yield: None,
        }
    }
}

impl Stream for MockStream {
    type Item = Result<String, DaemonError>;

    fn poll_next(mut self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<Option<Self::Item>> {
        // Check if we have more tokens
        if self.current_index >= self.tokens.len() {
            return Poll::Ready(None);
        }

        // Simulate delay between tokens
        if let Some(last_yield) = self.last_yield {
            if last_yield.elapsed().as_millis() < self.delay_ms as u128 {
                // Not enough time has passed, schedule wake up
                let waker = cx.waker().clone();
                let delay = Duration::from_millis(self.delay_ms);
                tokio::spawn(async move {
                    tokio::time::sleep(delay).await;
                    waker.wake();
                });
                return Poll::Pending;
            }
        }

        // Return next token
        let token = self.tokens[self.current_index].clone();
        self.current_index += 1;
        self.last_yield = Some(std::time::Instant::now());

        Poll::Ready(Some(Ok(token)))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use futures_util::StreamExt;

    #[tokio::test]
    async fn test_mock_provider_creation() {
        let config = MockProviderConfig::default();
        let provider = MockProvider::new(config).unwrap();
        
        assert_eq!(provider.provider_name(), "mock");
        assert!(provider.is_configured());
        
        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(!capabilities.is_local);
    }

    #[tokio::test]
    async fn test_mock_provider_complete() {
        let config = MockProviderConfig {
            response_delay_ms: 10,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: "git commit".to_string(),
            }],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        };
        
        let response = provider.complete(request.clone()).await.unwrap();
        
        assert_eq!(response.choices.len(), 1);
        assert!(response.choices[0].message.is_some());
        assert_eq!(response.choices[0].message.as_ref().unwrap().content, "mock_suggestion_for_git_commit");
        
        // Check request tracking
        assert_eq!(provider.get_request_count().await, 1);
        assert_eq!(provider.get_last_request().await.unwrap().messages[0].content, "git commit");
    }

    #[tokio::test]
    async fn test_mock_provider_stream() {
        let config = MockProviderConfig {
            response_delay_ms: 5,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: "git status".to_string(),
            }],
            max_tokens: 100,
            temperature: 0.3,
            stream: true,
        };
        
        let mut stream = provider.stream_complete(request).await.unwrap();
        let mut tokens = Vec::new();
        
        while let Some(token_result) = stream.next().await {
            tokens.push(token_result.unwrap());
        }
        
        assert!(!tokens.is_empty());
        assert!(tokens.iter().any(|t| t.contains("mock")));
        assert!(tokens.iter().any(|t| t.contains("stream")));
    }

    #[tokio::test]
    async fn test_mock_provider_failure() {
        let config = MockProviderConfig {
            should_fail: true,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        };
        
        let result = provider.complete(request).await;
        assert!(result.is_err());
        assert!(result.unwrap_err().to_string().contains("configured to fail"));
    }

    #[tokio::test]
    async fn test_mock_provider_health_check() {
        let config = MockProviderConfig {
            health_status: ProviderHealth::Healthy,
            response_delay_ms: 10,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let health = provider.health_check().await.unwrap();
        
        assert_eq!(health.provider, "mock");
        assert!(matches!(health.status, ProviderHealth::Healthy));
        assert!(health.latency.is_some());
        assert_eq!(health.consecutive_failures, 0);
        assert!(health.last_success.is_some());
    }

    #[tokio::test]
    async fn test_mock_provider_reset() {
        let config = MockProviderConfig::default();
        let provider = MockProvider::new(config).unwrap();
        
        // Make a request to increment counter
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        };
        
        provider.complete(request).await.unwrap();
        assert_eq!(provider.get_request_count().await, 1);
        
        // Reset and verify
        provider.reset().await.unwrap();
        assert_eq!(provider.get_request_count().await, 0);
        assert!(provider.get_last_request().await.is_none());
    }

    #[test]
    fn test_mock_provider_config_validation() {
        let valid_config = MockProviderConfig::default();
        assert!(valid_config.validate().is_ok());
        
        let invalid_config = MockProviderConfig {
            name: "".to_string(),
            ..Default::default()
        };
        assert!(invalid_config.validate().is_err());
        
        let slow_config = MockProviderConfig {
            response_delay_ms: 15000,
            ..Default::default()
        };
        assert!(slow_config.validate().is_err());
    }
}
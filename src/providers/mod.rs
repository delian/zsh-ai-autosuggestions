use async_trait::async_trait;
use std::collections::HashMap;
use std::time::{Duration, SystemTime};
use serde::{Deserialize, Serialize};
use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext};

pub mod openai;
pub mod ollama;
pub mod anthropic;
pub mod gemini;
pub mod manager;

#[cfg(test)]
pub mod mock;

#[cfg(test)]
mod provider_tests;

// Re-export commonly used types
pub use manager::{ProviderManager, ProviderRoutingConfig, ProviderSelectionCriteria, ProviderPerformanceMetrics};
pub use openai::{OpenAIProvider, OpenAIConfig};
pub use ollama::{OllamaProvider, OllamaConfig};
pub use anthropic::{AnthropicProvider, AnthropicConfig};
pub use gemini::{GeminiProvider, GeminiConfig};

/// Health status of an AI provider
#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum ProviderHealth {
    Healthy,
    Degraded,
    Unhealthy,
    Unknown,
}

/// Provider health information
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProviderHealthInfo {
    pub provider: String,
    pub status: ProviderHealth,
    pub latency: Option<Duration>,
    pub last_check: SystemTime,
    pub error_message: Option<String>,
    pub consecutive_failures: u32,
    pub last_success: Option<SystemTime>,
}

/// Provider capabilities
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProviderCapabilities {
    pub supports_streaming: bool,
    pub supports_context: bool,
    pub max_context_length: Option<usize>,
    pub max_tokens: Option<u32>,
    pub supports_system_messages: bool,
    pub is_local: bool,
    pub requires_api_key: bool,
}

/// Provider configuration trait
pub trait ProviderConfig: Send + Sync + Clone {
    fn validate(&self) -> Result<(), String>;
    fn get_provider_name(&self) -> &str;
    fn is_configured(&self) -> bool;
}

/// Main AI provider trait that all providers must implement
#[async_trait]
pub trait AIProvider: Send + Sync {
    /// Get the provider name
    fn provider_name(&self) -> &str;
    
    /// Get provider capabilities
    fn capabilities(&self) -> ProviderCapabilities;
    
    /// Check if the provider is properly configured
    fn is_configured(&self) -> bool;
    
    /// Generate a completion for the given context
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse, DaemonError>;
    
    /// Generate a streaming completion (if supported)
    async fn stream_complete(&self, request: CompletionRequest) -> Result<Box<dyn futures_util::Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError>;
    
    /// Perform a health check
    async fn health_check(&self) -> Result<ProviderHealthInfo, DaemonError>;
    
    /// Format a request for this specific provider
    fn format_request(&self, context: &CommandContext) -> CompletionRequest;
    
    /// Get provider-specific metrics
    fn get_metrics(&self) -> HashMap<String, serde_json::Value>;
    
    /// Reset provider state (for recovery)
    async fn reset(&self) -> Result<(), DaemonError>;
}

/// Provider factory for creating provider instances
pub struct ProviderFactory;

impl ProviderFactory {
    /// Create a provider instance from configuration
    pub fn create_provider(
        provider_type: &str,
        config: &serde_json::Value,
    ) -> Result<Box<dyn AIProvider>, DaemonError> {
        match provider_type {
            "openai" => {
                let config: openai::OpenAIConfig = serde_json::from_value(config.clone())
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OpenAI config: {}", e)))?;
                Ok(Box::new(openai::OpenAIProvider::new(config)?))
            }
            "ollama" => {
                let config: ollama::OllamaConfig = serde_json::from_value(config.clone())
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid Ollama config: {}", e)))?;
                Ok(Box::new(ollama::OllamaProvider::new(config)?))
            }
            "anthropic" => {
                let config: anthropic::AnthropicConfig = serde_json::from_value(config.clone())
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid Anthropic config: {}", e)))?;
                Ok(Box::new(anthropic::AnthropicProvider::new(config)?))
            }
            "gemini" => {
                let config: gemini::GeminiConfig = serde_json::from_value(config.clone())
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid Gemini config: {}", e)))?;
                Ok(Box::new(gemini::GeminiProvider::new(config)?))
            }
            _ => Err(DaemonError::ConfigError(format!("Unknown provider type: {}", provider_type))),
        }
    }
    
    /// Get list of supported provider types
    pub fn supported_providers() -> Vec<&'static str> {
        vec!["openai", "ollama", "anthropic", "gemini"]
    }
    
    /// Validate provider configuration
    pub fn validate_provider_config(
        provider_type: &str,
        config: &serde_json::Value,
    ) -> Result<(), String> {
        match provider_type {
            "openai" => {
                let config: Result<openai::OpenAIConfig, _> = serde_json::from_value(config.clone());
                match config {
                    Ok(cfg) => cfg.validate(),
                    Err(e) => Err(format!("Invalid OpenAI config: {}", e)),
                }
            }
            "ollama" => {
                let config: Result<ollama::OllamaConfig, _> = serde_json::from_value(config.clone());
                match config {
                    Ok(cfg) => cfg.validate(),
                    Err(e) => Err(format!("Invalid Ollama config: {}", e)),
                }
            }
            "anthropic" => {
                let config: Result<anthropic::AnthropicConfig, _> = serde_json::from_value(config.clone());
                match config {
                    Ok(cfg) => cfg.validate(),
                    Err(e) => Err(format!("Invalid Anthropic config: {}", e)),
                }
            }
            "gemini" => {
                let config: Result<gemini::GeminiConfig, _> = serde_json::from_value(config.clone());
                match config {
                    Ok(cfg) => cfg.validate(),
                    Err(e) => Err(format!("Invalid Gemini config: {}", e)),
                }
            }
            _ => Err(format!("Unknown provider type: {}", provider_type)),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_supported_providers() {
        let providers = ProviderFactory::supported_providers();
        assert!(providers.contains(&"openai"));
        assert!(providers.contains(&"ollama"));
        assert!(providers.contains(&"anthropic"));
        assert!(providers.contains(&"gemini"));
        assert_eq!(providers.len(), 4);
    }

    #[test]
    fn test_create_anthropic_provider() {
        let config = serde_json::json!({
            "api_key": "sk-ant-test123",
            "base_url": "https://api.anthropic.com",
            "model": "claude-3-haiku-20240307",
            "max_tokens": 100,
            "timeout_seconds": 30,
            "max_retries": 3
        });

        let provider = ProviderFactory::create_provider("anthropic", &config);
        assert!(provider.is_ok());

        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "anthropic");
        assert!(provider.is_configured());

        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(capabilities.supports_system_messages);
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_create_gemini_provider() {
        let config = serde_json::json!({
            "api_key": "AIzaTest123",
            "base_url": "https://generativelanguage.googleapis.com",
            "model": "gemini-pro",
            "max_tokens": 100,
            "temperature": 0.3,
            "timeout_seconds": 30,
            "max_retries": 3
        });

        let provider = ProviderFactory::create_provider("gemini", &config);
        assert!(provider.is_ok());

        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "gemini");
        assert!(provider.is_configured());

        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(!capabilities.supports_system_messages); // Gemini uses a different format
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_provider_health_info() {
        let health = ProviderHealthInfo {
            provider: "test".to_string(),
            status: ProviderHealth::Healthy,
            latency: Some(Duration::from_millis(100)),
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 0,
            last_success: Some(SystemTime::now()),
        };
        
        assert_eq!(health.provider, "test");
        assert!(matches!(health.status, ProviderHealth::Healthy));
        assert!(health.latency.is_some());
        assert!(health.error_message.is_none());
    }

    #[test]
    fn test_provider_capabilities() {
        let caps = ProviderCapabilities {
            supports_streaming: true,
            supports_context: true,
            max_context_length: Some(4096),
            max_tokens: Some(100),
            supports_system_messages: true,
            is_local: false,
            requires_api_key: true,
        };
        
        assert!(caps.supports_streaming);
        assert!(caps.supports_context);
        assert_eq!(caps.max_context_length, Some(4096));
        assert!(!caps.is_local);
        assert!(caps.requires_api_key);
    }
}
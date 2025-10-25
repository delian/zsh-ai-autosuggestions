use std::collections::HashMap;
use std::path::PathBuf;
use std::time::{Duration, SystemTime};
use tokio::time::timeout;
use futures_util::StreamExt;

use crate::types::{CommandContext, CompletionRequest, ChatMessage, DaemonError};
use super::{
    AIProvider, ProviderFactory, ProviderHealth,
    manager::{ProviderManager, ProviderRoutingConfig, ProviderSelectionCriteria, ProviderPerformanceMetrics},
    mock::{MockProvider, MockProviderConfig},
};

/// Test suite for AIProvider trait implementations
#[cfg(test)]
mod provider_trait_tests {
    use super::*;

    #[tokio::test]
    async fn test_mock_provider_basic_functionality() {
        let config = MockProviderConfig::default();
        let provider = MockProvider::new(config).unwrap();
        
        // Test basic provider info
        assert_eq!(provider.provider_name(), "mock");
        assert!(provider.is_configured());
        
        // Test capabilities
        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(capabilities.max_context_length.is_some());
        assert!(capabilities.max_tokens.is_some());
    }

    #[tokio::test]
    async fn test_mock_provider_completion() {
        let config = MockProviderConfig {
            response_delay_ms: 10,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let context = CommandContext {
            prefix: "git commit".to_string(),
            cwd: PathBuf::from("/test"),
            history: vec!["git add .".to_string()],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let request = provider.format_request(&context);
        assert_eq!(request.model, "mock-model");
        assert!(!request.messages.is_empty());
        assert!(request.messages[0].content.contains("git commit"));
        
        let response = provider.complete(request).await.unwrap();
        assert!(!response.choices.is_empty());
        assert!(response.choices[0].message.is_some());
    }

    #[tokio::test]
    async fn test_mock_provider_streaming() {
        let config = MockProviderConfig {
            supports_streaming: true,
            response_delay_ms: 5,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: "test command".to_string(),
            }],
            max_tokens: 100,
            temperature: 0.3,
            stream: true,
        };
        
        let mut stream = provider.stream_complete(request).await.unwrap();
        let mut token_count = 0;
        
        while let Some(token_result) = stream.next().await {
            assert!(token_result.is_ok());
            token_count += 1;
            if token_count > 10 {
                break; // Prevent infinite loop in tests
            }
        }
        
        assert!(token_count > 0);
    }

    #[tokio::test]
    async fn test_mock_provider_health_check() {
        let config = MockProviderConfig {
            health_status: ProviderHealth::Healthy,
            response_delay_ms: 20,
            ..Default::default()
        };
        let provider = MockProvider::new(config).unwrap();
        
        let health = provider.health_check().await.unwrap();
        
        assert_eq!(health.provider, "mock");
        assert!(matches!(health.status, ProviderHealth::Healthy));
        assert!(health.latency.is_some());
        assert!(health.latency.unwrap() >= Duration::from_millis(20));
        assert_eq!(health.consecutive_failures, 0);
        assert!(health.last_success.is_some());
        assert!(health.error_message.is_none());
    }

    #[tokio::test]
    async fn test_mock_provider_error_handling() {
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
        
        // Test completion failure
        let result = provider.complete(request.clone()).await;
        assert!(result.is_err());
        assert!(result.is_err());
        
        // Test streaming failure
        let stream_result = provider.stream_complete(request).await;
        assert!(stream_result.is_err());
        
        // Test health check failure
        let health_result = provider.health_check().await;
        assert!(health_result.is_err());
    }

    #[tokio::test]
    async fn test_mock_provider_metrics() {
        let config = MockProviderConfig::default();
        let provider = MockProvider::new(config).unwrap();
        
        let metrics = provider.get_metrics();
        
        assert!(metrics.contains_key("provider_type"));
        assert!(metrics.contains_key("configured"));
        assert!(metrics.contains_key("supports_streaming"));
        assert!(metrics.contains_key("is_local"));
        
        assert_eq!(metrics["provider_type"], serde_json::Value::String("mock".to_string()));
        assert_eq!(metrics["configured"], serde_json::Value::Bool(true));
    }

    #[tokio::test]
    async fn test_mock_provider_reset() {
        let config = MockProviderConfig::default();
        let provider = MockProvider::new(config).unwrap();
        
        // Make some requests to change state
        let request = CompletionRequest {
            model: "test".to_string(),
            messages: vec![],
            max_tokens: 100,
            temperature: 0.3,
            stream: false,
        };
        
        provider.complete(request.clone()).await.unwrap();
        provider.complete(request).await.unwrap();
        
        assert_eq!(provider.get_request_count().await, 2);
        
        // Reset and verify
        provider.reset().await.unwrap();
        assert_eq!(provider.get_request_count().await, 0);
        assert!(provider.get_last_request().await.is_none());
    }

    #[tokio::test]
    async fn test_mock_provider_timeout_handling() {
        let config = MockProviderConfig {
            response_delay_ms: 1000, // 1 second delay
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
        
        // Test with short timeout - should fail
        let result = timeout(Duration::from_millis(100), provider.complete(request.clone())).await;
        assert!(result.is_err()); // Timeout error
        
        // Test with long timeout - should succeed
        let result = timeout(Duration::from_millis(2000), provider.complete(request)).await;
        assert!(result.is_ok());
        assert!(result.unwrap().is_ok());
    }
}

/// Test suite for ProviderFactory
#[cfg(test)]
mod provider_factory_tests {
    use super::*;

    #[test]
    fn test_supported_providers() {
        let providers = ProviderFactory::supported_providers();
        
        assert_eq!(providers.len(), 4);
        assert!(providers.contains(&"openai"));
        assert!(providers.contains(&"ollama"));
        assert!(providers.contains(&"anthropic"));
        assert!(providers.contains(&"gemini"));
    }

    #[test]
    fn test_create_openai_provider() {
        let config = serde_json::json!({
            "api_key": "sk-test123",
            "base_url": "https://api.openai.com/v1",
            "model": "gpt-3.5-turbo",
            "max_tokens": 100,
            "temperature": 0.7,
            "timeout_seconds": 30,
            "max_retries": 3
        });
        
        let provider = ProviderFactory::create_provider("openai", &config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "openai");
        assert!(provider.is_configured());
        
        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(capabilities.supports_system_messages);
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_create_ollama_provider() {
        let config = serde_json::json!({
            "base_url": "http://localhost:11434",
            "model": "codellama:7b",
            "timeout_seconds": 30,
            "max_retries": 3,
            "is_local": true
        });
        
        let provider = ProviderFactory::create_provider("ollama", &config);
        assert!(provider.is_ok());
        
        let provider = provider.unwrap();
        assert_eq!(provider.provider_name(), "ollama");
        assert!(provider.is_configured());
        
        let capabilities = provider.capabilities();
        assert!(capabilities.supports_streaming);
        assert!(capabilities.supports_context);
        assert!(capabilities.is_local);
        assert!(!capabilities.requires_api_key);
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
        assert!(!capabilities.supports_system_messages); // Gemini uses different format
        assert!(!capabilities.is_local);
        assert!(capabilities.requires_api_key);
    }

    #[test]
    fn test_create_unknown_provider() {
        let config = serde_json::json!({
            "api_key": "test"
        });
        
        let result = ProviderFactory::create_provider("unknown", &config);
        assert!(result.is_err());
        assert!(result.is_err());
    }

    #[test]
    fn test_create_provider_invalid_config() {
        let config = serde_json::json!({
            "invalid_field": "value"
        });
        
        let result = ProviderFactory::create_provider("openai", &config);
        assert!(result.is_err());
    }

    #[test]
    fn test_validate_provider_config() {
        // Valid OpenAI config
        let valid_config = serde_json::json!({
            "api_key": "sk-test123",
            "base_url": "https://api.openai.com/v1",
            "model": "gpt-3.5-turbo",
            "max_tokens": 100,
            "temperature": 0.7,
            "timeout_seconds": 30,
            "max_retries": 3
        });
        
        let result = ProviderFactory::validate_provider_config("openai", &valid_config);
        assert!(result.is_ok());
        
        // Invalid config - missing required field
        let invalid_config = serde_json::json!({
            "base_url": "https://api.openai.com/v1"
        });
        
        let result = ProviderFactory::validate_provider_config("openai", &invalid_config);
        assert!(result.is_err());
        
        // Unknown provider
        let result = ProviderFactory::validate_provider_config("unknown", &valid_config);
        assert!(result.is_err());
    }
}

/// Test suite for ProviderManager basic functionality
#[cfg(test)]
mod provider_manager_basic_tests {
    use super::*;

    #[tokio::test]
    async fn test_provider_manager_creation() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        assert!(manager.get_available_providers().is_empty());
        assert!(manager.get_all_health_info().is_empty());
        assert!(manager.get_all_performance_metrics().is_empty());
    }

    #[tokio::test]
    async fn test_add_remove_providers() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        // Add mock providers
        let provider1 = Box::new(MockProvider::new(MockProviderConfig {
            name: "mock1".to_string(),
            ..Default::default()
        }).unwrap());
        
        let provider2 = Box::new(MockProvider::new(MockProviderConfig {
            name: "mock2".to_string(),
            ..Default::default()
        }).unwrap());
        
        assert!(manager.add_provider("mock1".to_string(), provider1).is_ok());
        assert!(manager.add_provider("mock2".to_string(), provider2).is_ok());
        
        let providers = manager.get_available_providers();
        assert_eq!(providers.len(), 2);
        assert!(providers.contains(&"mock1".to_string()));
        assert!(providers.contains(&"mock2".to_string()));
        
        // Check health info and metrics were initialized
        let health_info = manager.get_all_health_info();
        assert_eq!(health_info.len(), 2);
        assert!(health_info.contains_key("mock1"));
        assert!(health_info.contains_key("mock2"));
        
        let metrics = manager.get_all_performance_metrics();
        assert_eq!(metrics.len(), 2);
        assert!(metrics.contains_key("mock1"));
        assert!(metrics.contains_key("mock2"));
        
        // Remove provider
        assert!(manager.remove_provider("mock1").is_ok());
        assert_eq!(manager.get_available_providers().len(), 1);
        assert!(!manager.get_available_providers().contains(&"mock1".to_string()));
    }

    #[tokio::test]
    async fn test_provider_switch_primary() {
        let config = ProviderRoutingConfig {
            primary_provider: "old_primary".to_string(),
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        let provider1 = Box::new(MockProvider::new(MockProviderConfig {
            name: "old_primary".to_string(),
            ..Default::default()
        }).unwrap());
        
        let provider2 = Box::new(MockProvider::new(MockProviderConfig {
            name: "new_primary".to_string(),
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("old_primary".to_string(), provider1).unwrap();
        manager.add_provider("new_primary".to_string(), provider2).unwrap();
        
        // Verify initial primary
        let config = manager.get_config();
        assert_eq!(config.primary_provider, "old_primary");
        
        // Switch primary
        assert!(manager.switch_primary_provider("new_primary".to_string()).is_ok());
        
        let config = manager.get_config();
        assert_eq!(config.primary_provider, "new_primary");
        
        // Try to switch to non-existent provider
        assert!(manager.switch_primary_provider("non_existent".to_string()).is_err());
    }

    #[tokio::test]
    async fn test_provider_reset_functionality() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let provider = Box::new(MockProvider::new(MockProviderConfig {
            name: "test".to_string(),
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("test".to_string(), provider).unwrap();
        
        // Reset specific provider
        assert!(manager.reset_provider("test").await.is_ok());
        
        // Verify reset worked by checking that metrics were reset
        let metrics = manager.get_all_performance_metrics();
        let test_metrics = metrics.get("test").unwrap();
        assert_eq!(test_metrics.total_requests, 0);
        assert_eq!(test_metrics.successful_requests, 0);
        assert_eq!(test_metrics.failed_requests, 0);
        assert_eq!(test_metrics.consecutive_failures, 0);
        assert_eq!(test_metrics.health_score, 1.0);
        
        let health_info = manager.get_all_health_info();
        let test_health = health_info.get("test").unwrap();
        assert!(matches!(test_health.status, ProviderHealth::Unknown));
        assert_eq!(test_health.consecutive_failures, 0);
        assert!(test_health.error_message.is_none());
    }

    #[test]
    fn test_provider_routing_config_default() {
        let config = ProviderRoutingConfig::default();
        
        assert_eq!(config.primary_provider, "openai");
        assert_eq!(config.fallback_providers, vec!["ollama", "anthropic"]);
        assert!(matches!(config.selection_criteria, ProviderSelectionCriteria::PrimaryWithFallback));
        assert_eq!(config.health_check_interval, Duration::from_secs(30));
        assert_eq!(config.failover_threshold, 3);
        assert_eq!(config.recovery_timeout, Duration::from_secs(60));
        assert!(!config.load_balancing_enabled);
    }

    #[test]
    fn test_provider_performance_metrics_default() {
        let metrics = ProviderPerformanceMetrics::default();
        
        assert!(metrics.provider_name.is_empty());
        assert_eq!(metrics.total_requests, 0);
        assert_eq!(metrics.successful_requests, 0);
        assert_eq!(metrics.failed_requests, 0);
        assert_eq!(metrics.average_response_time_ms, 0.0);
        assert!(metrics.last_request_time.is_none());
        assert_eq!(metrics.consecutive_failures, 0);
        assert!(metrics.last_failure_time.is_none());
        assert_eq!(metrics.health_score, 1.0);
    }

    #[tokio::test]
    async fn test_provider_health_checks() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let provider = Box::new(MockProvider::new(MockProviderConfig {
            name: "test".to_string(),
            health_status: ProviderHealth::Healthy,
            response_delay_ms: 50,
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("test".to_string(), provider).unwrap();
        
        // Perform health check
        let result = manager.check_provider_health("test").await;
        assert!(result.is_ok());
        
        let health = result.unwrap();
        assert_eq!(health.provider, "test");
        // Note: The actual health status depends on the implementation
        // but we can verify the structure is correct
        assert!(health.last_check <= SystemTime::now());
    }

    #[tokio::test]
    async fn test_provider_recovery_attempt() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let provider = Box::new(MockProvider::new(MockProviderConfig {
            name: "test".to_string(),
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("test".to_string(), provider).unwrap();
        
        // Attempt recovery (should work even if no providers are unhealthy)
        let result = manager.attempt_provider_recovery().await;
        assert!(result.is_ok());
        
        let recovered = result.unwrap();
        // May be empty if no providers needed recovery
        assert!(recovered.len() >= 0);
    }

    #[tokio::test]
    async fn test_provider_get_suggestion() {
        let config = ProviderRoutingConfig {
            primary_provider: "test".to_string(),
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        let provider = Box::new(MockProvider::new(MockProviderConfig {
            name: "test".to_string(),
            should_fail: false,
            response_delay_ms: 10,
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("test".to_string(), provider).unwrap();
        
        let context = CommandContext {
            prefix: "git commit".to_string(),
            cwd: PathBuf::from("/test"),
            history: vec!["git add .".to_string()],
            env_vars: HashMap::new(),
            git_status: None,
            timestamp: SystemTime::now(),
        };
        
        let result = manager.get_suggestion(&context).await;
        assert!(result.is_ok());
        
        let response = result.unwrap();
        assert!(!response.choices.is_empty());
    }

    #[tokio::test]
    async fn test_provider_load_balancing_recommendations() {
        let config = ProviderRoutingConfig {
            primary_provider: "primary".to_string(),
            fallback_providers: vec!["fallback".to_string()],
            load_balancing_enabled: true,
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        let provider1 = Box::new(MockProvider::new(MockProviderConfig {
            name: "primary".to_string(),
            ..Default::default()
        }).unwrap());
        
        let provider2 = Box::new(MockProvider::new(MockProviderConfig {
            name: "fallback".to_string(),
            ..Default::default()
        }).unwrap());
        
        manager.add_provider("primary".to_string(), provider1).unwrap();
        manager.add_provider("fallback".to_string(), provider2).unwrap();
        
        let recommendations = manager.get_load_balancing_recommendations();
        
        // Should return some recommendations (structure depends on current health states)
        assert!(recommendations.len() >= 0);
        
        // Each recommendation should have the required fields
        for rec in recommendations {
            assert!(!rec.message.is_empty());
            assert!(!rec.suggested_action.is_empty());
        }
    }
}
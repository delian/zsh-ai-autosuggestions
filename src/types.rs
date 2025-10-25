use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::PathBuf;
use std::time::{Duration, SystemTime};

/// Command context for AI prediction requests
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct CommandContext {
    /// Current command prefix being typed
    pub prefix: String,
    /// Current working directory
    pub cwd: PathBuf,
    /// Recent command history
    pub history: Vec<String>,
    /// Relevant environment variables
    pub env_vars: HashMap<String, String>,
    /// Git repository status if applicable
    pub git_status: Option<GitStatus>,
    /// Timestamp of the request
    pub timestamp: SystemTime,
}

/// Git repository status information
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct GitStatus {
    pub branch: Option<String>,
    pub has_changes: bool,
    pub has_staged: bool,
}

/// Cache entry for storing AI predictions
#[derive(Clone, Debug)]
pub struct CacheEntry {
    pub suggestion: String,
    pub confidence: f32,
    pub context_hash: u64,
    pub created_at: SystemTime,
    pub ttl: Duration,
    pub access_count: u32,
}

/// OpenAI API request structure
#[derive(Serialize, Debug, Clone)]
pub struct CompletionRequest {
    pub model: String,
    pub messages: Vec<ChatMessage>,
    pub max_tokens: u32,
    pub temperature: f32,
    pub stream: bool,
}

/// OpenAI chat message
#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct ChatMessage {
    pub role: String,
    pub content: String,
}

/// OpenAI API response structure
#[derive(Deserialize, Debug)]
pub struct CompletionResponse {
    pub choices: Vec<Choice>,
    pub usage: Option<Usage>,
}

/// OpenAI choice structure
#[derive(Deserialize, Debug)]
pub struct Choice {
    pub message: Option<ChatMessage>,
    pub delta: Option<ChatMessage>,
    pub finish_reason: Option<String>,
}

/// OpenAI usage statistics
#[derive(Deserialize, Debug)]
pub struct Usage {
    pub prompt_tokens: u32,
    pub completion_tokens: u32,
    pub total_tokens: u32,
}

/// IPC request messages
#[derive(Serialize, Deserialize, Debug)]
#[serde(tag = "type")]
pub enum DaemonRequest {
    GetSuggestion { 
        id: String,
        context: CommandContext 
    },
    InvalidateCache { 
        id: String,
        pattern: String 
    },
    GetStats { 
        id: String 
    },
    GetConfig {
        id: String,
    },
    UpdateConfig {
        id: String,
        updates: crate::config::RuntimeConfigUpdate,
    },
    ReloadConfig {
        id: String,
    },
    Ping {
        id: String,
    },
    HealthCheck {
        id: String,
    },
    ListProviders {
        id: String,
    },
    CheckProviderHealth {
        id: String,
        provider: String,
    },
    SwitchProvider {
        id: String,
        provider: String,
    },
    GetProviderMetrics {
        id: String,
    },
    AttemptProviderRecovery {
        id: String,
    },
    GetLoadBalancingRecommendations {
        id: String,
    },
    ResetProvider {
        id: String,
        provider: String,
    },
    ResetAllProviders {
        id: String,
    },
    Shutdown { 
        id: String 
    },
}

/// Provider health information for IPC responses
#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct ProviderHealthResponse {
    pub provider: String,
    pub status: String, // "healthy", "degraded", "unhealthy", "unknown"
    pub latency_ms: Option<u64>,
    pub last_check: u64, // Unix timestamp
    pub error_message: Option<String>,
    pub consecutive_failures: u32,
    pub last_success: Option<u64>, // Unix timestamp
}

/// Provider performance metrics for IPC responses
#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct ProviderMetricsResponse {
    pub provider_name: String,
    pub total_requests: u64,
    pub successful_requests: u64,
    pub failed_requests: u64,
    pub average_response_time_ms: f64,
    pub last_request_time: Option<u64>, // Unix timestamp
    pub consecutive_failures: u32,
    pub last_failure_time: Option<u64>, // Unix timestamp
    pub health_score: f64,
}

/// Load balancing recommendation for IPC responses
#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct LoadBalancingRecommendationResponse {
    pub recommendation_type: String, // "critical_alert", "primary_switch", "recovery_attempt", "load_balance"
    pub message: String,
    pub affected_providers: Vec<String>,
    pub suggested_action: String,
}

/// IPC response messages
#[derive(Serialize, Deserialize, Debug)]
#[serde(tag = "type")]
pub enum DaemonResponse {
    Suggestion {
        id: String,
        suggestion: String,
        confidence: f32,
        cached: bool,
        streaming: bool,
    },
    CacheInvalidated {
        id: String,
        count: u32,
    },
    Stats {
        id: String,
        cache_size: usize,
        cache_hits: u64,
        cache_misses: u64,
        api_requests: u64,
        uptime_secs: u64,
        memory_usage_mb: f64,
    },
    Config {
        id: String,
        config: crate::config::ConfigSummary,
    },
    ConfigUpdated {
        id: String,
        message: String,
    },
    ConfigReloaded {
        id: String,
        message: String,
    },
    Pong {
        id: String,
    },
    HealthStatus {
        id: String,
        healthy: bool,
        api_healthy: bool,
        cache_healthy: bool,
        uptime_secs: u64,
    },
    ProviderList {
        id: String,
        providers: Vec<String>,
    },
    ProviderHealth {
        id: String,
        health: ProviderHealthResponse,
    },
    ProviderSwitched {
        id: String,
        old_provider: String,
        new_provider: String,
        message: String,
    },
    ProviderMetrics {
        id: String,
        metrics: Vec<ProviderMetricsResponse>,
    },
    RecoveryAttempted {
        id: String,
        recovered_providers: Vec<String>,
        message: String,
    },
    LoadBalancingRecommendations {
        id: String,
        recommendations: Vec<LoadBalancingRecommendationResponse>,
    },
    ProviderReset {
        id: String,
        provider: String,
        message: String,
    },
    AllProvidersReset {
        id: String,
        message: String,
    },
    Success {
        id: String,
        message: String,
    },
    Error {
        id: String,
        message: String,
    },
    Ack {
        id: String,
    },
}

/// Error types for the daemon
#[derive(thiserror::Error, Debug)]
pub enum DaemonError {
    #[error("API error: {0}")]
    ApiError(String),
    
    #[error("Cache error: {0}")]
    CacheError(String),
    
    #[error("IPC error: {0}")]
    IpcError(String),
    
    #[error("Configuration error: {0}")]
    ConfigError(String),
    
    #[error("Instance management error: {0}")]
    InstanceError(String),
    
    #[error("IO error: {0}")]
    IoError(#[from] std::io::Error),
    
    #[error("JSON serialization error: {0}")]
    JsonError(#[from] serde_json::Error),
    
    #[error("TOML serialization error: {0}")]
    TomlError(#[from] toml::de::Error),
}

impl Clone for DaemonError {
    fn clone(&self) -> Self {
        match self {
            DaemonError::ApiError(msg) => DaemonError::ApiError(msg.clone()),
            DaemonError::CacheError(msg) => DaemonError::CacheError(msg.clone()),
            DaemonError::IpcError(msg) => DaemonError::IpcError(msg.clone()),
            DaemonError::ConfigError(msg) => DaemonError::ConfigError(msg.clone()),
            DaemonError::InstanceError(msg) => DaemonError::InstanceError(msg.clone()),
            DaemonError::IoError(e) => DaemonError::IoError(std::io::Error::new(e.kind(), e.to_string())),
            DaemonError::JsonError(_) => DaemonError::ConfigError("JSON parsing error".to_string()),
            DaemonError::TomlError(_) => DaemonError::ConfigError("TOML parsing error".to_string()),
        }
    }
}
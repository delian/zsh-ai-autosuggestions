use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use std::time::Duration;
use std::collections::HashMap;
use crate::DaemonError;

/// Configuration for the AI daemon
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Config {
    /// Configuration version for migration support
    #[serde(default = "default_version")]
    pub version: String,
    /// Provider configuration and management
    #[serde(default)]
    pub providers: ProvidersConfig,
    /// Legacy OpenAI configuration (deprecated, use providers.openai)
    #[serde(skip_serializing_if = "Option::is_none")]
    pub openai: Option<OpenAIConfig>,
    /// Cache configuration
    pub cache: CacheConfig,
    /// IPC configuration
    pub ipc: IpcConfig,
    /// Privacy and security settings
    pub privacy: PrivacyConfig,
    /// Runtime configuration that can be updated via IPC
    #[serde(default)]
    pub runtime: RuntimeConfig,
}

fn default_version() -> String {
    "2.0".to_string()
}

/// Runtime configuration that can be updated without restart
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct RuntimeConfig {
    /// Enable/disable AI suggestions
    pub enabled: bool,
    /// Logging level
    pub log_level: String,
    /// Debug mode
    pub debug: bool,
    /// Performance monitoring
    pub monitor_performance: bool,
    /// Custom settings that can be updated at runtime
    pub custom_settings: HashMap<String, String>,
}

/// Multi-provider configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ProvidersConfig {
    /// Primary provider to use
    #[serde(default = "default_primary_provider")]
    pub primary: String,
    /// Fallback providers in order of preference
    #[serde(default)]
    pub fallback: Vec<String>,
    /// Restrict to local-only providers
    #[serde(default)]
    pub local_only: bool,
    /// Provider health check interval in seconds
    #[serde(default = "default_health_check_interval")]
    pub health_check_interval: u64,
    /// OpenAI provider configuration
    #[serde(skip_serializing_if = "Option::is_none")]
    pub openai: Option<OpenAIProviderConfig>,
    /// Ollama provider configuration
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ollama: Option<OllamaProviderConfig>,
    /// Anthropic provider configuration
    #[serde(skip_serializing_if = "Option::is_none")]
    pub anthropic: Option<AnthropicProviderConfig>,
    /// Gemini provider configuration
    #[serde(skip_serializing_if = "Option::is_none")]
    pub gemini: Option<GeminiProviderConfig>,
}

fn default_primary_provider() -> String {
    "openai".to_string()
}

fn default_health_check_interval() -> u64 {
    300 // 5 minutes
}

/// OpenAI provider configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct OpenAIProviderConfig {
    /// API key for OpenAI
    pub api_key: String,
    /// Base URL for OpenAI API
    #[serde(default = "default_openai_base_url")]
    pub base_url: String,
    /// Model to use for completions
    #[serde(default = "default_openai_model")]
    pub model: String,
    /// Maximum tokens per request
    #[serde(default = "default_max_tokens")]
    pub max_tokens: u32,
    /// Temperature for randomness
    #[serde(default = "default_temperature")]
    pub temperature: f32,
    /// Request timeout in seconds
    #[serde(default = "default_timeout")]
    pub timeout_secs: u64,
    /// Maximum concurrent requests
    #[serde(default = "default_max_concurrent")]
    pub max_concurrent_requests: usize,
    /// Enable streaming responses
    #[serde(default = "default_true")]
    pub streaming: bool,
}

/// Ollama provider configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct OllamaProviderConfig {
    /// Base URL for Ollama API
    #[serde(default = "default_ollama_base_url")]
    pub base_url: String,
    /// Model to use for completions
    #[serde(default = "default_ollama_model")]
    pub model: String,
    /// Whether this is a local instance
    #[serde(default = "default_true")]
    pub is_local: bool,
    /// Request timeout in seconds
    #[serde(default = "default_ollama_timeout")]
    pub timeout_secs: u64,
    /// Maximum concurrent requests
    #[serde(default = "default_max_concurrent")]
    pub max_concurrent_requests: usize,
    /// Enable streaming responses
    #[serde(default = "default_true")]
    pub streaming: bool,
    /// Authentication token (for remote instances)
    #[serde(skip_serializing_if = "Option::is_none")]
    pub auth_token: Option<String>,
}

/// Anthropic provider configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct AnthropicProviderConfig {
    /// API key for Anthropic
    pub api_key: String,
    /// Base URL for Anthropic API
    #[serde(default = "default_anthropic_base_url")]
    pub base_url: String,
    /// Model to use for completions
    #[serde(default = "default_anthropic_model")]
    pub model: String,
    /// Maximum tokens per request
    #[serde(default = "default_max_tokens")]
    pub max_tokens: u32,
    /// Temperature for randomness
    #[serde(default = "default_temperature")]
    pub temperature: f32,
    /// Request timeout in seconds
    #[serde(default = "default_timeout")]
    pub timeout_secs: u64,
    /// Maximum concurrent requests
    #[serde(default = "default_max_concurrent")]
    pub max_concurrent_requests: usize,
    /// Enable streaming responses
    #[serde(default = "default_true")]
    pub streaming: bool,
}

/// Gemini provider configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct GeminiProviderConfig {
    /// API key for Gemini
    pub api_key: String,
    /// Base URL for Gemini API
    #[serde(default = "default_gemini_base_url")]
    pub base_url: String,
    /// Model to use for completions
    #[serde(default = "default_gemini_model")]
    pub model: String,
    /// Maximum tokens per request
    #[serde(default = "default_max_tokens")]
    pub max_tokens: u32,
    /// Temperature for randomness
    #[serde(default = "default_temperature")]
    pub temperature: f32,
    /// Request timeout in seconds
    #[serde(default = "default_timeout")]
    pub timeout_secs: u64,
    /// Maximum concurrent requests
    #[serde(default = "default_max_concurrent")]
    pub max_concurrent_requests: usize,
    /// Enable streaming responses
    #[serde(default = "default_true")]
    pub streaming: bool,
}

// Default value functions
fn default_openai_base_url() -> String {
    "https://api.openai.com/v1".to_string()
}

fn default_openai_model() -> String {
    "gpt-3.5-turbo".to_string()
}

fn default_ollama_base_url() -> String {
    "http://localhost:11434".to_string()
}

fn default_ollama_model() -> String {
    "codellama:7b".to_string()
}

fn default_ollama_timeout() -> u64 {
    30
}

fn default_anthropic_base_url() -> String {
    "https://api.anthropic.com".to_string()
}

fn default_anthropic_model() -> String {
    "claude-3-haiku-20240307".to_string()
}

fn default_gemini_base_url() -> String {
    "https://generativelanguage.googleapis.com/v1beta".to_string()
}

fn default_gemini_model() -> String {
    "gemini-pro".to_string()
}

fn default_max_tokens() -> u32 {
    100
}

fn default_temperature() -> f32 {
    0.3
}

fn default_timeout() -> u64 {
    10
}

fn default_max_concurrent() -> usize {
    5
}

fn default_true() -> bool {
    true
}

/// OpenAI API configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct OpenAIConfig {
    /// API key for OpenAI
    pub api_key: String,
    /// Base URL for OpenAI API
    pub base_url: String,
    /// Model to use for completions
    pub model: String,
    /// Maximum tokens per request
    pub max_tokens: u32,
    /// Temperature for randomness
    pub temperature: f32,
    /// Request timeout in seconds
    pub timeout_secs: u64,
    /// Maximum concurrent requests
    pub max_concurrent_requests: usize,
}

/// Cache configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct CacheConfig {
    /// Maximum cache size in MB
    pub max_size_mb: usize,
    /// Default TTL for cache entries in seconds
    pub default_ttl_secs: u64,
    /// Cache file path (optional for persistence)
    #[serde(deserialize_with = "deserialize_optional_path")]
    pub cache_file: Option<PathBuf>,
    /// Enable cache persistence
    pub persist: bool,
}

/// Custom deserializer for optional path that treats empty strings as None
fn deserialize_optional_path<'de, D>(deserializer: D) -> Result<Option<PathBuf>, D::Error>
where
    D: serde::de::Deserializer<'de>,
{
    use serde::Deserialize;
    let s: String = String::deserialize(deserializer)?;
    if s.is_empty() {
        Ok(None)
    } else {
        Ok(Some(PathBuf::from(s)))
    }
}

/// IPC configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct IpcConfig {
    /// Unix socket path
    pub socket_path: PathBuf,
    /// Maximum concurrent connections
    pub max_connections: usize,
    /// Connection timeout in seconds
    pub connection_timeout_secs: u64,
}

/// Privacy and security configuration
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct PrivacyConfig {
    /// Whether to include command history in context
    pub share_history: bool,
    /// Whether to include environment variables
    pub share_env: bool,
    /// Whether to sanitize commands before API calls
    pub sanitize_commands: bool,
    /// Patterns to exclude from context
    pub exclude_patterns: Vec<String>,
    /// Maximum history size to include
    pub max_history_size: usize,
}

impl Default for RuntimeConfig {
    fn default() -> Self {
        Self {
            enabled: true,
            log_level: "info".to_string(),
            debug: false,
            monitor_performance: false,
            custom_settings: HashMap::new(),
        }
    }
}

impl Default for ProvidersConfig {
    fn default() -> Self {
        Self {
            primary: default_primary_provider(),
            fallback: vec!["ollama".to_string()],
            local_only: false,
            health_check_interval: default_health_check_interval(),
            openai: None,
            ollama: None,
            anthropic: None,
            gemini: None,
        }
    }
}

impl Default for Config {
    fn default() -> Self {
        Self {
            version: default_version(),
            providers: ProvidersConfig::default(),
            openai: Some(OpenAIConfig {
                api_key: String::new(),
                base_url: "https://api.openai.com/v1".to_string(),
                model: "gpt-3.5-turbo".to_string(),
                max_tokens: 100,
                temperature: 0.3,
                timeout_secs: 10,
                max_concurrent_requests: 5,
            }),
            cache: CacheConfig {
                max_size_mb: 100,
                default_ttl_secs: 3600,
                cache_file: None,
                persist: false,
            },
            ipc: IpcConfig {
                socket_path: PathBuf::from("/tmp/zsh-ai-daemon.sock"),
                max_connections: 10,
                connection_timeout_secs: 30,
            },
            privacy: PrivacyConfig {
                share_history: true,
                share_env: false,
                sanitize_commands: true,
                exclude_patterns: vec![
                    "*password*".to_string(),
                    "*secret*".to_string(),
                    "*token*".to_string(),
                    "*key*".to_string(),
                ],
                max_history_size: 10,
            },
            runtime: RuntimeConfig::default(),
        }
    }
}

impl Config {
    /// Load configuration from file or use defaults
    pub fn load(config_path: Option<&Path>) -> Result<Self, DaemonError> {
        if let Some(path) = config_path {
            let mut config = Self::load_from_file(path)?;
            config.load_from_env()?;  // Environment variables override file settings
            config.migrate_if_needed(path)?;
            config.validate()?;
            config.validate_precedence()?;
            Ok(config)
        } else {
            // Try to load from environment variables
            let mut config = Config::default();
            config.load_from_env()?;
            config.validate()?;
            Ok(config)
        }
    }
    
    /// Load configuration from file with error handling
    fn load_from_file(path: &Path) -> Result<Self, DaemonError> {
        let content = std::fs::read_to_string(path)
            .map_err(|e| DaemonError::ConfigError(format!("Failed to read config file '{}': {}", path.display(), e)))?;
        
        let config: Config = toml::from_str(&content)
            .map_err(|e| DaemonError::ConfigError(format!("Failed to parse config file '{}': {}", path.display(), e)))?;
        
        Ok(config)
    }
    
    /// Load configuration from environment variables
    fn load_from_env(&mut self) -> Result<(), DaemonError> {
        // Provider management configuration
        if let Ok(primary) = std::env::var("ZSH_AI_PRIMARY_PROVIDER") {
            self.providers.primary = primary;
        }
        
        if let Ok(fallback) = std::env::var("ZSH_AI_FALLBACK_PROVIDERS") {
            self.providers.fallback = fallback.split(',').map(|s| s.trim().to_string()).collect();
        }
        
        if let Ok(local_only) = std::env::var("ZSH_AI_LOCAL_ONLY") {
            self.providers.local_only = local_only.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_LOCAL_ONLY: {}", e)))?;
        }
        
        // OpenAI provider configuration
        self.load_openai_env()?;
        
        // Ollama provider configuration
        self.load_ollama_env()?;
        
        // Anthropic provider configuration
        self.load_anthropic_env()?;
        
        // Gemini provider configuration
        self.load_gemini_env()?;
        
        // Legacy OpenAI configuration (for backward compatibility)
        if let Some(ref mut openai) = self.openai {
            if let Ok(api_key) = std::env::var("OPENAI_API_KEY") {
                openai.api_key = api_key;
            }
            
            if let Ok(base_url) = std::env::var("OPENAI_BASE_URL") {
                openai.base_url = base_url;
            }
            
            if let Ok(model) = std::env::var("OPENAI_MODEL") {
                openai.model = model;
            }
            
            if let Ok(max_tokens) = std::env::var("OPENAI_MAX_TOKENS") {
                openai.max_tokens = max_tokens.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_MAX_TOKENS: {}", e)))?;
            }
            
            if let Ok(temperature) = std::env::var("OPENAI_TEMPERATURE") {
                openai.temperature = temperature.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_TEMPERATURE: {}", e)))?;
            }
        }
        
        // IPC configuration
        if let Ok(socket_path) = std::env::var("ZSH_AI_DAEMON_SOCKET") {
            self.ipc.socket_path = PathBuf::from(socket_path);
        }
        
        // Cache configuration
        if let Ok(cache_size) = std::env::var("ZSH_AI_CACHE_SIZE_MB") {
            self.cache.max_size_mb = cache_size.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_CACHE_SIZE_MB: {}", e)))?;
        }
        
        if let Ok(cache_ttl) = std::env::var("ZSH_AI_CACHE_TTL_SECS") {
            self.cache.default_ttl_secs = cache_ttl.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_CACHE_TTL_SECS: {}", e)))?;
        }
        
        // Privacy configuration
        if let Ok(share_history) = std::env::var("ZSH_AI_SHARE_HISTORY") {
            self.privacy.share_history = share_history.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_SHARE_HISTORY: {}", e)))?;
        }
        
        if let Ok(share_env) = std::env::var("ZSH_AI_SHARE_ENV") {
            self.privacy.share_env = share_env.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_SHARE_ENV: {}", e)))?;
        }
        
        // Runtime configuration
        if let Ok(enabled) = std::env::var("ZSH_AI_ENABLED") {
            self.runtime.enabled = enabled.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_ENABLED: {}", e)))?;
        }
        
        if let Ok(log_level) = std::env::var("ZSH_AI_LOG_LEVEL") {
            self.runtime.log_level = log_level;
        }
        
        if let Ok(debug) = std::env::var("ZSH_AI_DEBUG") {
            self.runtime.debug = debug.parse()
                .map_err(|e| DaemonError::ConfigError(format!("Invalid ZSH_AI_DEBUG: {}", e)))?;
        }
        
        Ok(())
    }
    
    /// Migrate configuration if needed
    fn migrate_if_needed(&mut self, config_path: &Path) -> Result<(), DaemonError> {
        let current_version = "2.0";
        
        if self.version != current_version {
            tracing::info!("Migrating configuration from version {} to {}", self.version, current_version);
            
            match self.version.as_str() {
                "0.1" | "0.2" => {
                    // Migration from early versions
                    self.migrate_from_v0_x()?;
                    self.migrate_to_v2_0()?;
                }
                "1.0" => {
                    // Migration from v1.0 to v2.0 (multi-provider support)
                    self.migrate_to_v2_0()?;
                }
                _ => {
                    tracing::warn!("Unknown configuration version: {}", self.version);
                }
            }
            
            self.version = current_version.to_string();
            
            // Save migrated configuration
            self.save_to_file(config_path)?;
            tracing::info!("Configuration migrated and saved");
        }
        
        Ok(())
    }
    
    /// Migrate from version 0.x
    fn migrate_from_v0_x(&mut self) -> Result<(), DaemonError> {
        // Add runtime configuration if missing
        if self.runtime.custom_settings.is_empty() {
            self.runtime.custom_settings.insert("migrated_from".to_string(), "v0.x".to_string());
        }
        
        // Ensure privacy patterns include new defaults
        let new_patterns = vec!["*auth*".to_string(), "*ssh*".to_string(), "*gpg*".to_string()];
        for pattern in new_patterns {
            if !self.privacy.exclude_patterns.contains(&pattern) {
                self.privacy.exclude_patterns.push(pattern);
            }
        }
        
        Ok(())
    }
    
    /// Migrate to version 2.0 (multi-provider support)
    fn migrate_to_v2_0(&mut self) -> Result<(), DaemonError> {
        // Migrate legacy OpenAI configuration to new provider structure
        if let Some(legacy_openai) = &self.openai {
            if self.providers.openai.is_none() && !legacy_openai.api_key.is_empty() {
                self.providers.openai = Some(OpenAIProviderConfig {
                    api_key: legacy_openai.api_key.clone(),
                    base_url: legacy_openai.base_url.clone(),
                    model: legacy_openai.model.clone(),
                    max_tokens: legacy_openai.max_tokens,
                    temperature: legacy_openai.temperature,
                    timeout_secs: legacy_openai.timeout_secs,
                    max_concurrent_requests: legacy_openai.max_concurrent_requests,
                    streaming: true, // Default to streaming for new config
                });
                
                // Set OpenAI as primary provider if it was configured
                self.providers.primary = "openai".to_string();
                
                tracing::info!("Migrated legacy OpenAI configuration to new provider structure");
            }
        }
        
        // Add migration marker
        self.runtime.custom_settings.insert("migrated_to_v2".to_string(), "true".to_string());
        
        Ok(())
    }
    
    /// Save configuration to file
    pub fn save_to_file(&self, path: &Path) -> Result<(), DaemonError> {
        let content = toml::to_string_pretty(self)
            .map_err(|e| DaemonError::ConfigError(format!("Failed to serialize config: {}", e)))?;
        
        // Create parent directory if it doesn't exist
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| DaemonError::ConfigError(format!("Failed to create config directory: {}", e)))?;
        }
        
        std::fs::write(path, content)
            .map_err(|e| DaemonError::ConfigError(format!("Failed to write config file: {}", e)))?;
        
        Ok(())
    }
    
    /// Load OpenAI provider configuration from environment variables
    fn load_openai_env(&mut self) -> Result<(), DaemonError> {
        if let Ok(api_key) = std::env::var("OPENAI_API_KEY") {
            let config = self.providers.openai.get_or_insert_with(|| OpenAIProviderConfig {
                api_key: String::new(),
                base_url: default_openai_base_url(),
                model: default_openai_model(),
                max_tokens: default_max_tokens(),
                temperature: default_temperature(),
                timeout_secs: default_timeout(),
                max_concurrent_requests: default_max_concurrent(),
                streaming: default_true(),
            });
            config.api_key = api_key;
        }
        
        if let Some(ref mut config) = self.providers.openai {
            if let Ok(base_url) = std::env::var("OPENAI_BASE_URL") {
                config.base_url = base_url;
            }
            
            if let Ok(model) = std::env::var("OPENAI_MODEL") {
                config.model = model;
            }
            
            if let Ok(max_tokens) = std::env::var("OPENAI_MAX_TOKENS") {
                config.max_tokens = max_tokens.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_MAX_TOKENS: {}", e)))?;
            }
            
            if let Ok(temperature) = std::env::var("OPENAI_TEMPERATURE") {
                config.temperature = temperature.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_TEMPERATURE: {}", e)))?;
            }
            
            if let Ok(timeout) = std::env::var("OPENAI_TIMEOUT") {
                config.timeout_secs = timeout.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_TIMEOUT: {}", e)))?;
            }
            
            if let Ok(streaming) = std::env::var("OPENAI_STREAMING") {
                config.streaming = streaming.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OPENAI_STREAMING: {}", e)))?;
            }
        }
        
        Ok(())
    }
    
    /// Load Ollama provider configuration from environment variables
    fn load_ollama_env(&mut self) -> Result<(), DaemonError> {
        if let Ok(base_url) = std::env::var("OLLAMA_BASE_URL") {
            let config = self.providers.ollama.get_or_insert_with(|| OllamaProviderConfig {
                base_url: default_ollama_base_url(),
                model: default_ollama_model(),
                is_local: default_true(),
                timeout_secs: default_ollama_timeout(),
                max_concurrent_requests: default_max_concurrent(),
                streaming: default_true(),
                auth_token: None,
            });
            config.base_url = base_url;
        }
        
        if let Some(ref mut config) = self.providers.ollama {
            if let Ok(model) = std::env::var("OLLAMA_MODEL") {
                config.model = model;
            }
            
            if let Ok(is_local) = std::env::var("OLLAMA_IS_LOCAL") {
                config.is_local = is_local.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OLLAMA_IS_LOCAL: {}", e)))?;
            }
            
            if let Ok(timeout) = std::env::var("OLLAMA_TIMEOUT") {
                config.timeout_secs = timeout.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OLLAMA_TIMEOUT: {}", e)))?;
            }
            
            if let Ok(auth_token) = std::env::var("OLLAMA_AUTH_TOKEN") {
                config.auth_token = Some(auth_token);
            }
            
            if let Ok(streaming) = std::env::var("OLLAMA_STREAMING") {
                config.streaming = streaming.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid OLLAMA_STREAMING: {}", e)))?;
            }
        }
        
        Ok(())
    }
    
    /// Load Anthropic provider configuration from environment variables
    fn load_anthropic_env(&mut self) -> Result<(), DaemonError> {
        if let Ok(api_key) = std::env::var("ANTHROPIC_API_KEY") {
            let config = self.providers.anthropic.get_or_insert_with(|| AnthropicProviderConfig {
                api_key: String::new(),
                base_url: default_anthropic_base_url(),
                model: default_anthropic_model(),
                max_tokens: default_max_tokens(),
                temperature: default_temperature(),
                timeout_secs: default_timeout(),
                max_concurrent_requests: default_max_concurrent(),
                streaming: default_true(),
            });
            config.api_key = api_key;
        }
        
        if let Some(ref mut config) = self.providers.anthropic {
            if let Ok(base_url) = std::env::var("ANTHROPIC_BASE_URL") {
                config.base_url = base_url;
            }
            
            if let Ok(model) = std::env::var("ANTHROPIC_MODEL") {
                config.model = model;
            }
            
            if let Ok(max_tokens) = std::env::var("ANTHROPIC_MAX_TOKENS") {
                config.max_tokens = max_tokens.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid ANTHROPIC_MAX_TOKENS: {}", e)))?;
            }
            
            if let Ok(temperature) = std::env::var("ANTHROPIC_TEMPERATURE") {
                config.temperature = temperature.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid ANTHROPIC_TEMPERATURE: {}", e)))?;
            }
            
            if let Ok(timeout) = std::env::var("ANTHROPIC_TIMEOUT") {
                config.timeout_secs = timeout.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid ANTHROPIC_TIMEOUT: {}", e)))?;
            }
            
            if let Ok(streaming) = std::env::var("ANTHROPIC_STREAMING") {
                config.streaming = streaming.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid ANTHROPIC_STREAMING: {}", e)))?;
            }
        }
        
        Ok(())
    }
    
    /// Load Gemini provider configuration from environment variables
    fn load_gemini_env(&mut self) -> Result<(), DaemonError> {
        if let Ok(api_key) = std::env::var("GEMINI_API_KEY") {
            let config = self.providers.gemini.get_or_insert_with(|| GeminiProviderConfig {
                api_key: String::new(),
                base_url: default_gemini_base_url(),
                model: default_gemini_model(),
                max_tokens: default_max_tokens(),
                temperature: default_temperature(),
                timeout_secs: default_timeout(),
                max_concurrent_requests: default_max_concurrent(),
                streaming: default_true(),
            });
            config.api_key = api_key;
        }
        
        if let Some(ref mut config) = self.providers.gemini {
            if let Ok(base_url) = std::env::var("GEMINI_BASE_URL") {
                config.base_url = base_url;
            }
            
            if let Ok(model) = std::env::var("GEMINI_MODEL") {
                config.model = model;
            }
            
            if let Ok(max_tokens) = std::env::var("GEMINI_MAX_TOKENS") {
                config.max_tokens = max_tokens.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid GEMINI_MAX_TOKENS: {}", e)))?;
            }
            
            if let Ok(temperature) = std::env::var("GEMINI_TEMPERATURE") {
                config.temperature = temperature.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid GEMINI_TEMPERATURE: {}", e)))?;
            }
            
            if let Ok(timeout) = std::env::var("GEMINI_TIMEOUT") {
                config.timeout_secs = timeout.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid GEMINI_TIMEOUT: {}", e)))?;
            }
            
            if let Ok(streaming) = std::env::var("GEMINI_STREAMING") {
                config.streaming = streaming.parse()
                    .map_err(|e| DaemonError::ConfigError(format!("Invalid GEMINI_STREAMING: {}", e)))?;
            }
        }
        
        Ok(())
    }
    
    /// Update runtime configuration
    pub fn update_runtime(&mut self, updates: RuntimeConfigUpdate) -> Result<(), DaemonError> {
        if let Some(enabled) = updates.enabled {
            self.runtime.enabled = enabled;
        }
        
        if let Some(log_level) = updates.log_level {
            self.validate_log_level(&log_level)?;
            self.runtime.log_level = log_level;
        }
        
        if let Some(debug) = updates.debug {
            self.runtime.debug = debug;
        }
        
        if let Some(monitor_performance) = updates.monitor_performance {
            self.runtime.monitor_performance = monitor_performance;
        }
        
        for (key, value) in updates.custom_settings {
            self.runtime.custom_settings.insert(key, value);
        }
        
        Ok(())
    }
    
    /// Validate log level
    fn validate_log_level(&self, level: &str) -> Result<(), DaemonError> {
        match level.to_lowercase().as_str() {
            "error" | "warn" | "info" | "debug" | "trace" => Ok(()),
            _ => Err(DaemonError::ConfigError(format!("Invalid log level: {}", level))),
        }
    }
    
    /// Comprehensive configuration validation
    fn validate(&self) -> Result<(), DaemonError> {
        // Validate provider configuration
        self.validate_providers()?;
        
        // Validate legacy OpenAI configuration if present
        if let Some(ref openai) = self.openai {
            self.validate_openai_config(openai)?;
        }
        
        // Validate cache configuration
        if self.cache.max_size_mb == 0 {
            return Err(DaemonError::ConfigError(
                "Cache max_size_mb must be greater than 0".to_string()
            ));
        }
        
        if self.cache.max_size_mb > 1024 {
            tracing::warn!("Cache size is very large ({}MB), consider reducing it", self.cache.max_size_mb);
        }
        
        if self.cache.default_ttl_secs == 0 {
            return Err(DaemonError::ConfigError(
                "Cache default_ttl_secs must be greater than 0".to_string()
            ));
        }
        
        // Validate IPC configuration
        if self.ipc.socket_path.as_os_str().is_empty() {
            return Err(DaemonError::ConfigError(
                "IPC socket_path cannot be empty".to_string()
            ));
        }
        
        if self.ipc.max_connections == 0 || self.ipc.max_connections > 100 {
            return Err(DaemonError::ConfigError(
                "IPC max_connections must be between 1 and 100".to_string()
            ));
        }
        
        // Validate privacy configuration
        if self.privacy.max_history_size > 100 {
            tracing::warn!("Privacy max_history_size is very large ({}), consider reducing it", self.privacy.max_history_size);
        }
        
        // Validate runtime configuration
        self.validate_log_level(&self.runtime.log_level)?;
        
        // Validate privacy settings
        self.validate_privacy_settings()?;
        
        Ok(())
    }
    
    /// Validate provider configuration
    fn validate_providers(&self) -> Result<(), DaemonError> {
        // Check that primary provider is configured
        let primary_configured = match self.providers.primary.as_str() {
            "openai" => self.providers.openai.is_some(),
            "ollama" => self.providers.ollama.is_some(),
            "anthropic" => self.providers.anthropic.is_some(),
            "gemini" => self.providers.gemini.is_some(),
            _ => false,
        };
        
        if !primary_configured {
            return Err(DaemonError::ConfigError(
                format!("Primary provider '{}' is not configured", self.providers.primary)
            ));
        }
        
        // Validate individual provider configurations
        if let Some(ref config) = self.providers.openai {
            self.validate_openai_provider_config(config)?;
        }
        
        if let Some(ref config) = self.providers.ollama {
            self.validate_ollama_provider_config(config)?;
        }
        
        if let Some(ref config) = self.providers.anthropic {
            self.validate_anthropic_provider_config(config)?;
        }
        
        if let Some(ref config) = self.providers.gemini {
            self.validate_gemini_provider_config(config)?;
        }
        
        // Validate local-only mode
        if self.providers.local_only {
            let has_local_provider = self.providers.ollama.as_ref()
                .map(|c| c.is_local)
                .unwrap_or(false);
            
            if !has_local_provider {
                return Err(DaemonError::ConfigError(
                    "Local-only mode is enabled but no local providers are configured".to_string()
                ));
            }
        }
        
        Ok(())
    }
    
    /// Validate OpenAI provider configuration
    fn validate_openai_provider_config(&self, config: &OpenAIProviderConfig) -> Result<(), DaemonError> {
        if config.api_key.is_empty() {
            return Err(DaemonError::ConfigError(
                "OpenAI API key is required".to_string()
            ));
        }
        
        self.validate_common_provider_config(
            "OpenAI",
            config.max_tokens,
            config.temperature,
            config.timeout_secs,
            config.max_concurrent_requests,
        )
    }
    
    /// Validate Ollama provider configuration
    fn validate_ollama_provider_config(&self, config: &OllamaProviderConfig) -> Result<(), DaemonError> {
        if config.base_url.is_empty() {
            return Err(DaemonError::ConfigError(
                "Ollama base_url is required".to_string()
            ));
        }
        
        if config.model.is_empty() {
            return Err(DaemonError::ConfigError(
                "Ollama model is required".to_string()
            ));
        }
        
        if config.timeout_secs == 0 || config.timeout_secs > 300 {
            return Err(DaemonError::ConfigError(
                "Ollama timeout must be between 1 and 300 seconds".to_string()
            ));
        }
        
        if config.max_concurrent_requests == 0 || config.max_concurrent_requests > 10 {
            return Err(DaemonError::ConfigError(
                "Ollama max_concurrent_requests must be between 1 and 10".to_string()
            ));
        }
        
        Ok(())
    }
    
    /// Validate Anthropic provider configuration
    fn validate_anthropic_provider_config(&self, config: &AnthropicProviderConfig) -> Result<(), DaemonError> {
        if config.api_key.is_empty() {
            return Err(DaemonError::ConfigError(
                "Anthropic API key is required".to_string()
            ));
        }
        
        self.validate_common_provider_config(
            "Anthropic",
            config.max_tokens,
            config.temperature,
            config.timeout_secs,
            config.max_concurrent_requests,
        )
    }
    
    /// Validate Gemini provider configuration
    fn validate_gemini_provider_config(&self, config: &GeminiProviderConfig) -> Result<(), DaemonError> {
        if config.api_key.is_empty() {
            return Err(DaemonError::ConfigError(
                "Gemini API key is required".to_string()
            ));
        }
        
        self.validate_common_provider_config(
            "Gemini",
            config.max_tokens,
            config.temperature,
            config.timeout_secs,
            config.max_concurrent_requests,
        )
    }
    
    /// Validate common provider configuration parameters
    fn validate_common_provider_config(
        &self,
        provider_name: &str,
        max_tokens: u32,
        temperature: f32,
        timeout_secs: u64,
        max_concurrent_requests: usize,
    ) -> Result<(), DaemonError> {
        if max_tokens == 0 {
            return Err(DaemonError::ConfigError(
                format!("{} max_tokens must be greater than 0", provider_name)
            ));
        }
        
        if max_tokens > 4096 {
            tracing::warn!("{} max_tokens ({}) is quite high, consider reducing for better performance", provider_name, max_tokens);
        }
        
        if !(0.0..=2.0).contains(&temperature) {
            return Err(DaemonError::ConfigError(
                format!("{} temperature must be between 0.0 and 2.0", provider_name)
            ));
        }
        
        if timeout_secs == 0 || timeout_secs > 60 {
            return Err(DaemonError::ConfigError(
                format!("{} timeout must be between 1 and 60 seconds", provider_name)
            ));
        }
        
        if max_concurrent_requests == 0 || max_concurrent_requests > 20 {
            return Err(DaemonError::ConfigError(
                format!("{} max_concurrent_requests must be between 1 and 20", provider_name)
            ));
        }
        
        Ok(())
    }
    
    /// Validate legacy OpenAI configuration
    fn validate_openai_config(&self, config: &OpenAIConfig) -> Result<(), DaemonError> {
        if config.api_key.is_empty() {
            return Err(DaemonError::ConfigError(
                "OpenAI API key is required. Set it in config file or OPENAI_API_KEY environment variable".to_string()
            ));
        }
        
        self.validate_common_provider_config(
            "OpenAI (legacy)",
            config.max_tokens,
            config.temperature,
            config.timeout_secs,
            config.max_concurrent_requests,
        )
    }
    
    /// Get cache TTL as Duration
    pub fn cache_ttl(&self) -> Duration {
        Duration::from_secs(self.cache.default_ttl_secs)
    }
    
    /// Get API timeout as Duration
    pub fn api_timeout(&self) -> Duration {
        // Try to get timeout from primary provider, fallback to default
        match self.providers.primary.as_str() {
            "openai" => self.providers.openai.as_ref()
                .map(|c| Duration::from_secs(c.timeout_secs))
                .unwrap_or_else(|| Duration::from_secs(default_timeout())),
            "ollama" => self.providers.ollama.as_ref()
                .map(|c| Duration::from_secs(c.timeout_secs))
                .unwrap_or_else(|| Duration::from_secs(default_ollama_timeout())),
            "anthropic" => self.providers.anthropic.as_ref()
                .map(|c| Duration::from_secs(c.timeout_secs))
                .unwrap_or_else(|| Duration::from_secs(default_timeout())),
            "gemini" => self.providers.gemini.as_ref()
                .map(|c| Duration::from_secs(c.timeout_secs))
                .unwrap_or_else(|| Duration::from_secs(default_timeout())),
            _ => {
                // Fallback to legacy OpenAI config or default
                self.openai.as_ref()
                    .map(|c| Duration::from_secs(c.timeout_secs))
                    .unwrap_or_else(|| Duration::from_secs(default_timeout()))
            }
        }
    }
    
    /// Get IPC connection timeout as Duration
    pub fn ipc_timeout(&self) -> Duration {
        Duration::from_secs(self.ipc.connection_timeout_secs)
    }
    
    /// Check if AI is enabled
    pub fn is_enabled(&self) -> bool {
        self.runtime.enabled
    }
    
    /// Validate configuration precedence (environment variables override config file)
    fn validate_precedence(&self) -> Result<(), DaemonError> {
        // Log which settings are being overridden by environment variables
        if std::env::var("ZSH_AI_PRIMARY_PROVIDER").is_ok() {
            tracing::info!("Primary provider overridden by ZSH_AI_PRIMARY_PROVIDER environment variable");
        }
        
        if std::env::var("ZSH_AI_LOCAL_ONLY").is_ok() {
            tracing::info!("Local-only mode overridden by ZSH_AI_LOCAL_ONLY environment variable");
        }
        
        // Validate that environment variable overrides are consistent
        if let Ok(primary) = std::env::var("ZSH_AI_PRIMARY_PROVIDER") {
            if !["openai", "ollama", "anthropic", "gemini"].contains(&primary.as_str()) {
                return Err(DaemonError::ConfigError(
                    format!("Invalid primary provider in ZSH_AI_PRIMARY_PROVIDER: {}", primary)
                ));
            }
        }
        
        if let Ok(local_only) = std::env::var("ZSH_AI_LOCAL_ONLY") {
            if local_only.parse::<bool>().is_err() {
                return Err(DaemonError::ConfigError(
                    "Invalid boolean value in ZSH_AI_LOCAL_ONLY environment variable".to_string()
                ));
            }
        }
        
        // Validate API key environment variables are not empty if set
        for (env_var, provider) in [
            ("OPENAI_API_KEY", "OpenAI"),
            ("ANTHROPIC_API_KEY", "Anthropic"),
            ("GEMINI_API_KEY", "Gemini"),
        ] {
            if let Ok(api_key) = std::env::var(env_var) {
                if api_key.trim().is_empty() {
                    return Err(DaemonError::ConfigError(
                        format!("{} environment variable is set but empty", env_var)
                    ));
                }
                tracing::info!("{} API key provided via {} environment variable", provider, env_var);
            }
        }
        
        Ok(())
    }
    
    /// Get provider configuration by name
    pub fn get_provider_config(&self, provider: &str) -> Option<ProviderConfigInfo> {
        match provider {
            "openai" => self.providers.openai.as_ref().map(|c| ProviderConfigInfo {
                name: "openai".to_string(),
                model: c.model.clone(),
                is_local: false,
                streaming: c.streaming,
                configured: !c.api_key.is_empty(),
            }),
            "ollama" => self.providers.ollama.as_ref().map(|c| ProviderConfigInfo {
                name: "ollama".to_string(),
                model: c.model.clone(),
                is_local: c.is_local,
                streaming: c.streaming,
                configured: true,
            }),
            "anthropic" => self.providers.anthropic.as_ref().map(|c| ProviderConfigInfo {
                name: "anthropic".to_string(),
                model: c.model.clone(),
                is_local: false,
                streaming: c.streaming,
                configured: !c.api_key.is_empty(),
            }),
            "gemini" => self.providers.gemini.as_ref().map(|c| ProviderConfigInfo {
                name: "gemini".to_string(),
                model: c.model.clone(),
                is_local: false,
                streaming: c.streaming,
                configured: !c.api_key.is_empty(),
            }),
            _ => None,
        }
    }
    
    /// Get all configured providers
    pub fn get_configured_providers(&self) -> Vec<String> {
        let mut providers = Vec::new();
        
        if self.providers.openai.as_ref().map(|c| !c.api_key.is_empty()).unwrap_or(false) {
            providers.push("openai".to_string());
        }
        
        if self.providers.ollama.is_some() {
            providers.push("ollama".to_string());
        }
        
        if self.providers.anthropic.as_ref().map(|c| !c.api_key.is_empty()).unwrap_or(false) {
            providers.push("anthropic".to_string());
        }
        
        if self.providers.gemini.as_ref().map(|c| !c.api_key.is_empty()).unwrap_or(false) {
            providers.push("gemini".to_string());
        }
        
        providers
    }
    
    /// Check if local-only mode is enabled and enforced
    pub fn is_local_only(&self) -> bool {
        self.providers.local_only
    }
    
    /// Get primary provider name
    pub fn get_primary_provider(&self) -> &str {
        &self.providers.primary
    }
    
    /// Get fallback providers
    pub fn get_fallback_providers(&self) -> &[String] {
        &self.providers.fallback
    }
    
    /// Get providers filtered by privacy settings
    pub fn get_privacy_filtered_providers(&self) -> Vec<String> {
        let all_providers = self.get_configured_providers();
        
        if self.providers.local_only {
            // Only return local providers
            all_providers.into_iter()
                .filter(|provider| self.is_provider_local(provider))
                .collect()
        } else {
            all_providers
        }
    }
    
    /// Check if a provider is local (doesn't send data to external services)
    pub fn is_provider_local(&self, provider: &str) -> bool {
        match provider {
            "ollama" => self.providers.ollama.as_ref()
                .map(|c| c.is_local)
                .unwrap_or(false),
            "openai" | "anthropic" | "gemini" => false,
            _ => false,
        }
    }
    
    /// Get privacy-compliant provider ordering
    pub fn get_privacy_compliant_provider_order(&self) -> Vec<String> {
        let mut providers = Vec::new();
        let filtered_providers = self.get_privacy_filtered_providers();
        
        // Add primary provider if it's privacy-compliant
        if filtered_providers.contains(&self.providers.primary) {
            providers.push(self.providers.primary.clone());
        }
        
        // Add fallback providers that are privacy-compliant
        for fallback in &self.providers.fallback {
            if filtered_providers.contains(fallback) && !providers.contains(fallback) {
                providers.push(fallback.clone());
            }
        }
        
        // If no providers are available due to privacy restrictions, log warning
        if providers.is_empty() && !filtered_providers.is_empty() {
            tracing::warn!("No privacy-compliant providers available for current configuration");
        }
        
        providers
    }
    
    /// Validate privacy settings consistency
    pub fn validate_privacy_settings(&self) -> Result<(), DaemonError> {
        if self.providers.local_only {
            let local_providers: Vec<_> = self.get_configured_providers()
                .into_iter()
                .filter(|p| self.is_provider_local(p))
                .collect();
            
            if local_providers.is_empty() {
                return Err(DaemonError::ConfigError(
                    "Local-only mode is enabled but no local providers are configured. Please configure Ollama with is_local=true.".to_string()
                ));
            }
            
            // Check if primary provider is local
            if !self.is_provider_local(&self.providers.primary) {
                return Err(DaemonError::ConfigError(
                    format!("Local-only mode is enabled but primary provider '{}' is not local. Consider setting primary to 'ollama' or disable local-only mode.", self.providers.primary)
                ));
            }
        }
        
        // Validate privacy filter settings
        if !self.privacy.share_history && !self.privacy.share_env {
            tracing::warn!("Both history and environment sharing are disabled. AI suggestions may be less accurate.");
        }
        
        if self.privacy.exclude_patterns.is_empty() && self.privacy.sanitize_commands {
            tracing::warn!("Command sanitization is enabled but no exclude patterns are configured.");
        }
        
        Ok(())
    }
    
    /// Update provider configuration at runtime
    pub fn update_provider_settings(&mut self, updates: ProviderConfigUpdate) -> Result<(), DaemonError> {
        if let Some(primary) = updates.primary {
            if self.get_provider_config(&primary).is_some() {
                self.providers.primary = primary;
            } else {
                return Err(DaemonError::ConfigError(
                    format!("Cannot set unconfigured provider '{}' as primary", primary)
                ));
            }
        }
        
        if let Some(fallback) = updates.fallback {
            self.providers.fallback = fallback;
        }
        
        if let Some(local_only) = updates.local_only {
            self.providers.local_only = local_only;
        }
        
        Ok(())
    }
    
    /// Get configuration summary for diagnostics
    pub fn get_summary(&self) -> ConfigSummary {
        let primary_model = self.get_provider_config(&self.providers.primary)
            .map(|p| p.model)
            .unwrap_or_else(|| "unknown".to_string());
        
        ConfigSummary {
            version: self.version.clone(),
            primary_provider: self.providers.primary.clone(),
            primary_model,
            configured_providers: self.get_configured_providers(),
            local_only: self.providers.local_only,
            cache_size_mb: self.cache.max_size_mb,
            cache_ttl_secs: self.cache.default_ttl_secs,
            socket_path: self.ipc.socket_path.display().to_string(),
            enabled: self.runtime.enabled,
            log_level: self.runtime.log_level.clone(),
            privacy_share_history: self.privacy.share_history,
            privacy_share_env: self.privacy.share_env,
        }
    }
    
    /// Get detailed configuration validation report
    pub fn get_validation_report(&self) -> ConfigValidationReport {
        let mut report = ConfigValidationReport {
            valid: true,
            errors: Vec::new(),
            warnings: Vec::new(),
            env_overrides: Vec::new(),
        };
        
        // Check for environment variable overrides
        let env_vars = [
            ("ZSH_AI_PRIMARY_PROVIDER", "Primary provider"),
            ("ZSH_AI_FALLBACK_PROVIDERS", "Fallback providers"),
            ("ZSH_AI_LOCAL_ONLY", "Local-only mode"),
            ("OPENAI_API_KEY", "OpenAI API key"),
            ("OPENAI_MODEL", "OpenAI model"),
            ("OLLAMA_BASE_URL", "Ollama base URL"),
            ("OLLAMA_MODEL", "Ollama model"),
            ("ANTHROPIC_API_KEY", "Anthropic API key"),
            ("GEMINI_API_KEY", "Gemini API key"),
        ];
        
        for (env_var, description) in env_vars {
            if std::env::var(env_var).is_ok() {
                report.env_overrides.push(format!("{}: {}", env_var, description));
            }
        }
        
        // Validate provider configuration
        if let Err(e) = self.validate() {
            report.valid = false;
            report.errors.push(format!("Configuration validation failed: {}", e));
        }
        
        // Check for potential issues
        if self.get_configured_providers().is_empty() {
            report.warnings.push("No providers are configured".to_string());
        }
        
        if self.providers.local_only && !self.providers.ollama.as_ref().map(|c| c.is_local).unwrap_or(false) {
            report.warnings.push("Local-only mode enabled but no local providers configured".to_string());
        }
        
        report
    }
    
    /// Create a privacy-focused configuration with local-only providers
    pub fn privacy_focused_default() -> Self {
        let mut config = Self::default();
        
        // Enable local-only mode
        config.providers.local_only = true;
        config.providers.primary = "ollama".to_string();
        config.providers.fallback = vec![];
        
        // Configure Ollama as local provider
        config.providers.ollama = Some(OllamaProviderConfig {
            base_url: default_ollama_base_url(),
            model: default_ollama_model(),
            is_local: true,
            timeout_secs: default_ollama_timeout(),
            max_concurrent_requests: default_max_concurrent(),
            streaming: default_true(),
            auth_token: None,
        });
        
        // Disable external providers
        config.providers.openai = None;
        config.providers.anthropic = None;
        config.providers.gemini = None;
        
        // Enhanced privacy settings
        config.privacy.share_history = false;
        config.privacy.share_env = false;
        config.privacy.sanitize_commands = true;
        config.privacy.exclude_patterns = vec![
            "*password*".to_string(),
            "*secret*".to_string(),
            "*token*".to_string(),
            "*key*".to_string(),
            "*auth*".to_string(),
            "*ssh*".to_string(),
            "*gpg*".to_string(),
            "*api*".to_string(),
            "*credential*".to_string(),
            "*private*".to_string(),
            "*confidential*".to_string(),
        ];
        config.privacy.max_history_size = 3; // Minimal history
        
        // Disable cache persistence
        config.cache.persist = false;
        config.cache.cache_file = None;
        
        // Add privacy marker
        config.runtime.custom_settings.insert(
            "privacy_mode".to_string(), 
            "enabled".to_string()
        );
        
        config
    }
    
    /// Check if configuration is in privacy-focused mode
    pub fn is_privacy_focused(&self) -> bool {
        self.providers.local_only && 
        !self.privacy.share_history && 
        !self.privacy.share_env &&
        self.privacy.sanitize_commands
    }
    
    /// Get privacy status summary
    pub fn get_privacy_status(&self) -> PrivacyStatus {
        PrivacyStatus {
            local_only: self.providers.local_only,
            share_history: self.privacy.share_history,
            share_env: self.privacy.share_env,
            sanitize_commands: self.privacy.sanitize_commands,
            exclude_patterns_count: self.privacy.exclude_patterns.len(),
            local_providers: self.get_configured_providers()
                .into_iter()
                .filter(|p| self.is_provider_local(p))
                .collect(),
            remote_providers: self.get_configured_providers()
                .into_iter()
                .filter(|p| !self.is_provider_local(p))
                .collect(),
            privacy_focused: self.is_privacy_focused(),
        }
    }
    
    /// Switch configuration to local-only mode
    pub fn enable_local_only_mode(&mut self) -> Result<(), DaemonError> {
        // Check if Ollama is configured
        if self.providers.ollama.is_none() {
            return Err(DaemonError::ConfigError(
                "Cannot enable local-only mode: Ollama provider is not configured".to_string()
            ));
        }
        
        // Ensure Ollama is marked as local
        if let Some(ref mut ollama) = self.providers.ollama {
            ollama.is_local = true;
        }
        
        // Enable local-only mode
        self.providers.local_only = true;
        self.providers.primary = "ollama".to_string();
        self.providers.fallback = vec![];
        
        // Enhance privacy settings
        self.privacy.share_history = false;
        self.privacy.share_env = false;
        self.privacy.sanitize_commands = true;
        
        // Add privacy patterns if not already present
        let privacy_patterns = vec![
            "*api*".to_string(),
            "*credential*".to_string(),
            "*private*".to_string(),
            "*confidential*".to_string(),
        ];
        
        for pattern in privacy_patterns {
            if !self.privacy.exclude_patterns.contains(&pattern) {
                self.privacy.exclude_patterns.push(pattern);
            }
        }
        
        // Disable cache persistence
        self.cache.persist = false;
        self.cache.cache_file = None;
        
        // Add local-only marker
        self.runtime.custom_settings.insert(
            "local_only_enabled".to_string(),
            "true".to_string()
        );
        
        tracing::info!("Local-only mode enabled. All AI processing will use local providers only.");
        
        Ok(())
    }
    
    /// Disable local-only mode (allow external providers)
    pub fn disable_local_only_mode(&mut self) {
        self.providers.local_only = false;
        
        // Restore default fallback providers if available
        let mut fallback = Vec::new();
        if self.providers.openai.is_some() {
            fallback.push("openai".to_string());
        }
        if self.providers.anthropic.is_some() {
            fallback.push("anthropic".to_string());
        }
        if self.providers.gemini.is_some() {
            fallback.push("gemini".to_string());
        }
        
        self.providers.fallback = fallback;
        
        // Remove local-only marker
        self.runtime.custom_settings.remove("local_only_enabled");
        
        tracing::info!("Local-only mode disabled. External providers are now available.");
    }
}

/// Runtime configuration update structure
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
pub struct RuntimeConfigUpdate {
    pub enabled: Option<bool>,
    pub log_level: Option<String>,
    pub debug: Option<bool>,
    pub monitor_performance: Option<bool>,
    #[serde(default)]
    pub custom_settings: HashMap<String, String>,
}

/// Provider configuration update structure
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
pub struct ProviderConfigUpdate {
    pub primary: Option<String>,
    pub fallback: Option<Vec<String>>,
    pub local_only: Option<bool>,
}

/// Provider configuration information
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ProviderConfigInfo {
    pub name: String,
    pub model: String,
    pub is_local: bool,
    pub streaming: bool,
    pub configured: bool,
}

/// Configuration summary for diagnostics
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ConfigSummary {
    pub version: String,
    pub primary_provider: String,
    pub primary_model: String,
    pub configured_providers: Vec<String>,
    pub local_only: bool,
    pub cache_size_mb: usize,
    pub cache_ttl_secs: u64,
    pub socket_path: String,
    pub enabled: bool,
    pub log_level: String,
    pub privacy_share_history: bool,
    pub privacy_share_env: bool,
}

/// Configuration validation report
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ConfigValidationReport {
    pub valid: bool,
    pub errors: Vec<String>,
    pub warnings: Vec<String>,
    pub env_overrides: Vec<String>,
}

/// Privacy status information
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct PrivacyStatus {
    pub local_only: bool,
    pub share_history: bool,
    pub share_env: bool,
    pub sanitize_commands: bool,
    pub exclude_patterns_count: usize,
    pub local_providers: Vec<String>,
    pub remote_providers: Vec<String>,
    pub privacy_focused: bool,
}
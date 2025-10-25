use crate::config::PrivacyConfig;
use crate::types::{CommandContext, DaemonError};
use regex::Regex;
use std::collections::HashMap;
use std::path::PathBuf;
use tracing::{debug, warn};

/// Privacy filter for sanitizing command context before API requests
pub struct PrivacyFilter {
    config: PrivacyConfig,
    exclude_patterns: Vec<Regex>,
    sensitive_env_vars: Vec<Regex>,
    sensitive_paths: Vec<Regex>,
}

impl PrivacyFilter {
    /// Create a new privacy filter
    pub fn new(config: PrivacyConfig) -> Result<Self, DaemonError> {
        let mut exclude_patterns = Vec::new();
        let mut sensitive_env_vars = Vec::new();
        let mut sensitive_paths = Vec::new();
        
        // Compile exclude patterns
        for pattern in &config.exclude_patterns {
            let regex = Regex::new(&pattern.replace('*', ".*"))
                .map_err(|e| DaemonError::ConfigError(format!("Invalid exclude pattern '{}': {}", pattern, e)))?;
            exclude_patterns.push(regex);
        }
        
        // Default sensitive environment variable patterns
        let default_env_patterns = [
            r".*[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd].*",
            r".*[Ss][Ee][Cc][Rr][Ee][Tt].*",
            r".*[Tt][Oo][Kk][Ee][Nn].*",
            r".*[Kk][Ee][Yy].*",
            r".*[Aa][Pp][Ii]_[Kk][Ee][Yy].*",
            r".*[Aa][Cc][Cc][Ee][Ss][Ss]_[Tt][Oo][Kk][Ee][Nn].*",
            r".*[Aa][Uu][Tt][Hh].*",
            r"SSH_.*",
            r"GPG_.*",
        ];
        
        for pattern in &default_env_patterns {
            let regex = Regex::new(pattern)
                .map_err(|e| DaemonError::ConfigError(format!("Invalid env pattern '{}': {}", pattern, e)))?;
            sensitive_env_vars.push(regex);
        }
        
        // Default sensitive path patterns
        let default_path_patterns = [
            r".*/\.ssh/.*",
            r".*/\.gnupg/.*",
            r".*/\.aws/.*",
            r".*/\.config/.*",
            r".*/\.env.*",
            r".*\.key$",
            r".*\.pem$",
            r".*\.p12$",
            r".*\.pfx$",
            r".*/secrets/.*",
            r".*/private/.*",
        ];
        
        for pattern in &default_path_patterns {
            let regex = Regex::new(pattern)
                .map_err(|e| DaemonError::ConfigError(format!("Invalid path pattern '{}': {}", pattern, e)))?;
            sensitive_paths.push(regex);
        }
        
        Ok(Self {
            config,
            exclude_patterns,
            sensitive_env_vars,
            sensitive_paths,
        })
    }
    
    /// Filter and sanitize command context
    pub fn filter_context(&self, context: &CommandContext) -> CommandContext {
        let mut filtered_context = context.clone();
        
        // Filter command history
        if self.config.share_history {
            filtered_context.history = self.filter_command_history(&context.history);
        } else {
            filtered_context.history.clear();
        }
        
        // Filter environment variables
        if self.config.share_env {
            filtered_context.env_vars = self.filter_environment_variables(&context.env_vars);
        } else {
            filtered_context.env_vars.clear();
        }
        
        // Sanitize current working directory
        filtered_context.cwd = self.sanitize_path(&context.cwd);
        
        // Sanitize command prefix
        filtered_context.prefix = self.sanitize_command(&context.prefix);
        
        // Limit history size
        if filtered_context.history.len() > self.config.max_history_size {
            filtered_context.history = filtered_context.history
                .into_iter()
                .rev()
                .take(self.config.max_history_size)
                .rev()
                .collect();
        }
        
        filtered_context
    }
    
    /// Filter command history to remove sensitive commands
    fn filter_command_history(&self, history: &[String]) -> Vec<String> {
        let mut filtered = Vec::new();
        
        for command in history {
            if self.config.sanitize_commands {
                let sanitized = self.sanitize_command(command);
                if !sanitized.is_empty() && !self.is_command_excluded(&sanitized) {
                    filtered.push(sanitized);
                }
            } else if !self.is_command_excluded(command) {
                filtered.push(command.clone());
            }
        }
        
        filtered
    }
    
    /// Filter environment variables to remove sensitive ones
    fn filter_environment_variables(&self, env_vars: &HashMap<String, String>) -> HashMap<String, String> {
        let mut filtered = HashMap::new();
        
        for (key, value) in env_vars {
            if !self.is_env_var_sensitive(key) {
                // Still sanitize the value
                let sanitized_value = self.sanitize_env_value(value);
                filtered.insert(key.clone(), sanitized_value);
            } else {
                debug!("Filtered out sensitive environment variable: {}", key);
            }
        }
        
        filtered
    }
    
    /// Check if a command should be excluded
    fn is_command_excluded(&self, command: &str) -> bool {
        for pattern in &self.exclude_patterns {
            if pattern.is_match(command) {
                debug!("Command excluded by pattern: {}", command);
                return true;
            }
        }
        false
    }
    
    /// Check if an environment variable is sensitive
    fn is_env_var_sensitive(&self, key: &str) -> bool {
        for pattern in &self.sensitive_env_vars {
            if pattern.is_match(key) {
                return true;
            }
        }
        false
    }
    
    /// Sanitize a command by removing sensitive information
    fn sanitize_command(&self, command: &str) -> String {
        let mut sanitized = command.to_string();
        
        // Remove common password patterns
        let password_patterns = [
            (r"--password[=\s]+\S+", "--password=***"),
            (r"-p\s+\S+", "-p ***"),
            (r"password[=:]\S+", "password=***"),
            (r"token[=:]\S+", "token=***"),
            (r"key[=:]\S+", "key=***"),
            (r"secret[=:]\S+", "secret=***"),
        ];
        
        for (pattern, replacement) in &password_patterns {
            if let Ok(regex) = Regex::new(pattern) {
                sanitized = regex.replace_all(&sanitized, *replacement).to_string();
            }
        }
        
        // Remove URLs with credentials
        if let Ok(url_regex) = Regex::new(r"https?://[^:]+:[^@]+@[^\s]+") {
            sanitized = url_regex.replace_all(&sanitized, "https://***:***@[REDACTED]").to_string();
        }
        
        // Remove file paths that might be sensitive
        for pattern in &self.sensitive_paths {
            if pattern.is_match(&sanitized) {
                // Replace the sensitive part with a placeholder
                sanitized = pattern.replace_all(&sanitized, "[REDACTED_PATH]").to_string();
            }
        }
        
        sanitized
    }
    
    /// Sanitize environment variable value
    fn sanitize_env_value(&self, value: &str) -> String {
        // If value looks like a path, sanitize it
        if value.contains('/') || value.contains('\\') {
            return self.sanitize_path(&PathBuf::from(value)).to_string_lossy().to_string();
        }
        
        // If value looks like a URL with credentials, sanitize it
        if let Ok(url_regex) = Regex::new(r"https?://[^:]+:[^@]+@") {
            if url_regex.is_match(value) {
                return url_regex.replace_all(value, "https://***:***@").to_string();
            }
        }
        
        value.to_string()
    }
    
    /// Sanitize a file path
    fn sanitize_path(&self, path: &PathBuf) -> PathBuf {
        let path_str = path.to_string_lossy();
        
        // Check if path matches sensitive patterns
        for pattern in &self.sensitive_paths {
            if pattern.is_match(&path_str) {
                // Replace sensitive directory with placeholder
                let sanitized = pattern.replace_all(&path_str, "[REDACTED]");
                return PathBuf::from(sanitized.to_string());
            }
        }
        
        // Replace home directory with ~
        if let Some(home) = dirs::home_dir() {
            if path.starts_with(&home) {
                if let Ok(relative) = path.strip_prefix(&home) {
                    return PathBuf::from("~").join(relative);
                }
            }
        }
        
        path.clone()
    }
    
    /// Validate that context is safe to send to API
    pub fn validate_context(&self, context: &CommandContext) -> Result<(), DaemonError> {
        // Check for any remaining sensitive patterns
        let context_str = format!("{:?}", context);
        
        // Look for common sensitive patterns that might have been missed
        let sensitive_indicators = [
            r"password",
            r"secret",
            r"token",
            r"key.*=.*[a-zA-Z0-9]{20,}",
            r"[a-zA-Z0-9]{32,}", // Long alphanumeric strings (potential tokens)
        ];
        
        for pattern in &sensitive_indicators {
            if let Ok(regex) = Regex::new(&format!("(?i){}", pattern)) {
                if regex.is_match(&context_str) {
                    warn!("Potentially sensitive data detected in context");
                    // In strict mode, we might want to reject the request
                    // For now, just log a warning
                }
            }
        }
        
        Ok(())
    }
    
    /// Get privacy statistics
    pub fn get_privacy_stats(&self) -> PrivacyStats {
        PrivacyStats {
            share_history: self.config.share_history,
            share_env: self.config.share_env,
            sanitize_commands: self.config.sanitize_commands,
            exclude_patterns_count: self.config.exclude_patterns.len(),
            max_history_size: self.config.max_history_size,
        }
    }
}

/// Privacy statistics
#[derive(Debug)]
pub struct PrivacyStats {
    pub share_history: bool,
    pub share_env: bool,
    pub sanitize_commands: bool,
    pub exclude_patterns_count: usize,
    pub max_history_size: usize,
}

/// Secure API key storage and management
pub struct SecureKeyManager {
    encrypted_keys: HashMap<String, Vec<u8>>,
    key_derivation_salt: [u8; 32],
}

impl SecureKeyManager {
    /// Create a new secure key manager
    pub fn new() -> Self {
        use rand::RngCore;
        let mut salt = [0u8; 32];
        rand::thread_rng().fill_bytes(&mut salt);
        
        Self {
            encrypted_keys: HashMap::new(),
            key_derivation_salt: salt,
        }
    }
    
    /// Store an API key securely
    pub fn store_key(&mut self, service: &str, api_key: &str) -> Result<(), DaemonError> {
        // In a real implementation, you'd use proper encryption
        // For now, this is a placeholder that demonstrates the interface
        let encrypted = self.encrypt_key(api_key)?;
        self.encrypted_keys.insert(service.to_string(), encrypted);
        debug!("Stored encrypted API key for service: {}", service);
        Ok(())
    }
    
    /// Retrieve an API key
    pub fn get_key(&self, service: &str) -> Result<String, DaemonError> {
        if let Some(encrypted) = self.encrypted_keys.get(service) {
            self.decrypt_key(encrypted)
        } else {
            Err(DaemonError::ConfigError(format!("No API key found for service: {}", service)))
        }
    }
    
    /// Encrypt an API key (placeholder implementation)
    fn encrypt_key(&self, key: &str) -> Result<Vec<u8>, DaemonError> {
        // This is a placeholder - in production, use proper encryption like AES-GCM
        // with a key derived from the salt and a master password
        Ok(key.as_bytes().to_vec())
    }
    
    /// Decrypt an API key (placeholder implementation)
    fn decrypt_key(&self, encrypted: &[u8]) -> Result<String, DaemonError> {
        // This is a placeholder - in production, use proper decryption
        String::from_utf8(encrypted.to_vec())
            .map_err(|e| DaemonError::ConfigError(format!("Failed to decrypt key: {}", e)))
    }
    
    /// Clear all stored keys
    pub fn clear_keys(&mut self) {
        self.encrypted_keys.clear();
        debug!("Cleared all stored API keys");
    }
}

impl Default for SecureKeyManager {
    fn default() -> Self {
        Self::new()
    }
}
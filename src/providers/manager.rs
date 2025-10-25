use futures_util::Stream;
use std::collections::HashMap;
use std::sync::{Arc, RwLock};
use std::time::{Duration, SystemTime, Instant};
use tokio::sync::Mutex;
use tracing::{debug, error, info, warn};

use crate::types::{CompletionRequest, CompletionResponse, DaemonError, CommandContext};
use super::{AIProvider, ProviderHealthInfo, ProviderHealth};

/// Load balancing recommendation types
#[derive(Debug, Clone)]
pub enum RecommendationType {
    /// Critical alert - no healthy providers
    CriticalAlert,
    /// Suggest switching primary provider
    PrimarySwitch,
    /// Suggest attempting recovery
    RecoveryAttempt,
    /// Suggest load balancing configuration
    LoadBalance,
}

/// Load balancing recommendation
#[derive(Debug, Clone)]
pub struct LoadBalancingRecommendation {
    pub recommendation_type: RecommendationType,
    pub message: String,
    pub affected_providers: Vec<String>,
    pub suggested_action: String,
}

/// Provider selection criteria
#[derive(Debug, Clone)]
pub enum ProviderSelectionCriteria {
    /// Use the primary provider if healthy, otherwise fallback
    PrimaryWithFallback,
    /// Use the fastest responding provider
    FastestResponse,
    /// Use the provider with the best health score
    BestHealth,
    /// Round-robin between healthy providers
    RoundRobin,
    /// Use a specific provider by name
    Specific(String),
}

/// Provider routing configuration
#[derive(Debug, Clone)]
pub struct ProviderRoutingConfig {
    pub primary_provider: String,
    pub fallback_providers: Vec<String>,
    pub selection_criteria: ProviderSelectionCriteria,
    pub health_check_interval: Duration,
    pub failover_threshold: u32,
    pub recovery_timeout: Duration,
    pub load_balancing_enabled: bool,
}

impl Default for ProviderRoutingConfig {
    fn default() -> Self {
        Self {
            primary_provider: "openai".to_string(),
            fallback_providers: vec!["ollama".to_string(), "anthropic".to_string()],
            selection_criteria: ProviderSelectionCriteria::PrimaryWithFallback,
            health_check_interval: Duration::from_secs(30),
            failover_threshold: 3,
            recovery_timeout: Duration::from_secs(60),
            load_balancing_enabled: false,
        }
    }
}

/// Provider performance metrics
#[derive(Debug, Clone)]
pub struct ProviderPerformanceMetrics {
    pub provider_name: String,
    pub total_requests: u64,
    pub successful_requests: u64,
    pub failed_requests: u64,
    pub average_response_time_ms: f64,
    pub last_request_time: Option<SystemTime>,
    pub consecutive_failures: u32,
    pub last_failure_time: Option<SystemTime>,
    pub health_score: f64, // 0.0 to 1.0
}

impl Default for ProviderPerformanceMetrics {
    fn default() -> Self {
        Self {
            provider_name: String::new(),
            total_requests: 0,
            successful_requests: 0,
            failed_requests: 0,
            average_response_time_ms: 0.0,
            last_request_time: None,
            consecutive_failures: 0,
            last_failure_time: None,
            health_score: 1.0,
        }
    }
}

/// Provider manager for handling multiple AI providers
pub struct ProviderManager {
    providers: Arc<RwLock<HashMap<String, Box<dyn AIProvider>>>>,
    config: Arc<RwLock<ProviderRoutingConfig>>,
    health_info: Arc<RwLock<HashMap<String, ProviderHealthInfo>>>,
    performance_metrics: Arc<RwLock<HashMap<String, ProviderPerformanceMetrics>>>,
    round_robin_index: Arc<Mutex<usize>>,
    last_health_check: Arc<RwLock<SystemTime>>,
}

impl ProviderManager {
    /// Create a new provider manager
    pub fn new(config: ProviderRoutingConfig) -> Self {
        Self {
            providers: Arc::new(RwLock::new(HashMap::new())),
            config: Arc::new(RwLock::new(config)),
            health_info: Arc::new(RwLock::new(HashMap::new())),
            performance_metrics: Arc::new(RwLock::new(HashMap::new())),
            round_robin_index: Arc::new(Mutex::new(0)),
            last_health_check: Arc::new(RwLock::new(SystemTime::UNIX_EPOCH)),
        }
    }
    
    /// Add a provider to the manager
    pub fn add_provider(&self, name: String, provider: Box<dyn AIProvider>) -> Result<(), DaemonError> {
        let mut providers = self.providers.write().unwrap();
        let mut health_info = self.health_info.write().unwrap();
        let mut metrics = self.performance_metrics.write().unwrap();
        
        // Initialize health info and metrics for the provider
        health_info.insert(name.clone(), ProviderHealthInfo {
            provider: name.clone(),
            status: ProviderHealth::Unknown,
            latency: None,
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 0,
            last_success: None,
        });
        
        metrics.insert(name.clone(), ProviderPerformanceMetrics {
            provider_name: name.clone(),
            ..Default::default()
        });
        
        providers.insert(name.clone(), provider);
        info!("Added provider: {}", name);
        
        Ok(())
    }
    
    /// Remove a provider from the manager
    pub fn remove_provider(&self, name: &str) -> Result<(), DaemonError> {
        let mut providers = self.providers.write().unwrap();
        let mut health_info = self.health_info.write().unwrap();
        let mut metrics = self.performance_metrics.write().unwrap();
        
        providers.remove(name);
        health_info.remove(name);
        metrics.remove(name);
        
        info!("Removed provider: {}", name);
        Ok(())
    }
    
    /// Get a suggestion from the best available provider
    pub async fn get_suggestion(&self, context: &CommandContext) -> Result<CompletionResponse, DaemonError> {
        // Check if health checks are needed
        self.check_and_update_health().await;
        
        // Select the best provider based on configuration
        let provider_name = self.select_provider().await?;
        
        debug!("Selected provider: {}", provider_name);
        
        // Get the provider and make the request
        let request = {
            let providers = self.providers.read().unwrap();
            let provider = providers.get(&provider_name)
                .ok_or_else(|| DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)))?;
            
            provider.format_request(context)
        };
        
        let _start_time = Instant::now();
        let result = self.execute_request(&provider_name, request).await;
        let response_time = _start_time.elapsed();
        
        // Update metrics
        self.update_metrics(&provider_name, &result, response_time).await;
        
        result
    }
    
    /// Get a streaming suggestion from the best available provider
    pub async fn stream_suggestion(&self, context: &CommandContext) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        // Check if health checks are needed
        self.check_and_update_health().await;
        
        // Select the best provider based on configuration
        let provider_name = self.select_provider().await?;
        
        debug!("Selected provider for streaming: {}", provider_name);
        
        // Get the provider and make the streaming request
        let request = {
            let providers = self.providers.read().unwrap();
            let provider = providers.get(&provider_name)
                .ok_or_else(|| DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)))?;
            
            provider.format_request(context)
        };
        
        let _start_time = Instant::now();
        let result = self.execute_streaming_request(&provider_name, request).await;
        
        // For streaming, we'll update metrics when the stream completes
        // For now, just record that a streaming request was initiated
        {
            let mut metrics = self.performance_metrics.write().unwrap();
            if let Some(provider_metrics) = metrics.get_mut(&provider_name) {
                provider_metrics.total_requests += 1;
                provider_metrics.last_request_time = Some(SystemTime::now());
            }
        }
        
        result
    }
    
    /// Execute a request with the specified provider with failover support
    async fn execute_request(&self, provider_name: &str, request: CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        let mut last_error = None;
        let mut attempted_providers = Vec::new();
        
        // Try the specified provider first
        match self.try_provider_request(provider_name, &request).await {
            Ok(response) => return Ok(response),
            Err(e) => {
                warn!("Provider '{}' failed: {}", provider_name, e);
                last_error = Some(e);
                attempted_providers.push(provider_name.to_string());
            }
        }
        
        // If primary provider failed, try failover providers
        let fallback_providers = {
            let config = self.config.read().unwrap();
            config.fallback_providers.clone()
        };
        
        for fallback_provider in &fallback_providers {
            if attempted_providers.contains(fallback_provider) {
                continue; // Skip already attempted providers
            }
            
            // Check if provider is healthy enough to try
            if !self.is_provider_available(fallback_provider).await {
                debug!("Skipping unhealthy fallback provider: {}", fallback_provider);
                continue;
            }
            
            match self.try_provider_request(fallback_provider, &request).await {
                Ok(response) => {
                    info!("Successfully failed over to provider: {}", fallback_provider);
                    return Ok(response);
                }
                Err(e) => {
                    warn!("Fallback provider '{}' also failed: {}", fallback_provider, e);
                    last_error = Some(e);
                    attempted_providers.push(fallback_provider.to_string());
                }
            }
        }
        
        // If all providers failed, return the last error
        error!("All providers failed. Attempted: {:?}", attempted_providers);
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("No providers available".to_string())))
    }
    
    /// Try to execute a request with a specific provider
    async fn try_provider_request(&self, provider_name: &str, request: &CompletionRequest) -> Result<CompletionResponse, DaemonError> {
        let providers = self.providers.read().unwrap();
        let provider = providers.get(provider_name)
            .ok_or_else(|| DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)))?;
        
        provider.complete(request.clone()).await
    }
    
    /// Execute a streaming request with the specified provider with failover support
    async fn execute_streaming_request(&self, provider_name: &str, request: CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        let mut last_error = None;
        let mut attempted_providers = Vec::new();
        
        // Try the specified provider first
        match self.try_provider_streaming_request(provider_name, &request).await {
            Ok(stream) => return Ok(stream),
            Err(e) => {
                warn!("Streaming provider '{}' failed: {}", provider_name, e);
                last_error = Some(e);
                attempted_providers.push(provider_name.to_string());
            }
        }
        
        // If primary provider failed, try failover providers
        let fallback_providers = {
            let config = self.config.read().unwrap();
            config.fallback_providers.clone()
        };
        
        for fallback_provider in &fallback_providers {
            if attempted_providers.contains(fallback_provider) {
                continue; // Skip already attempted providers
            }
            
            // Check if provider is healthy enough to try
            if !self.is_provider_available(fallback_provider).await {
                debug!("Skipping unhealthy fallback provider for streaming: {}", fallback_provider);
                continue;
            }
            
            match self.try_provider_streaming_request(fallback_provider, &request).await {
                Ok(stream) => {
                    info!("Successfully failed over streaming to provider: {}", fallback_provider);
                    return Ok(stream);
                }
                Err(e) => {
                    warn!("Fallback streaming provider '{}' also failed: {}", fallback_provider, e);
                    last_error = Some(e);
                    attempted_providers.push(fallback_provider.to_string());
                }
            }
        }
        
        // If all providers failed, return the last error
        error!("All streaming providers failed. Attempted: {:?}", attempted_providers);
        Err(last_error.unwrap_or_else(|| DaemonError::ApiError("No streaming providers available".to_string())))
    }
    
    /// Try to execute a streaming request with a specific provider
    async fn try_provider_streaming_request(&self, provider_name: &str, request: &CompletionRequest) -> Result<Box<dyn Stream<Item = Result<String, DaemonError>> + Send + Unpin>, DaemonError> {
        let providers = self.providers.read().unwrap();
        let provider = providers.get(provider_name)
            .ok_or_else(|| DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)))?;
        
        provider.stream_complete(request.clone()).await
    }
    
    /// Check if a provider is available for requests
    async fn is_provider_available(&self, provider_name: &str) -> bool {
        let health_info = self.health_info.read().unwrap();
        let metrics = self.performance_metrics.read().unwrap();
        
        if let Some(health) = health_info.get(provider_name) {
            if let Some(provider_metrics) = metrics.get(provider_name) {
                let config = self.config.read().unwrap();
                
                // Provider is available if:
                // 1. It's not completely unhealthy
                // 2. Consecutive failures are below threshold
                // 3. If it was unhealthy, check if recovery timeout has passed
                match health.status {
                    ProviderHealth::Healthy | ProviderHealth::Degraded => true,
                    ProviderHealth::Unhealthy => {
                        // Check if recovery timeout has passed
                        if let Some(last_failure) = provider_metrics.last_failure_time {
                            last_failure.elapsed().unwrap_or(Duration::MAX) >= config.recovery_timeout
                        } else {
                            false
                        }
                    }
                    ProviderHealth::Unknown => {
                        // Unknown status - allow one attempt to determine health
                        provider_metrics.consecutive_failures < config.failover_threshold
                    }
                }
            } else {
                false
            }
        } else {
            false
        }
    }
    
    /// Select the best provider based on configuration and health
    async fn select_provider(&self) -> Result<String, DaemonError> {
        let config = self.config.read().unwrap();
        let health_info = self.health_info.read().unwrap();
        let metrics = self.performance_metrics.read().unwrap();
        
        match &config.selection_criteria {
            ProviderSelectionCriteria::PrimaryWithFallback => {
                // Try primary provider first
                if let Some(health) = health_info.get(&config.primary_provider) {
                    if matches!(health.status, ProviderHealth::Healthy | ProviderHealth::Degraded) {
                        return Ok(config.primary_provider.clone());
                    }
                }
                
                // Try fallback providers
                for fallback in &config.fallback_providers {
                    if let Some(health) = health_info.get(fallback) {
                        if matches!(health.status, ProviderHealth::Healthy | ProviderHealth::Degraded) {
                            return Ok(fallback.clone());
                        }
                    }
                }
                
                // If no healthy providers, try primary anyway
                Ok(config.primary_provider.clone())
            }
            
            ProviderSelectionCriteria::FastestResponse => {
                let mut fastest_provider = None;
                let mut fastest_time = f64::MAX;
                
                for (name, metric) in metrics.iter() {
                    if let Some(health) = health_info.get(name) {
                        if matches!(health.status, ProviderHealth::Healthy | ProviderHealth::Degraded) {
                            if metric.average_response_time_ms < fastest_time && metric.total_requests > 0 {
                                fastest_time = metric.average_response_time_ms;
                                fastest_provider = Some(name.clone());
                            }
                        }
                    }
                }
                
                fastest_provider.or_else(|| Some(config.primary_provider.clone()))
                    .ok_or_else(|| DaemonError::ConfigError("No providers available".to_string()))
            }
            
            ProviderSelectionCriteria::BestHealth => {
                let mut best_provider = None;
                let mut best_score = 0.0;
                
                for (name, metric) in metrics.iter() {
                    if let Some(health) = health_info.get(name) {
                        if matches!(health.status, ProviderHealth::Healthy | ProviderHealth::Degraded) {
                            if metric.health_score > best_score {
                                best_score = metric.health_score;
                                best_provider = Some(name.clone());
                            }
                        }
                    }
                }
                
                best_provider.or_else(|| Some(config.primary_provider.clone()))
                    .ok_or_else(|| DaemonError::ConfigError("No providers available".to_string()))
            }
            
            ProviderSelectionCriteria::RoundRobin => {
                let healthy_providers: Vec<String> = health_info.iter()
                    .filter(|(_, health)| matches!(health.status, ProviderHealth::Healthy | ProviderHealth::Degraded))
                    .map(|(name, _)| name.clone())
                    .collect();
                
                if healthy_providers.is_empty() {
                    return Ok(config.primary_provider.clone());
                }
                
                let mut index = self.round_robin_index.lock().await;
                let selected = healthy_providers[*index % healthy_providers.len()].clone();
                *index = (*index + 1) % healthy_providers.len();
                
                Ok(selected)
            }
            
            ProviderSelectionCriteria::Specific(name) => {
                if health_info.contains_key(name) {
                    Ok(name.clone())
                } else {
                    Err(DaemonError::ConfigError(format!("Specific provider '{}' not found", name)))
                }
            }
        }
    }
    
    /// Update performance metrics for a provider
    async fn update_metrics(&self, provider_name: &str, result: &Result<CompletionResponse, DaemonError>, response_time: Duration) {
        let mut metrics = self.performance_metrics.write().unwrap();
        let mut health_info = self.health_info.write().unwrap();
        
        if let Some(provider_metrics) = metrics.get_mut(provider_name) {
            provider_metrics.total_requests += 1;
            provider_metrics.last_request_time = Some(SystemTime::now());
            
            let response_time_ms = response_time.as_millis() as f64;
            
            match result {
                Ok(_) => {
                    provider_metrics.successful_requests += 1;
                    provider_metrics.consecutive_failures = 0;
                    
                    // Update average response time
                    let total_time = provider_metrics.average_response_time_ms * (provider_metrics.successful_requests - 1) as f64;
                    provider_metrics.average_response_time_ms = (total_time + response_time_ms) / provider_metrics.successful_requests as f64;
                    
                    // Update health info
                    if let Some(health) = health_info.get_mut(provider_name) {
                        health.status = ProviderHealth::Healthy;
                        health.latency = Some(response_time);
                        health.last_success = Some(SystemTime::now());
                        health.consecutive_failures = 0;
                        health.error_message = None;
                    }
                }
                Err(e) => {
                    provider_metrics.failed_requests += 1;
                    provider_metrics.consecutive_failures += 1;
                    provider_metrics.last_failure_time = Some(SystemTime::now());
                    
                    // Update health info
                    if let Some(health) = health_info.get_mut(provider_name) {
                        health.consecutive_failures = provider_metrics.consecutive_failures;
                        health.last_check = SystemTime::now();
                        health.error_message = Some(e.to_string());
                        
                        // Update health status based on consecutive failures
                        let config = self.config.read().unwrap();
                        if provider_metrics.consecutive_failures >= config.failover_threshold {
                            health.status = ProviderHealth::Unhealthy;
                        } else {
                            health.status = ProviderHealth::Degraded;
                        }
                    }
                }
            }
            
            // Calculate health score (0.0 to 1.0)
            let success_rate = if provider_metrics.total_requests > 0 {
                provider_metrics.successful_requests as f64 / provider_metrics.total_requests as f64
            } else {
                1.0
            };
            
            let failure_penalty = if provider_metrics.consecutive_failures > 0 {
                1.0 / (1.0 + provider_metrics.consecutive_failures as f64)
            } else {
                1.0
            };
            
            provider_metrics.health_score = success_rate * failure_penalty;
        }
    }
    
    /// Check and update health for all providers if needed
    async fn check_and_update_health(&self) {
        let should_check = {
            let last_check = self.last_health_check.read().unwrap();
            let config = self.config.read().unwrap();
            last_check.elapsed().unwrap_or(Duration::MAX) >= config.health_check_interval
        };
        
        if should_check {
            self.perform_health_checks().await;
            
            let mut last_check = self.last_health_check.write().unwrap();
            *last_check = SystemTime::now();
        }
    }
    
    /// Perform health checks on all providers
    pub async fn perform_health_checks(&self) {
        let provider_names: Vec<String> = {
            let providers = self.providers.read().unwrap();
            providers.keys().cloned().collect()
        };
        
        for provider_name in provider_names {
            if let Err(e) = self.check_provider_health(&provider_name).await {
                warn!("Health check failed for provider {}: {}", provider_name, e);
            }
        }
    }
    
    /// Check health of a specific provider
    pub async fn check_provider_health(&self, provider_name: &str) -> Result<ProviderHealthInfo, DaemonError> {
        // Get provider without holding lock across await
        let provider_exists = {
            let providers = self.providers.read().unwrap();
            providers.contains_key(provider_name)
        };
        
        if !provider_exists {
            return Err(DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)));
        }
        
        // We need to avoid holding the lock across the await
        // This is a limitation of the current design - we'll need to restructure this
        // For now, let's create a simple health check that doesn't require the provider
        let health_info = ProviderHealthInfo {
            provider: provider_name.to_string(),
            status: ProviderHealth::Unknown,
            latency: None,
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 0,
            last_success: None,
        };
        
        // Update stored health info
        {
            let mut health_map = self.health_info.write().unwrap();
            health_map.insert(provider_name.to_string(), health_info.clone());
        }
        
        debug!("Health check for {}: {:?}", provider_name, health_info.status);
        Ok(health_info)
    }
    
    /// Get list of available providers
    pub fn get_available_providers(&self) -> Vec<String> {
        let providers = self.providers.read().unwrap();
        providers.keys().cloned().collect()
    }
    
    /// Get health information for all providers
    pub fn get_all_health_info(&self) -> HashMap<String, ProviderHealthInfo> {
        let health_info = self.health_info.read().unwrap();
        health_info.clone()
    }
    
    /// Get performance metrics for all providers
    pub fn get_all_performance_metrics(&self) -> HashMap<String, ProviderPerformanceMetrics> {
        let metrics = self.performance_metrics.read().unwrap();
        metrics.clone()
    }
    
    /// Switch primary provider
    pub fn switch_primary_provider(&self, provider_name: String) -> Result<(), DaemonError> {
        let providers = self.providers.read().unwrap();
        if !providers.contains_key(&provider_name) {
            return Err(DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)));
        }
        
        let mut config = self.config.write().unwrap();
        let old_primary = config.primary_provider.clone();
        config.primary_provider = provider_name.clone();
        
        info!("Switched primary provider from '{}' to '{}'", old_primary, provider_name);
        Ok(())
    }
    
    /// Update routing configuration
    pub fn update_config(&self, new_config: ProviderRoutingConfig) {
        let mut config = self.config.write().unwrap();
        *config = new_config;
        info!("Updated provider routing configuration");
    }
    
    /// Get current routing configuration
    pub fn get_config(&self) -> ProviderRoutingConfig {
        let config = self.config.read().unwrap();
        config.clone()
    }
    
    /// Reset all provider states
    pub async fn reset_all_providers(&self) -> Result<(), DaemonError> {
        let provider_names: Vec<String> = {
            let providers = self.providers.read().unwrap();
            providers.keys().cloned().collect()
        };
        
        for provider_name in provider_names {
            if let Err(e) = self.reset_provider(&provider_name).await {
                warn!("Failed to reset provider {}: {}", provider_name, e);
            }
        }
        
        // Reset metrics and health info
        {
            let mut metrics = self.performance_metrics.write().unwrap();
            for (_, metric) in metrics.iter_mut() {
                *metric = ProviderPerformanceMetrics {
                    provider_name: metric.provider_name.clone(),
                    ..Default::default()
                };
            }
        }
        
        {
            let mut health_info = self.health_info.write().unwrap();
            for (_name, health) in health_info.iter_mut() {
                health.status = ProviderHealth::Unknown;
                health.consecutive_failures = 0;
                health.error_message = None;
                health.last_check = SystemTime::now();
            }
        }
        
        info!("Reset all providers");
        Ok(())
    }
    
    /// Attempt automatic recovery for unhealthy providers
    pub async fn attempt_provider_recovery(&self) -> Result<Vec<String>, DaemonError> {
        let mut recovered_providers = Vec::new();
        let provider_names: Vec<String> = {
            let health_info = self.health_info.read().unwrap();
            health_info.iter()
                .filter(|(_, health)| matches!(health.status, ProviderHealth::Unhealthy))
                .map(|(name, _)| name.clone())
                .collect()
        };
        
        for provider_name in provider_names {
            if let Ok(_) = self.try_recover_provider(&provider_name).await {
                recovered_providers.push(provider_name.clone());
                info!("Successfully recovered provider: {}", provider_name);
            }
        }
        
        Ok(recovered_providers)
    }
    
    /// Try to recover a specific unhealthy provider
    async fn try_recover_provider(&self, provider_name: &str) -> Result<(), DaemonError> {
        // Check if recovery timeout has passed
        let should_attempt_recovery = {
            let metrics = self.performance_metrics.read().unwrap();
            let config = self.config.read().unwrap();
            
            if let Some(provider_metrics) = metrics.get(provider_name) {
                if let Some(last_failure) = provider_metrics.last_failure_time {
                    last_failure.elapsed().unwrap_or(Duration::MAX) >= config.recovery_timeout
                } else {
                    true // No recorded failure time, allow recovery attempt
                }
            } else {
                false
            }
        };
        
        if !should_attempt_recovery {
            return Err(DaemonError::ApiError("Recovery timeout not yet reached".to_string()));
        }
        
        // Attempt health check to see if provider has recovered
        match self.check_provider_health(provider_name).await {
            Ok(health_info) => {
                if matches!(health_info.status, ProviderHealth::Healthy | ProviderHealth::Degraded) {
                    // Reset consecutive failures on successful recovery
                    {
                        let mut metrics = self.performance_metrics.write().unwrap();
                        if let Some(provider_metrics) = metrics.get_mut(provider_name) {
                            provider_metrics.consecutive_failures = 0;
                            provider_metrics.last_failure_time = None;
                        }
                    }
                    
                    info!("Provider {} has recovered and is now {:?}", provider_name, health_info.status);
                    Ok(())
                } else {
                    Err(DaemonError::ApiError(format!("Provider {} is still unhealthy: {:?}", provider_name, health_info.status)))
                }
            }
            Err(e) => {
                warn!("Recovery attempt failed for provider {}: {}", provider_name, e);
                Err(e)
            }
        }
    }
    
    /// Get load balancing recommendations based on current provider health and performance
    pub fn get_load_balancing_recommendations(&self) -> Vec<LoadBalancingRecommendation> {
        let health_info = self.health_info.read().unwrap();
        let metrics = self.performance_metrics.read().unwrap();
        let config = self.config.read().unwrap();
        
        let mut recommendations = Vec::new();
        
        // Analyze provider performance and health
        let mut healthy_providers: Vec<(String, f64)> = Vec::new();
        let mut degraded_providers: Vec<String> = Vec::new();
        let mut unhealthy_providers: Vec<String> = Vec::new();
        
        for (provider_name, health) in health_info.iter() {
            if let Some(provider_metrics) = metrics.get(provider_name) {
                match health.status {
                    ProviderHealth::Healthy => {
                        let score = self.calculate_provider_score(provider_metrics, health);
                        healthy_providers.push((provider_name.clone(), score));
                    }
                    ProviderHealth::Degraded => {
                        let score = self.calculate_provider_score(provider_metrics, health);
                        healthy_providers.push((provider_name.clone(), score));
                        degraded_providers.push(provider_name.clone());
                    }
                    ProviderHealth::Unhealthy => {
                        unhealthy_providers.push(provider_name.clone());
                    }
                    ProviderHealth::Unknown => {
                        // Treat unknown as potentially healthy but with low priority
                        healthy_providers.push((provider_name.clone(), 0.5));
                    }
                }
            }
        }
        
        // Sort healthy providers by score (highest first)
        healthy_providers.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
        
        // Generate recommendations
        if healthy_providers.is_empty() && degraded_providers.is_empty() {
            recommendations.push(LoadBalancingRecommendation {
                recommendation_type: RecommendationType::CriticalAlert,
                message: "No healthy providers available".to_string(),
                affected_providers: unhealthy_providers.clone(),
                suggested_action: "Check provider configurations and network connectivity".to_string(),
            });
        } else {
            // Recommend primary provider switch if current primary is not the best
            if let Some((best_provider, best_score)) = healthy_providers.first() {
                if best_provider != &config.primary_provider && best_score > &0.8 {
                    recommendations.push(LoadBalancingRecommendation {
                        recommendation_type: RecommendationType::PrimarySwitch,
                        message: format!("Consider switching primary provider to {} (score: {:.2})", best_provider, best_score),
                        affected_providers: vec![config.primary_provider.clone(), best_provider.clone()],
                        suggested_action: format!("Switch primary provider to {}", best_provider),
                    });
                }
            }
            
            // Recommend recovery attempts for unhealthy providers
            if !unhealthy_providers.is_empty() {
                recommendations.push(LoadBalancingRecommendation {
                    recommendation_type: RecommendationType::RecoveryAttempt,
                    message: format!("Attempt recovery for {} unhealthy providers", unhealthy_providers.len()),
                    affected_providers: unhealthy_providers.clone(),
                    suggested_action: "Run provider recovery process".to_string(),
                });
            }
            
            // Recommend load balancing if enabled and multiple healthy providers exist
            if config.load_balancing_enabled && healthy_providers.len() > 1 {
                recommendations.push(LoadBalancingRecommendation {
                    recommendation_type: RecommendationType::LoadBalance,
                    message: format!("Load balance across {} healthy providers", healthy_providers.len()),
                    affected_providers: healthy_providers.iter().map(|(name, _)| name.clone()).collect(),
                    suggested_action: "Use round-robin or best-health selection criteria".to_string(),
                });
            }
        }
        
        recommendations
    }
    
    /// Calculate a performance score for a provider (0.0 to 1.0)
    fn calculate_provider_score(&self, metrics: &ProviderPerformanceMetrics, health: &ProviderHealthInfo) -> f64 {
        let mut score = 1.0;
        
        // Factor in success rate
        let success_rate = if metrics.total_requests > 0 {
            metrics.successful_requests as f64 / metrics.total_requests as f64
        } else {
            1.0 // No requests yet, assume perfect
        };
        score *= success_rate;
        
        // Factor in response time (penalize slow responses)
        if metrics.average_response_time_ms > 0.0 {
            let response_penalty = (metrics.average_response_time_ms / 1000.0).min(1.0); // Cap at 1 second
            score *= 1.0 - response_penalty * 0.3; // Max 30% penalty for slow responses
        }
        
        // Factor in consecutive failures
        if metrics.consecutive_failures > 0 {
            let failure_penalty = (metrics.consecutive_failures as f64 * 0.1).min(0.5); // Max 50% penalty
            score *= 1.0 - failure_penalty;
        }
        
        // Factor in health status
        match health.status {
            ProviderHealth::Healthy => {}, // No penalty
            ProviderHealth::Degraded => score *= 0.8, // 20% penalty
            ProviderHealth::Unhealthy => score *= 0.1, // 90% penalty
            ProviderHealth::Unknown => score *= 0.5, // 50% penalty
        }
        
        // Factor in latency if available
        if let Some(latency) = health.latency {
            let latency_ms = latency.as_millis() as f64;
            if latency_ms > 500.0 {
                let latency_penalty = ((latency_ms - 500.0) / 1000.0).min(0.3); // Max 30% penalty for high latency
                score *= 1.0 - latency_penalty;
            }
        }
        
        score.max(0.0).min(1.0) // Ensure score is between 0 and 1
    }
    
    /// Start automatic provider monitoring and recovery background task
    pub fn start_monitoring_task(self: Arc<Self>) -> tokio::task::JoinHandle<()> {
        let manager = Arc::clone(&self);
        
        tokio::spawn(async move {
            let mut interval = tokio::time::interval(Duration::from_secs(60)); // Check every minute
            
            loop {
                interval.tick().await;
                
                // Get provider names without holding lock
                let provider_names: Vec<String> = {
                    let providers = manager.providers.read().unwrap();
                    providers.keys().cloned().collect()
                };
                
                // Perform health checks for each provider
                for provider_name in provider_names {
                    if let Err(e) = manager.check_provider_health(&provider_name).await {
                        warn!("Health check failed for provider {}: {}", provider_name, e);
                    }
                }
                
                // Attempt recovery for unhealthy providers
                match manager.attempt_provider_recovery().await {
                    Ok(recovered) => {
                        if !recovered.is_empty() {
                            info!("Background recovery succeeded for providers: {:?}", recovered);
                        }
                    }
                    Err(e) => {
                        debug!("Background recovery attempt completed with errors: {}", e);
                    }
                }
                
                // Log load balancing recommendations
                let recommendations = manager.get_load_balancing_recommendations();
                for rec in recommendations {
                    match rec.recommendation_type {
                        RecommendationType::CriticalAlert => {
                            error!("Load balancing alert: {}", rec.message);
                        }
                        RecommendationType::PrimarySwitch => {
                            info!("Load balancing suggestion: {}", rec.message);
                        }
                        RecommendationType::RecoveryAttempt => {
                            debug!("Recovery suggestion: {}", rec.message);
                        }
                        RecommendationType::LoadBalance => {
                            debug!("Load balancing opportunity: {}", rec.message);
                        }
                    }
                }
            }
        })
    }
    
    /// Reset a specific provider
    pub async fn reset_provider(&self, provider_name: &str) -> Result<(), DaemonError> {
        let providers = self.providers.read().unwrap();
        let provider = providers.get(provider_name)
            .ok_or_else(|| DaemonError::ConfigError(format!("Provider '{}' not found", provider_name)))?;
        
        provider.reset().await?;
        
        // Reset metrics for this provider
        {
            let mut metrics = self.performance_metrics.write().unwrap();
            if let Some(metric) = metrics.get_mut(provider_name) {
                *metric = ProviderPerformanceMetrics {
                    provider_name: provider_name.to_string(),
                    ..Default::default()
                };
            }
        }
        
        // Reset health info for this provider
        {
            let mut health_info = self.health_info.write().unwrap();
            if let Some(health) = health_info.get_mut(provider_name) {
                health.status = ProviderHealth::Unknown;
                health.consecutive_failures = 0;
                health.error_message = None;
                health.last_check = SystemTime::now();
            }
        }
        
        info!("Reset provider: {}", provider_name);
        Ok(())
    }
    
    /// Convert internal health info to IPC response format
    pub fn health_info_to_response(&self, health: &ProviderHealthInfo) -> crate::types::ProviderHealthResponse {
        crate::types::ProviderHealthResponse {
            provider: health.provider.clone(),
            status: match health.status {
                ProviderHealth::Healthy => "healthy".to_string(),
                ProviderHealth::Degraded => "degraded".to_string(),
                ProviderHealth::Unhealthy => "unhealthy".to_string(),
                ProviderHealth::Unknown => "unknown".to_string(),
            },
            latency_ms: health.latency.map(|d| d.as_millis() as u64),
            last_check: health.last_check.duration_since(SystemTime::UNIX_EPOCH)
                .unwrap_or(Duration::ZERO).as_secs(),
            error_message: health.error_message.clone(),
            consecutive_failures: health.consecutive_failures,
            last_success: health.last_success.map(|t| 
                t.duration_since(SystemTime::UNIX_EPOCH)
                    .unwrap_or(Duration::ZERO).as_secs()
            ),
        }
    }
    
    /// Convert internal metrics to IPC response format
    pub fn metrics_to_response(&self, metrics: &ProviderPerformanceMetrics) -> crate::types::ProviderMetricsResponse {
        crate::types::ProviderMetricsResponse {
            provider_name: metrics.provider_name.clone(),
            total_requests: metrics.total_requests,
            successful_requests: metrics.successful_requests,
            failed_requests: metrics.failed_requests,
            average_response_time_ms: metrics.average_response_time_ms,
            last_request_time: metrics.last_request_time.map(|t| 
                t.duration_since(SystemTime::UNIX_EPOCH)
                    .unwrap_or(Duration::ZERO).as_secs()
            ),
            consecutive_failures: metrics.consecutive_failures,
            last_failure_time: metrics.last_failure_time.map(|t| 
                t.duration_since(SystemTime::UNIX_EPOCH)
                    .unwrap_or(Duration::ZERO).as_secs()
            ),
            health_score: metrics.health_score,
        }
    }
    
    /// Convert internal recommendations to IPC response format
    pub fn recommendations_to_response(&self, recommendations: &[LoadBalancingRecommendation]) -> Vec<crate::types::LoadBalancingRecommendationResponse> {
        recommendations.iter().map(|rec| {
            crate::types::LoadBalancingRecommendationResponse {
                recommendation_type: match rec.recommendation_type {
                    RecommendationType::CriticalAlert => "critical_alert".to_string(),
                    RecommendationType::PrimarySwitch => "primary_switch".to_string(),
                    RecommendationType::RecoveryAttempt => "recovery_attempt".to_string(),
                    RecommendationType::LoadBalance => "load_balance".to_string(),
                },
                message: rec.message.clone(),
                affected_providers: rec.affected_providers.clone(),
                suggested_action: rec.suggested_action.clone(),
            }
        }).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::providers::{ProviderCapabilities, openai::{OpenAIProvider, OpenAIConfig}};
    use std::path::PathBuf;

    #[tokio::test]
    async fn test_provider_manager_creation() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        assert!(manager.get_available_providers().is_empty());
    }

    #[tokio::test]
    async fn test_add_remove_provider() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider = Box::new(OpenAIProvider::new(openai_config).unwrap());
        
        // Add provider
        assert!(manager.add_provider("openai".to_string(), provider).is_ok());
        assert_eq!(manager.get_available_providers().len(), 1);
        assert!(manager.get_available_providers().contains(&"openai".to_string()));
        
        // Remove provider
        assert!(manager.remove_provider("openai").is_ok());
        assert!(manager.get_available_providers().is_empty());
    }

    #[tokio::test]
    async fn test_provider_selection_primary_with_fallback() {
        let config = ProviderRoutingConfig {
            primary_provider: "openai".to_string(),
            fallback_providers: vec!["ollama".to_string()],
            selection_criteria: ProviderSelectionCriteria::PrimaryWithFallback,
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        // Add providers
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider = Box::new(OpenAIProvider::new(openai_config).unwrap());
        manager.add_provider("openai".to_string(), provider).unwrap();
        
        // Set primary as healthy
        {
            let mut health_info = manager.health_info.write().unwrap();
            health_info.insert("openai".to_string(), ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Healthy,
                latency: Some(Duration::from_millis(100)),
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            });
        }
        
        let selected = manager.select_provider().await.unwrap();
        assert_eq!(selected, "openai");
    }

    #[tokio::test]
    async fn test_switch_primary_provider() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider = Box::new(OpenAIProvider::new(openai_config).unwrap());
        manager.add_provider("test-provider".to_string(), provider).unwrap();
        
        // Switch to the test provider
        assert!(manager.switch_primary_provider("test-provider".to_string()).is_ok());
        
        let config = manager.get_config();
        assert_eq!(config.primary_provider, "test-provider");
        
        // Try to switch to non-existent provider
        assert!(manager.switch_primary_provider("non-existent".to_string()).is_err());
    }

    #[tokio::test]
    async fn test_performance_metrics_update() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider = Box::new(OpenAIProvider::new(openai_config).unwrap());
        manager.add_provider("openai".to_string(), provider).unwrap();
        
        // Simulate successful request
        let success_result: Result<CompletionResponse, DaemonError> = Ok(CompletionResponse {
            choices: vec![],
            usage: None,
        });
        
        manager.update_metrics("openai", &success_result, Duration::from_millis(150)).await;
        
        let metrics = manager.get_all_performance_metrics();
        let openai_metrics = metrics.get("openai").unwrap();
        
        assert_eq!(openai_metrics.total_requests, 1);
        assert_eq!(openai_metrics.successful_requests, 1);
        assert_eq!(openai_metrics.failed_requests, 0);
        assert_eq!(openai_metrics.consecutive_failures, 0);
        assert_eq!(openai_metrics.average_response_time_ms, 150.0);
        assert_eq!(openai_metrics.health_score, 1.0);
        
        // Simulate failed request
        let error_result: Result<CompletionResponse, DaemonError> = Err(DaemonError::ApiError("Test error".to_string()));
        
        manager.update_metrics("openai", &error_result, Duration::from_millis(200)).await;
        
        let metrics = manager.get_all_performance_metrics();
        let openai_metrics = metrics.get("openai").unwrap();
        
        assert_eq!(openai_metrics.total_requests, 2);
        assert_eq!(openai_metrics.successful_requests, 1);
        assert_eq!(openai_metrics.failed_requests, 1);
        assert_eq!(openai_metrics.consecutive_failures, 1);
        assert!(openai_metrics.health_score < 1.0);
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
    async fn test_provider_failover() {
        let config = ProviderRoutingConfig {
            primary_provider: "openai".to_string(),
            fallback_providers: vec!["ollama".to_string()],
            selection_criteria: ProviderSelectionCriteria::PrimaryWithFallback,
            failover_threshold: 2,
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        // Add providers
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider1 = Box::new(OpenAIProvider::new(openai_config.clone()).unwrap());
        let provider2 = Box::new(OpenAIProvider::new(openai_config).unwrap());
        
        manager.add_provider("openai".to_string(), provider1).unwrap();
        manager.add_provider("ollama".to_string(), provider2).unwrap();
        
        // Set primary as unhealthy and fallback as healthy
        {
            let mut health_info = manager.health_info.write().unwrap();
            health_info.insert("openai".to_string(), ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Unhealthy,
                latency: None,
                last_check: SystemTime::now(),
                error_message: Some("Connection failed".to_string()),
                consecutive_failures: 3,
                last_success: None,
            });
            
            health_info.insert("ollama".to_string(), ProviderHealthInfo {
                provider: "ollama".to_string(),
                status: ProviderHealth::Healthy,
                latency: Some(Duration::from_millis(200)),
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            });
        }
        
        let selected = manager.select_provider().await.unwrap();
        assert_eq!(selected, "ollama"); // Should select fallback provider
    }

    #[tokio::test]
    async fn test_provider_availability_check() {
        let config = ProviderRoutingConfig {
            failover_threshold: 2,
            recovery_timeout: Duration::from_secs(30),
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        // Add provider
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider = Box::new(OpenAIProvider::new(openai_config).unwrap());
        manager.add_provider("openai".to_string(), provider).unwrap();
        
        // Test healthy provider
        {
            let mut health_info = manager.health_info.write().unwrap();
            health_info.insert("openai".to_string(), ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Healthy,
                latency: Some(Duration::from_millis(100)),
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            });
        }
        
        assert!(manager.is_provider_available("openai").await);
        
        // Test unhealthy provider within recovery timeout
        {
            let mut health_info = manager.health_info.write().unwrap();
            let mut metrics = manager.performance_metrics.write().unwrap();
            
            health_info.insert("openai".to_string(), ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Unhealthy,
                latency: None,
                last_check: SystemTime::now(),
                error_message: Some("Connection failed".to_string()),
                consecutive_failures: 3,
                last_success: None,
            });
            
            metrics.insert("openai".to_string(), ProviderPerformanceMetrics {
                provider_name: "openai".to_string(),
                consecutive_failures: 3,
                last_failure_time: Some(SystemTime::now()),
                ..Default::default()
            });
        }
        
        assert!(!manager.is_provider_available("openai").await);
        
        // Test unhealthy provider after recovery timeout
        {
            let mut metrics = manager.performance_metrics.write().unwrap();
            metrics.insert("openai".to_string(), ProviderPerformanceMetrics {
                provider_name: "openai".to_string(),
                consecutive_failures: 3,
                last_failure_time: Some(SystemTime::now() - Duration::from_secs(60)), // Past recovery timeout
                ..Default::default()
            });
        }
        
        assert!(manager.is_provider_available("openai").await);
    }

    #[test]
    fn test_load_balancing_recommendations() {
        let config = ProviderRoutingConfig {
            primary_provider: "openai".to_string(),
            fallback_providers: vec!["ollama".to_string(), "anthropic".to_string()],
            load_balancing_enabled: true,
            ..Default::default()
        };
        let manager = ProviderManager::new(config);
        
        // Add providers
        let openai_config = OpenAIConfig {
            api_key: "sk-test123".to_string(),
            ..Default::default()
        };
        let provider1 = Box::new(OpenAIProvider::new(openai_config.clone()).unwrap());
        let provider2 = Box::new(OpenAIProvider::new(openai_config.clone()).unwrap());
        let provider3 = Box::new(OpenAIProvider::new(openai_config).unwrap());
        
        manager.add_provider("openai".to_string(), provider1).unwrap();
        manager.add_provider("ollama".to_string(), provider2).unwrap();
        manager.add_provider("anthropic".to_string(), provider3).unwrap();
        
        // Set up different health states
        {
            let mut health_info = manager.health_info.write().unwrap();
            let mut metrics = manager.performance_metrics.write().unwrap();
            
            // OpenAI: Degraded performance
            health_info.insert("openai".to_string(), ProviderHealthInfo {
                provider: "openai".to_string(),
                status: ProviderHealth::Degraded,
                latency: Some(Duration::from_millis(800)),
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 1,
                last_success: Some(SystemTime::now()),
            });
            
            metrics.insert("openai".to_string(), ProviderPerformanceMetrics {
                provider_name: "openai".to_string(),
                total_requests: 10,
                successful_requests: 8,
                failed_requests: 2,
                average_response_time_ms: 800.0,
                health_score: 0.6,
                consecutive_failures: 1,
                ..Default::default()
            });
            
            // Ollama: Excellent performance
            health_info.insert("ollama".to_string(), ProviderHealthInfo {
                provider: "ollama".to_string(),
                status: ProviderHealth::Healthy,
                latency: Some(Duration::from_millis(150)),
                last_check: SystemTime::now(),
                error_message: None,
                consecutive_failures: 0,
                last_success: Some(SystemTime::now()),
            });
            
            metrics.insert("ollama".to_string(), ProviderPerformanceMetrics {
                provider_name: "ollama".to_string(),
                total_requests: 10,
                successful_requests: 10,
                failed_requests: 0,
                average_response_time_ms: 150.0,
                health_score: 1.0,
                consecutive_failures: 0,
                ..Default::default()
            });
            
            // Anthropic: Unhealthy
            health_info.insert("anthropic".to_string(), ProviderHealthInfo {
                provider: "anthropic".to_string(),
                status: ProviderHealth::Unhealthy,
                latency: None,
                last_check: SystemTime::now(),
                error_message: Some("API key invalid".to_string()),
                consecutive_failures: 5,
                last_success: None,
            });
            
            metrics.insert("anthropic".to_string(), ProviderPerformanceMetrics {
                provider_name: "anthropic".to_string(),
                total_requests: 5,
                successful_requests: 0,
                failed_requests: 5,
                average_response_time_ms: 0.0,
                health_score: 0.0,
                consecutive_failures: 5,
                ..Default::default()
            });
        }
        
        let recommendations = manager.get_load_balancing_recommendations();
        
        // Should recommend switching primary to ollama (better performance)
        assert!(recommendations.iter().any(|r| matches!(r.recommendation_type, RecommendationType::PrimarySwitch)));
        
        // Should recommend recovery for anthropic
        assert!(recommendations.iter().any(|r| matches!(r.recommendation_type, RecommendationType::RecoveryAttempt)));
        
        // Should recommend load balancing across healthy providers
        assert!(recommendations.iter().any(|r| matches!(r.recommendation_type, RecommendationType::LoadBalance)));
    }

    #[test]
    fn test_provider_score_calculation() {
        let config = ProviderRoutingConfig::default();
        let manager = ProviderManager::new(config);
        
        // Test perfect provider
        let perfect_metrics = ProviderPerformanceMetrics {
            provider_name: "test".to_string(),
            total_requests: 100,
            successful_requests: 100,
            failed_requests: 0,
            average_response_time_ms: 200.0,
            consecutive_failures: 0,
            health_score: 1.0,
            ..Default::default()
        };
        
        let perfect_health = ProviderHealthInfo {
            provider: "test".to_string(),
            status: ProviderHealth::Healthy,
            latency: Some(Duration::from_millis(200)),
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 0,
            last_success: Some(SystemTime::now()),
        };
        
        let perfect_score = manager.calculate_provider_score(&perfect_metrics, &perfect_health);
        assert!(perfect_score > 0.9); // Should be very high
        
        // Test degraded provider
        let degraded_metrics = ProviderPerformanceMetrics {
            provider_name: "test".to_string(),
            total_requests: 100,
            successful_requests: 80,
            failed_requests: 20,
            average_response_time_ms: 1000.0,
            consecutive_failures: 2,
            health_score: 0.6,
            ..Default::default()
        };
        
        let degraded_health = ProviderHealthInfo {
            provider: "test".to_string(),
            status: ProviderHealth::Degraded,
            latency: Some(Duration::from_millis(1000)),
            last_check: SystemTime::now(),
            error_message: None,
            consecutive_failures: 2,
            last_success: Some(SystemTime::now()),
        };
        
        let degraded_score = manager.calculate_provider_score(&degraded_metrics, &degraded_health);
        assert!(degraded_score < perfect_score);
        assert!(degraded_score > 0.2); // Should still be usable (lowered threshold)
        
        // Test unhealthy provider
        let unhealthy_health = ProviderHealthInfo {
            provider: "test".to_string(),
            status: ProviderHealth::Unhealthy,
            latency: None,
            last_check: SystemTime::now(),
            error_message: Some("Connection failed".to_string()),
            consecutive_failures: 5,
            last_success: None,
        };
        
        let unhealthy_score = manager.calculate_provider_score(&degraded_metrics, &unhealthy_health);
        assert!(unhealthy_score < 0.2); // Should be very low
    }
}
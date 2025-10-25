use crate::types::{CompletionRequest, CompletionResponse, ChatMessage, DaemonError};
use reqwest::Client;
use std::collections::VecDeque;
use std::sync::{Arc, RwLock, atomic::{AtomicU64, AtomicUsize, Ordering}};
use std::time::{Duration, Instant, SystemTime};
use tracing::{debug, info, warn, error};
use futures_util::stream::StreamExt;
use std::pin::Pin;
use tokio::sync::Semaphore;
use tokio::time::{sleep, timeout};

/// OpenAI API client for generating command suggestions
pub struct OpenAIClient {
    client: Client,
    api_key: String,
    base_url: String,
    model: String,
    max_tokens: u32,
    temperature: f32,
    connection_pool: Arc<Semaphore>,
    metrics: Arc<RwLock<ApiMetrics>>,
    request_queue: Arc<RwLock<VecDeque<QueuedRequest>>>,
    batch_processor: Arc<RwLock<BatchProcessor>>,
    circuit_breaker: Arc<RwLock<CircuitBreaker>>,
    retry_config: RetryConfig,
    resource_monitor: Arc<ResourceMonitor>,
    performance_optimizer: Arc<PerformanceOptimizer>,
}

/// API performance metrics
#[derive(Debug, Default)]
pub struct ApiMetrics {
    pub total_requests: u64,
    pub successful_requests: u64,
    pub failed_requests: u64,
    pub total_response_time_ms: u64,
    pub min_response_time_ms: u64,
    pub max_response_time_ms: u64,
    pub tokens_used: u64,
    pub cache_hits: u64,
    pub batch_requests: u64,
    pub connection_pool_waits: u64,
    pub network_errors: u64,
    pub timeout_errors: u64,
    pub auth_errors: u64,
    pub rate_limit_errors: u64,
    pub consecutive_failures: u64,
    pub last_failure_time: Option<SystemTime>,
    pub recovery_attempts: u64,
    pub successful_recoveries: u64,
}

/// Queued request for batching
#[derive(Debug)]
pub struct QueuedRequest {
    pub id: String,
    pub context: String,
    pub prefix: String,
    pub timestamp: Instant,
    pub priority: u8,
}

/// Batch processor for combining similar requests
#[derive(Debug)]
pub struct BatchProcessor {
    pub batch_size: usize,
    pub batch_timeout_ms: u64,
    pub last_batch_time: Option<Instant>,
    pub pending_requests: Vec<QueuedRequest>,
}

/// Circuit breaker for API failure handling
#[derive(Debug)]
pub struct CircuitBreaker {
    pub state: CircuitBreakerState,
    pub failure_count: u32,
    pub failure_threshold: u32,
    pub recovery_timeout: Duration,
    pub last_failure_time: Option<Instant>,
    pub half_open_max_calls: u32,
    pub half_open_call_count: u32,
}

/// Circuit breaker states
#[derive(Debug, Clone, PartialEq)]
pub enum CircuitBreakerState {
    Closed,   // Normal operation
    Open,     // Failing, reject all calls
    HalfOpen, // Testing recovery
}

/// Retry configuration
#[derive(Debug, Clone)]
pub struct RetryConfig {
    pub max_retries: u32,
    pub base_delay: Duration,
    pub max_delay: Duration,
    pub backoff_multiplier: f64,
    pub jitter: bool,
}

/// Error classification for recovery strategies
#[derive(Debug, Clone, PartialEq)]
pub enum ErrorType {
    Network,
    Timeout,
    Authentication,
    RateLimit,
    ServerError,
    ClientError,
    Unknown,
}

/// Circuit breaker status for diagnostics
#[derive(Debug, Clone)]
pub struct CircuitBreakerStatus {
    pub state: CircuitBreakerState,
    pub failure_count: u32,
    pub failure_threshold: u32,
    pub last_failure_time: Option<Instant>,
    pub half_open_call_count: u32,
    pub half_open_max_calls: u32,
}

/// Resource monitoring for memory and CPU usage
#[derive(Debug)]
pub struct ResourceMonitor {
    pub memory_usage_bytes: AtomicU64,
    pub max_memory_bytes: u64,
    pub active_requests: AtomicUsize,
    pub max_concurrent_requests: usize,
    pub cpu_usage_percent: AtomicU64, // Stored as percentage * 100 for precision
    pub last_gc_time: Arc<RwLock<Option<Instant>>>,
    pub gc_threshold_bytes: u64,
}

/// Performance optimization settings and state
#[derive(Debug)]
pub struct PerformanceOptimizer {
    pub adaptive_timeout: Arc<RwLock<Duration>>,
    pub base_timeout: Duration,
    pub max_timeout: Duration,
    pub min_timeout: Duration,
    pub request_size_limit: usize,
    pub response_cache_size: usize,
    pub prefetch_enabled: Arc<RwLock<bool>>,
    pub batch_optimization: Arc<RwLock<BatchOptimizationConfig>>,
    pub connection_pool_config: ConnectionPoolConfig,
}

/// Batch optimization configuration
#[derive(Debug, Clone)]
pub struct BatchOptimizationConfig {
    pub enabled: bool,
    pub max_batch_size: usize,
    pub batch_timeout_ms: u64,
    pub similarity_threshold: f32,
}

/// Connection pool configuration
#[derive(Debug, Clone)]
pub struct ConnectionPoolConfig {
    pub max_idle_per_host: usize,
    pub idle_timeout: Duration,
    pub keep_alive_timeout: Duration,
    pub tcp_nodelay: bool,
}

/// Performance metrics for optimization
#[derive(Debug, Default)]
pub struct PerformanceMetrics {
    pub avg_response_time_ms: f64,
    pub p95_response_time_ms: u64,
    pub p99_response_time_ms: u64,
    pub throughput_requests_per_sec: f64,
    pub memory_efficiency_ratio: f64,
    pub cache_hit_ratio: f64,
    pub connection_pool_utilization: f64,
}

/// Resource usage status
#[derive(Debug, Clone)]
pub struct ResourceStatus {
    pub memory_usage_bytes: u64,
    pub memory_usage_percent: f64,
    pub max_memory_bytes: u64,
    pub active_requests: usize,
    pub max_concurrent_requests: usize,
    pub cpu_usage_percent: f64,
    pub gc_recommended: bool,
}

/// Optimization recommendation
#[derive(Debug, Clone)]
pub struct OptimizationRecommendation {
    pub category: String,
    pub priority: String,
    pub description: String,
    pub action: String,
}

impl OpenAIClient {
    /// Create a new OpenAI client
    pub fn new(
        api_key: String,
        base_url: String,
        model: String,
        max_tokens: u32,
        temperature: f32,
        timeout: Duration,
        max_concurrent_requests: usize,
    ) -> Result<Self, DaemonError> {
        let client = Client::builder()
            .timeout(timeout)
            .pool_max_idle_per_host(max_concurrent_requests)
            .pool_idle_timeout(Duration::from_secs(30))
            .build()
            .map_err(|e| DaemonError::ApiError(format!("Failed to create HTTP client: {}", e)))?;
        
        // Initialize resource monitor
        let resource_monitor = Arc::new(ResourceMonitor {
            memory_usage_bytes: AtomicU64::new(0),
            max_memory_bytes: 100 * 1024 * 1024, // 100MB default
            active_requests: AtomicUsize::new(0),
            max_concurrent_requests,
            cpu_usage_percent: AtomicU64::new(0),
            last_gc_time: Arc::new(RwLock::new(None)),
            gc_threshold_bytes: 50 * 1024 * 1024, // 50MB GC threshold
        });
        
        // Initialize performance optimizer
        let performance_optimizer = Arc::new(PerformanceOptimizer {
            adaptive_timeout: Arc::new(RwLock::new(timeout)),
            base_timeout: timeout,
            max_timeout: timeout * 3,
            min_timeout: Duration::from_millis(500),
            request_size_limit: 10 * 1024, // 10KB request limit
            response_cache_size: 1000,
            prefetch_enabled: Arc::new(RwLock::new(false)),
            batch_optimization: Arc::new(RwLock::new(BatchOptimizationConfig {
                enabled: true,
                max_batch_size: 5,
                batch_timeout_ms: 100,
                similarity_threshold: 0.8,
            })),
            connection_pool_config: ConnectionPoolConfig {
                max_idle_per_host: max_concurrent_requests,
                idle_timeout: Duration::from_secs(30),
                keep_alive_timeout: Duration::from_secs(90),
                tcp_nodelay: true,
            },
        });
        
        Ok(Self {
            client,
            api_key,
            base_url,
            model,
            max_tokens,
            temperature,
            connection_pool: Arc::new(Semaphore::new(max_concurrent_requests)),
            metrics: Arc::new(RwLock::new(ApiMetrics::default())),
            request_queue: Arc::new(RwLock::new(VecDeque::new())),
            batch_processor: Arc::new(RwLock::new(BatchProcessor {
                batch_size: 3,
                batch_timeout_ms: 100,
                last_batch_time: None,
                pending_requests: Vec::new(),
            })),
            circuit_breaker: Arc::new(RwLock::new(CircuitBreaker {
                state: CircuitBreakerState::Closed,
                failure_count: 0,
                failure_threshold: 5,
                recovery_timeout: Duration::from_secs(60),
                last_failure_time: None,
                half_open_max_calls: 3,
                half_open_call_count: 0,
            })),
            retry_config: RetryConfig {
                max_retries: 3,
                base_delay: Duration::from_millis(100),
                max_delay: Duration::from_secs(10),
                backoff_multiplier: 2.0,
                jitter: true,
            },
            resource_monitor,
            performance_optimizer,
        })
    }
    
    /// Generate a command completion using OpenAI API with performance monitoring
    pub async fn complete_command(&self, context: &str, prefix: &str) -> Result<String, DaemonError> {
        self.complete_command_with_recovery(context, prefix, false).await
    }
    
    /// Generate a command completion with comprehensive error recovery
    pub async fn complete_command_with_recovery(&self, context: &str, prefix: &str, use_batching: bool) -> Result<String, DaemonError> {
        // Check circuit breaker state
        if !self.should_allow_request().await {
            return Err(DaemonError::ApiError("Circuit breaker is open - API temporarily unavailable".to_string()));
        }
        
        let mut last_error = None;
        
        // Retry with exponential backoff
        for attempt in 0..=self.retry_config.max_retries {
            match self.complete_command_with_metrics(context, prefix, use_batching).await {
                Ok(result) => {
                    // Success - reset circuit breaker
                    self.record_success().await;
                    return Ok(result);
                }
                Err(e) => {
                    last_error = Some(e.clone());
                    
                    // Classify error and determine if we should retry
                    let error_type = self.classify_error(&e);
                    if !self.should_retry(&error_type, attempt) {
                        break;
                    }
                    
                    // Record failure for circuit breaker
                    self.record_failure(&error_type).await;
                    
                    // Wait before retry (with exponential backoff and jitter)
                    if attempt < self.retry_config.max_retries {
                        let delay = self.calculate_retry_delay(attempt);
                        warn!("API request failed (attempt {}), retrying in {:?}: {}", attempt + 1, delay, e);
                        sleep(delay).await;
                    }
                }
            }
        }
        
        // All retries exhausted
        if let Some(error) = last_error {
            error!("API request failed after {} attempts: {}", self.retry_config.max_retries + 1, error);
            Err(error)
        } else {
            Err(DaemonError::ApiError("Request failed with unknown error".to_string()))
        }
    }
    
    /// Generate a command completion with detailed performance tracking
    pub async fn complete_command_with_metrics(&self, context: &str, prefix: &str, use_batching: bool) -> Result<String, DaemonError> {
        let start_time = Instant::now();
        
        // Acquire connection from pool
        let _permit = self.connection_pool.acquire().await
            .map_err(|e| DaemonError::ApiError(format!("Connection pool error: {}", e)))?;
        
        // Track pool wait time
        {
            let mut metrics = self.metrics.write().unwrap();
            metrics.connection_pool_waits += 1;
        }
        
        // Check if we should batch this request
        if use_batching && self.should_batch_request(prefix) {
            return self.add_to_batch(context, prefix).await;
        }
        
        let result = self.execute_single_request(context, prefix).await;
        
        // Record metrics
        let response_time = start_time.elapsed().as_millis() as u64;
        self.record_request_metrics(response_time, result.is_ok());
        
        result
    }
    
    /// Execute a single API request
    async fn execute_single_request(&self, context: &str, prefix: &str) -> Result<String, DaemonError> {
        let messages = self.build_messages(context, prefix);
        
        let request = CompletionRequest {
            model: self.model.clone(),
            messages,
            max_tokens: self.max_tokens,
            temperature: self.temperature,
            stream: false,
        };
        
        debug!("Sending completion request for prefix: {}", prefix);
        
        let response = self.client
            .post(&format!("{}/chat/completions", self.base_url))
            .header("Authorization", format!("Bearer {}", self.api_key))
            .header("Content-Type", "application/json")
            .json(&request)
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Request failed: {}", e)))?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "API request failed with status {}: {}", 
                status, 
                error_text
            )));
        }
        
        let completion_response: CompletionResponse = response
            .json()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Failed to parse response: {}", e)))?;
        
        // Record token usage
        if let Some(usage) = &completion_response.usage {
            let mut metrics = self.metrics.write().unwrap();
            metrics.tokens_used += usage.total_tokens as u64;
        }
        
        // Extract the completion text
        if let Some(choice) = completion_response.choices.first() {
            if let Some(message) = &choice.message {
                let suggestion = message.content.trim().to_string();
                info!("Generated suggestion: {}", suggestion);
                return Ok(suggestion);
            }
        }
        
        Err(DaemonError::ApiError("No completion found in response".to_string()))
    }
    
    /// Generate a command completion using streaming OpenAI API
    pub async fn stream_complete_command(
        &self,
        context: &str,
        prefix: &str,
    ) -> Result<Pin<Box<dyn futures_util::Stream<Item = Result<String, DaemonError>> + Send>>, DaemonError> {
        // Acquire connection from pool
        let _permit = self.connection_pool.acquire().await
            .map_err(|e| DaemonError::ApiError(format!("Connection pool error: {}", e)))?;
        
        let _start_time = Instant::now();
        let messages = self.build_messages(context, prefix);
        
        let request = CompletionRequest {
            model: self.model.clone(),
            messages,
            max_tokens: self.max_tokens,
            temperature: self.temperature,
            stream: true,
        };
        
        debug!("Sending streaming completion request for prefix: {}", prefix);
        
        let response = self.client
            .post(&format!("{}/chat/completions", self.base_url))
            .header("Authorization", format!("Bearer {}", self.api_key))
            .header("Content-Type", "application/json")
            .json(&request)
            .send()
            .await
            .map_err(|e| DaemonError::ApiError(format!("Request failed: {}", e)))?;
        
        if !response.status().is_success() {
            let status = response.status();
            let error_text = response.text().await.unwrap_or_default();
            return Err(DaemonError::ApiError(format!(
                "API request failed with status {}: {}", 
                status, 
                error_text
            )));
        }
        
        // Create a stream from the response bytes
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
                                        debug!("Failed to parse streaming chunk: {}", e);
                                    }
                                }
                            }
                        }
                        
                        None // No content in this chunk
                    }
                    Err(e) => Some(Err(DaemonError::ApiError(format!("Stream error: {}", e)))),
                }
            });
        
        Ok(Box::pin(stream))
    }
    
    /// Format context information for the API request
    pub fn format_context(
        cwd: &str,
        history: &[String],
        env_vars: &std::collections::HashMap<String, String>,
        git_status: &Option<crate::types::GitStatus>,
    ) -> String {
        let mut context = format!("Current directory: {}\n", cwd);
        
        if !history.is_empty() {
            context.push_str("Recent commands:\n");
            for (i, cmd) in history.iter().enumerate() {
                context.push_str(&format!("  {}: {}\n", i + 1, cmd));
            }
        }
        
        if !env_vars.is_empty() {
            context.push_str("Environment variables:\n");
            for (key, value) in env_vars {
                context.push_str(&format!("  {}={}\n", key, value));
            }
        }
        
        if let Some(git) = git_status {
            context.push_str("Git status:\n");
            if let Some(branch) = &git.branch {
                context.push_str(&format!("  Branch: {}\n", branch));
            }
            context.push_str(&format!("  Has changes: {}\n", git.has_changes));
            context.push_str(&format!("  Has staged: {}\n", git.has_staged));
        }
        
        context
    }
    
    /// Build chat messages for API request
    fn build_messages(&self, context: &str, prefix: &str) -> Vec<ChatMessage> {
        vec![
            ChatMessage {
                role: "system".to_string(),
                content: "You are a helpful assistant that completes shell commands. Given the context and command prefix, suggest the most likely command completion. Return only the completion text without explanation.".to_string(),
            },
            ChatMessage {
                role: "user".to_string(),
                content: format!("Context: {}\nCommand prefix: {}\nComplete this command:", context, prefix),
            },
        ]
    }
    
    /// Record request metrics
    fn record_request_metrics(&self, response_time_ms: u64, success: bool) {
        let mut metrics = self.metrics.write().unwrap();
        
        metrics.total_requests += 1;
        metrics.total_response_time_ms += response_time_ms;
        
        if success {
            metrics.successful_requests += 1;
        } else {
            metrics.failed_requests += 1;
        }
        
        // Update min/max response times
        if metrics.min_response_time_ms == 0 || response_time_ms < metrics.min_response_time_ms {
            metrics.min_response_time_ms = response_time_ms;
        }
        if response_time_ms > metrics.max_response_time_ms {
            metrics.max_response_time_ms = response_time_ms;
        }
    }
    
    /// Check if request should be batched
    fn should_batch_request(&self, prefix: &str) -> bool {
        // Batch similar short prefixes that are likely to be typed quickly
        prefix.len() < 10 && !prefix.contains(' ')
    }
    
    /// Add request to batch queue
    async fn add_to_batch(&self, context: &str, prefix: &str) -> Result<String, DaemonError> {
        let request = QueuedRequest {
            id: format!("{}-{}", SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).unwrap().as_millis(), prefix),
            context: context.to_string(),
            prefix: prefix.to_string(),
            timestamp: Instant::now(),
            priority: self.calculate_request_priority(prefix),
        };
        
        {
            let mut batch_processor = self.batch_processor.write().unwrap();
            batch_processor.pending_requests.push(request);
            
            // Check if we should process the batch
            if batch_processor.pending_requests.len() >= batch_processor.batch_size ||
               batch_processor.last_batch_time.map_or(true, |t| t.elapsed().as_millis() > batch_processor.batch_timeout_ms as u128) {
                
                let requests = std::mem::take(&mut batch_processor.pending_requests);
                batch_processor.last_batch_time = Some(Instant::now());
                drop(batch_processor); // Release lock before async operation
                
                return self.process_batch(requests).await;
            }
        }
        
        // If not processing batch immediately, return a placeholder
        // In a real implementation, you'd use channels or futures to handle this properly
        Err(DaemonError::ApiError("Batch processing not yet implemented".to_string()))
    }
    
    /// Process a batch of requests
    async fn process_batch(&self, requests: Vec<QueuedRequest>) -> Result<String, DaemonError> {
        if requests.is_empty() {
            return Err(DaemonError::ApiError("Empty batch".to_string()));
        }
        
        // For now, just process the highest priority request
        // In a full implementation, you'd combine similar requests
        let highest_priority = requests.iter().max_by_key(|r| r.priority).unwrap();
        
        {
            let mut metrics = self.metrics.write().unwrap();
            metrics.batch_requests += 1;
        }
        
        self.execute_single_request(&highest_priority.context, &highest_priority.prefix).await
    }
    
    /// Calculate request priority based on prefix characteristics
    fn calculate_request_priority(&self, prefix: &str) -> u8 {
        let mut priority: u8 = 5; // Base priority
        
        // Higher priority for common commands
        if prefix.starts_with("git") || prefix.starts_with("npm") || prefix.starts_with("docker") {
            priority += 2;
        }
        
        // Higher priority for longer prefixes (more specific)
        if prefix.len() > 5 {
            priority += 1;
        }
        
        // Lower priority for very short prefixes
        if prefix.len() < 3 {
            priority = priority.saturating_sub(2);
        }
        
        priority.min(10) // Cap at 10
    }
    
    /// Get API performance metrics
    pub fn get_metrics(&self) -> ApiMetrics {
        let metrics = self.metrics.read().unwrap();
        ApiMetrics {
            total_requests: metrics.total_requests,
            successful_requests: metrics.successful_requests,
            failed_requests: metrics.failed_requests,
            total_response_time_ms: metrics.total_response_time_ms,
            min_response_time_ms: metrics.min_response_time_ms,
            max_response_time_ms: metrics.max_response_time_ms,
            tokens_used: metrics.tokens_used,
            cache_hits: metrics.cache_hits,
            batch_requests: metrics.batch_requests,
            connection_pool_waits: metrics.connection_pool_waits,
            network_errors: metrics.network_errors,
            timeout_errors: metrics.timeout_errors,
            auth_errors: metrics.auth_errors,
            rate_limit_errors: metrics.rate_limit_errors,
            consecutive_failures: metrics.consecutive_failures,
            last_failure_time: metrics.last_failure_time,
            recovery_attempts: metrics.recovery_attempts,
            successful_recoveries: metrics.successful_recoveries,
        }
    }
    
    /// Get average response time
    pub fn get_average_response_time(&self) -> f64 {
        let metrics = self.metrics.read().unwrap();
        if metrics.total_requests > 0 {
            metrics.total_response_time_ms as f64 / metrics.total_requests as f64
        } else {
            0.0
        }
    }
    
    /// Get success rate
    pub fn get_success_rate(&self) -> f64 {
        let metrics = self.metrics.read().unwrap();
        if metrics.total_requests > 0 {
            metrics.successful_requests as f64 / metrics.total_requests as f64
        } else {
            0.0
        }
    }
    
    /// Reset metrics
    pub fn reset_metrics(&self) {
        let mut metrics = self.metrics.write().unwrap();
        *metrics = ApiMetrics::default();
    }
    
    /// Check if request should be allowed based on circuit breaker state
    async fn should_allow_request(&self) -> bool {
        let mut breaker = self.circuit_breaker.write().unwrap();
        
        match breaker.state {
            CircuitBreakerState::Closed => true,
            CircuitBreakerState::Open => {
                // Check if recovery timeout has passed
                if let Some(last_failure) = breaker.last_failure_time {
                    if last_failure.elapsed() >= breaker.recovery_timeout {
                        info!("Circuit breaker transitioning to half-open state");
                        breaker.state = CircuitBreakerState::HalfOpen;
                        breaker.half_open_call_count = 0;
                        true
                    } else {
                        false
                    }
                } else {
                    false
                }
            }
            CircuitBreakerState::HalfOpen => {
                // Allow limited requests in half-open state
                if breaker.half_open_call_count < breaker.half_open_max_calls {
                    breaker.half_open_call_count += 1;
                    true
                } else {
                    false
                }
            }
        }
    }
    
    /// Record successful API call for circuit breaker
    async fn record_success(&self) {
        let mut breaker = self.circuit_breaker.write().unwrap();
        let mut metrics = self.metrics.write().unwrap();
        
        match breaker.state {
            CircuitBreakerState::HalfOpen => {
                info!("Circuit breaker transitioning to closed state after successful recovery");
                breaker.state = CircuitBreakerState::Closed;
                breaker.failure_count = 0;
                breaker.half_open_call_count = 0;
                metrics.successful_recoveries += 1;
            }
            CircuitBreakerState::Closed => {
                // Reset failure count on success
                breaker.failure_count = 0;
            }
            _ => {}
        }
    }
    
    /// Record failed API call for circuit breaker
    async fn record_failure(&self, error_type: &ErrorType) {
        let mut breaker = self.circuit_breaker.write().unwrap();
        let mut metrics = self.metrics.write().unwrap();
        
        breaker.failure_count += 1;
        breaker.last_failure_time = Some(Instant::now());
        
        // Update specific error metrics
        match error_type {
            ErrorType::Network => metrics.network_errors += 1,
            ErrorType::Timeout => metrics.timeout_errors += 1,
            ErrorType::Authentication => metrics.auth_errors += 1,
            ErrorType::RateLimit => metrics.rate_limit_errors += 1,
            _ => {}
        }
        
        // Check if we should open the circuit breaker
        if breaker.failure_count >= breaker.failure_threshold {
            match breaker.state {
                CircuitBreakerState::Closed => {
                    warn!("Circuit breaker opening due to {} consecutive failures", breaker.failure_count);
                    breaker.state = CircuitBreakerState::Open;
                    metrics.consecutive_failures = breaker.failure_count as u64;
                }
                CircuitBreakerState::HalfOpen => {
                    warn!("Circuit breaker returning to open state after failed recovery attempt");
                    breaker.state = CircuitBreakerState::Open;
                    breaker.half_open_call_count = 0;
                }
                _ => {}
            }
        }
    }
    
    /// Classify error for appropriate handling
    fn classify_error(&self, error: &DaemonError) -> ErrorType {
        match error {
            DaemonError::ApiError(msg) => {
                if msg.contains("timeout") || msg.contains("timed out") {
                    ErrorType::Timeout
                } else if msg.contains("401") || msg.contains("403") || msg.contains("Unauthorized") {
                    ErrorType::Authentication
                } else if msg.contains("429") || msg.contains("rate limit") {
                    ErrorType::RateLimit
                } else if msg.contains("5") && msg.len() > 10 { // 5xx errors
                    ErrorType::ServerError
                } else if msg.contains("4") && msg.len() > 10 { // 4xx errors
                    ErrorType::ClientError
                } else if msg.contains("network") || msg.contains("connection") {
                    ErrorType::Network
                } else {
                    ErrorType::Unknown
                }
            }
            _ => ErrorType::Unknown,
        }
    }
    
    /// Determine if error should trigger a retry
    fn should_retry(&self, error_type: &ErrorType, attempt: u32) -> bool {
        if attempt >= self.retry_config.max_retries {
            return false;
        }
        
        match error_type {
            ErrorType::Network | ErrorType::Timeout | ErrorType::ServerError => true,
            ErrorType::RateLimit => attempt < 2, // Limited retries for rate limits
            ErrorType::Authentication | ErrorType::ClientError => false, // Don't retry auth/client errors
            ErrorType::Unknown => attempt < 1, // Only one retry for unknown errors
        }
    }
    
    /// Calculate retry delay with exponential backoff and jitter
    fn calculate_retry_delay(&self, attempt: u32) -> Duration {
        let base_delay_ms = self.retry_config.base_delay.as_millis() as f64;
        let delay_ms = base_delay_ms * self.retry_config.backoff_multiplier.powi(attempt as i32);
        
        let delay_ms = delay_ms.min(self.retry_config.max_delay.as_millis() as f64);
        
        let final_delay_ms = if self.retry_config.jitter {
            // Add random jitter (±25%) using system time as seed
            let jitter_range = delay_ms * 0.25;
            let seed = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH)
                .unwrap_or_default().as_nanos() as f64;
            let jitter = ((seed % 1000.0) / 1000.0 - 0.5) * 2.0 * jitter_range;
            (delay_ms + jitter).max(0.0)
        } else {
            delay_ms
        };
        
        Duration::from_millis(final_delay_ms as u64)
    }
    
    /// Get circuit breaker status for diagnostics
    pub fn get_circuit_breaker_status(&self) -> CircuitBreakerStatus {
        let breaker = self.circuit_breaker.read().unwrap();
        CircuitBreakerStatus {
            state: breaker.state.clone(),
            failure_count: breaker.failure_count,
            failure_threshold: breaker.failure_threshold,
            last_failure_time: breaker.last_failure_time,
            half_open_call_count: breaker.half_open_call_count,
            half_open_max_calls: breaker.half_open_max_calls,
        }
    }
    
    /// Manually reset circuit breaker (for administrative recovery)
    pub fn reset_circuit_breaker(&self) {
        let mut breaker = self.circuit_breaker.write().unwrap();
        let mut metrics = self.metrics.write().unwrap();
        
        info!("Manually resetting circuit breaker");
        breaker.state = CircuitBreakerState::Closed;
        breaker.failure_count = 0;
        breaker.last_failure_time = None;
        breaker.half_open_call_count = 0;
        metrics.recovery_attempts += 1;
    }
    
    /// Check API health with lightweight request
    pub async fn health_check(&self) -> Result<bool, DaemonError> {
        let health_request = CompletionRequest {
            model: self.model.clone(),
            messages: vec![ChatMessage {
                role: "user".to_string(),
                content: "test".to_string(),
            }],
            max_tokens: 1,
            temperature: 0.0,
            stream: false,
        };
        
        let response = timeout(
            Duration::from_secs(5),
            self.client
                .post(&format!("{}/chat/completions", self.base_url))
                .header("Authorization", format!("Bearer {}", self.api_key))
                .header("Content-Type", "application/json")
                .json(&health_request)
                .send()
        ).await;
        
        match response {
            Ok(Ok(resp)) => Ok(resp.status().is_success()),
            Ok(Err(_)) => Ok(false),
            Err(_) => Ok(false), // Timeout
        }
    }
    
    /// Monitor and update resource usage
    pub fn update_resource_usage(&self) {
        // Update memory usage (simplified estimation)
        let estimated_memory = self.estimate_memory_usage();
        self.resource_monitor.memory_usage_bytes.store(estimated_memory, Ordering::Relaxed);
        
        // Check if garbage collection is needed
        if estimated_memory > self.resource_monitor.gc_threshold_bytes {
            self.trigger_garbage_collection();
        }
        
        // Update active request count
        let active_requests = self.connection_pool.available_permits();
        let max_requests = self.resource_monitor.max_concurrent_requests;
        let current_active = max_requests - active_requests;
        self.resource_monitor.active_requests.store(current_active, Ordering::Relaxed);
    }
    
    /// Estimate current memory usage
    fn estimate_memory_usage(&self) -> u64 {
        let mut total_memory = 0u64;
        
        // Estimate metrics memory
        if let Ok(metrics) = self.metrics.try_read() {
            total_memory += std::mem::size_of::<ApiMetrics>() as u64;
            total_memory += metrics.total_requests * 100; // Rough estimate per request
        }
        
        // Estimate request queue memory
        if let Ok(queue) = self.request_queue.try_read() {
            total_memory += queue.len() as u64 * std::mem::size_of::<QueuedRequest>() as u64;
        }
        
        // Estimate batch processor memory
        if let Ok(batch) = self.batch_processor.try_read() {
            total_memory += batch.pending_requests.len() as u64 * std::mem::size_of::<QueuedRequest>() as u64;
        }
        
        total_memory
    }
    
    /// Trigger garbage collection and cleanup
    fn trigger_garbage_collection(&self) {
        let mut last_gc = self.resource_monitor.last_gc_time.write().unwrap();
        let now = Instant::now();
        
        // Only run GC if it's been at least 30 seconds since last GC
        if let Some(last_time) = *last_gc {
            if now.duration_since(last_time) < Duration::from_secs(30) {
                return;
            }
        }
        
        info!("Triggering garbage collection due to memory pressure");
        
        // Clear old entries from request queue
        if let Ok(mut queue) = self.request_queue.try_write() {
            let cutoff_time = now - Duration::from_secs(300); // 5 minutes
            queue.retain(|req| req.timestamp.elapsed() < Duration::from_secs(300));
        }
        
        // Clear old batch requests
        if let Ok(mut batch) = self.batch_processor.try_write() {
            let cutoff_time = now - Duration::from_secs(60); // 1 minute
            batch.pending_requests.retain(|req| req.timestamp.elapsed() < Duration::from_secs(60));
        }
        
        *last_gc = Some(now);
        info!("Garbage collection completed");
    }
    
    /// Optimize performance based on current metrics
    pub async fn optimize_performance(&self) {
        let metrics = self.get_performance_metrics();
        
        // Adaptive timeout adjustment
        self.adjust_adaptive_timeout(&metrics).await;
        
        // Connection pool optimization
        self.optimize_connection_pool(&metrics);
        
        // Batch optimization
        self.optimize_batching(&metrics).await;
        
        // Prefetch optimization
        self.optimize_prefetching(&metrics).await;
    }
    
    /// Adjust timeout based on performance metrics
    async fn adjust_adaptive_timeout(&self, metrics: &PerformanceMetrics) {
        let mut adaptive_timeout = self.performance_optimizer.adaptive_timeout.write().unwrap();
        let current_timeout = *adaptive_timeout;
        
        // Increase timeout if response times are high
        if metrics.p95_response_time_ms > current_timeout.as_millis() as u64 * 2 {
            let new_timeout = (current_timeout * 2).min(self.performance_optimizer.max_timeout);
            *adaptive_timeout = new_timeout;
            info!("Increased adaptive timeout to {:?} due to high response times", new_timeout);
        }
        // Decrease timeout if response times are consistently low
        else if metrics.avg_response_time_ms < current_timeout.as_millis() as f64 * 0.3 {
            let new_timeout = (current_timeout / 2).max(self.performance_optimizer.min_timeout);
            *adaptive_timeout = new_timeout;
            info!("Decreased adaptive timeout to {:?} due to low response times", new_timeout);
        }
    }
    
    /// Optimize connection pool settings
    fn optimize_connection_pool(&self, metrics: &PerformanceMetrics) {
        // Log connection pool utilization for monitoring
        if metrics.connection_pool_utilization > 0.9 {
            warn!("High connection pool utilization: {:.2}%", metrics.connection_pool_utilization * 100.0);
        } else if metrics.connection_pool_utilization < 0.1 {
            info!("Low connection pool utilization: {:.2}%", metrics.connection_pool_utilization * 100.0);
        }
    }
    
    /// Optimize batching configuration
    async fn optimize_batching(&self, metrics: &PerformanceMetrics) {
        let mut batch_config = self.performance_optimizer.batch_optimization.write().unwrap();
        
        // Enable batching if throughput is low and response times are acceptable
        if metrics.throughput_requests_per_sec < 5.0 && metrics.avg_response_time_ms < 1000.0 {
            if !batch_config.enabled {
                batch_config.enabled = true;
                info!("Enabled request batching to improve throughput");
            }
        }
        // Disable batching if response times are too high
        else if metrics.avg_response_time_ms > 2000.0 && batch_config.enabled {
            batch_config.enabled = false;
            info!("Disabled request batching due to high response times");
        }
    }
    
    /// Optimize prefetching behavior
    async fn optimize_prefetching(&self, metrics: &PerformanceMetrics) {
        let mut prefetch_enabled = self.performance_optimizer.prefetch_enabled.write().unwrap();
        
        // Enable prefetching if cache hit ratio is low and we have spare capacity
        if metrics.cache_hit_ratio < 0.5 && metrics.connection_pool_utilization < 0.7 {
            if !*prefetch_enabled {
                *prefetch_enabled = true;
                info!("Enabled prefetching to improve cache hit ratio");
            }
        }
        // Disable prefetching if resource usage is high
        else if metrics.connection_pool_utilization > 0.9 && *prefetch_enabled {
            *prefetch_enabled = false;
            info!("Disabled prefetching due to high resource usage");
        }
    }
    
    /// Get comprehensive performance metrics
    pub fn get_performance_metrics(&self) -> PerformanceMetrics {
        let metrics = self.metrics.read().unwrap();
        let active_requests = self.resource_monitor.active_requests.load(Ordering::Relaxed);
        let max_requests = self.resource_monitor.max_concurrent_requests;
        
        // Calculate average response time
        let avg_response_time = if metrics.total_requests > 0 {
            metrics.total_response_time_ms as f64 / metrics.total_requests as f64
        } else {
            0.0
        };
        
        // Calculate throughput (simplified)
        let throughput = if metrics.total_requests > 0 {
            metrics.successful_requests as f64 / 60.0 // Requests per minute, simplified
        } else {
            0.0
        };
        
        // Calculate memory efficiency
        let memory_usage = self.resource_monitor.memory_usage_bytes.load(Ordering::Relaxed);
        let max_memory = self.resource_monitor.max_memory_bytes;
        let memory_efficiency = 1.0 - (memory_usage as f64 / max_memory as f64);
        
        // Calculate cache hit ratio
        let cache_hit_ratio = if metrics.total_requests > 0 {
            metrics.cache_hits as f64 / metrics.total_requests as f64
        } else {
            0.0
        };
        
        // Calculate connection pool utilization
        let connection_pool_utilization = active_requests as f64 / max_requests as f64;
        
        PerformanceMetrics {
            avg_response_time_ms: avg_response_time,
            p95_response_time_ms: metrics.max_response_time_ms, // Simplified
            p99_response_time_ms: metrics.max_response_time_ms, // Simplified
            throughput_requests_per_sec: throughput,
            memory_efficiency_ratio: memory_efficiency,
            cache_hit_ratio,
            connection_pool_utilization,
        }
    }
    
    /// Get resource usage status
    pub fn get_resource_status(&self) -> ResourceStatus {
        let memory_usage = self.resource_monitor.memory_usage_bytes.load(Ordering::Relaxed);
        let max_memory = self.resource_monitor.max_memory_bytes;
        let active_requests = self.resource_monitor.active_requests.load(Ordering::Relaxed);
        let max_requests = self.resource_monitor.max_concurrent_requests;
        let cpu_usage = self.resource_monitor.cpu_usage_percent.load(Ordering::Relaxed) as f64 / 100.0;
        
        ResourceStatus {
            memory_usage_bytes: memory_usage,
            memory_usage_percent: (memory_usage as f64 / max_memory as f64) * 100.0,
            max_memory_bytes: max_memory,
            active_requests,
            max_concurrent_requests: max_requests,
            cpu_usage_percent: cpu_usage,
            gc_recommended: memory_usage > self.resource_monitor.gc_threshold_bytes,
        }
    }
    
    /// Force garbage collection
    pub fn force_garbage_collection(&self) {
        info!("Forcing garbage collection");
        self.trigger_garbage_collection();
    }
    
    /// Get optimization recommendations
    pub fn get_optimization_recommendations(&self) -> Vec<OptimizationRecommendation> {
        let mut recommendations = Vec::new();
        let metrics = self.get_performance_metrics();
        let resource_status = self.get_resource_status();
        
        // Memory recommendations
        if resource_status.memory_usage_percent > 80.0 {
            recommendations.push(OptimizationRecommendation {
                category: "Memory".to_string(),
                priority: "High".to_string(),
                description: "Memory usage is high. Consider increasing memory limits or reducing cache size.".to_string(),
                action: "Increase max_memory_bytes or reduce cache TTL".to_string(),
            });
        }
        
        // Performance recommendations
        if metrics.avg_response_time_ms > 2000.0 {
            recommendations.push(OptimizationRecommendation {
                category: "Performance".to_string(),
                priority: "High".to_string(),
                description: "Average response time is high. Consider optimizing API calls or increasing timeout.".to_string(),
                action: "Review API configuration or increase concurrent request limits".to_string(),
            });
        }
        
        // Cache recommendations
        if metrics.cache_hit_ratio < 0.3 {
            recommendations.push(OptimizationRecommendation {
                category: "Cache".to_string(),
                priority: "Medium".to_string(),
                description: "Cache hit ratio is low. Consider increasing cache size or TTL.".to_string(),
                action: "Increase cache size or adjust cache policies".to_string(),
            });
        }
        
        // Connection pool recommendations
        if metrics.connection_pool_utilization > 0.9 {
            recommendations.push(OptimizationRecommendation {
                category: "Connection Pool".to_string(),
                priority: "Medium".to_string(),
                description: "Connection pool utilization is high. Consider increasing pool size.".to_string(),
                action: "Increase max_concurrent_requests setting".to_string(),
            });
        }
        
        recommendations
    }
    
    /// Prefetch suggestions for common patterns
    pub async fn prefetch_suggestions(&self, patterns: &[String], context: &str) -> Vec<(String, Result<String, DaemonError>)> {
        let mut results = Vec::new();
        
        for pattern in patterns {
            debug!("Prefetching suggestion for pattern: {}", pattern);
            let result = self.complete_command(context, pattern).await;
            results.push((pattern.clone(), result));
        }
        
        results
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;
    use crate::types::GitStatus;

    #[test]
    fn test_openai_client_creation() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        );
        
        assert!(client.is_ok());
        let client = client.unwrap();
        assert_eq!(client.model, "gpt-3.5-turbo");
        assert_eq!(client.max_tokens, 100);
        assert_eq!(client.temperature, 0.7);
    }

    #[test]
    fn test_format_context() {
        let mut env_vars = HashMap::new();
        env_vars.insert("USER".to_string(), "testuser".to_string());
        env_vars.insert("PWD".to_string(), "/home/testuser".to_string());
        
        let history = vec!["ls -la".to_string(), "git status".to_string()];
        
        let git_status = Some(GitStatus {
            branch: Some("main".to_string()),
            has_changes: true,
            has_staged: false,
        });
        
        let context = OpenAIClient::format_context(
            "/home/testuser/project",
            &history,
            &env_vars,
            &git_status,
        );
        
        assert!(context.contains("Current directory: /home/testuser/project"));
        assert!(context.contains("Recent commands:"));
        assert!(context.contains("ls -la"));
        assert!(context.contains("git status"));
        assert!(context.contains("Environment variables:"));
        assert!(context.contains("USER=testuser"));
        assert!(context.contains("Git status:"));
        assert!(context.contains("Branch: main"));
        assert!(context.contains("Has changes: true"));
    }

    #[test]
    fn test_build_messages() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        let context = "Current directory: /home/user";
        let prefix = "git commit";
        
        let messages = client.build_messages(context, prefix);
        
        assert_eq!(messages.len(), 2);
        assert_eq!(messages[0].role, "system");
        assert!(messages[0].content.contains("helpful assistant"));
        assert_eq!(messages[1].role, "user");
        assert!(messages[1].content.contains(context));
        assert!(messages[1].content.contains(prefix));
    }

    #[test]
    fn test_calculate_request_priority() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        // Test git command (should have higher priority)
        let git_priority = client.calculate_request_priority("git commit -m");
        assert!(git_priority > 5);
        
        // Test short prefix (should have lower priority)
        let short_priority = client.calculate_request_priority("ls");
        assert!(short_priority <= 5);
        
        // Test long prefix (should have higher priority)
        let long_priority = client.calculate_request_priority("docker run --name test");
        assert!(long_priority > 5);
        
        // Test npm command
        let npm_priority = client.calculate_request_priority("npm install");
        assert!(npm_priority > 5);
    }

    #[test]
    fn test_should_batch_request() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        // Short prefix without spaces should be batched
        assert!(client.should_batch_request("git"));
        assert!(client.should_batch_request("npm"));
        
        // Long prefix should not be batched
        assert!(!client.should_batch_request("this is a very long prefix"));
        
        // Prefix with spaces should not be batched
        assert!(!client.should_batch_request("git commit"));
    }

    #[test]
    fn test_metrics_initialization() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        let metrics = client.get_metrics();
        assert_eq!(metrics.total_requests, 0);
        assert_eq!(metrics.successful_requests, 0);
        assert_eq!(metrics.failed_requests, 0);
        assert_eq!(metrics.tokens_used, 0);
        assert_eq!(client.get_average_response_time(), 0.0);
        assert_eq!(client.get_success_rate(), 0.0);
    }

    #[test]
    fn test_record_request_metrics() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        // Record successful request
        client.record_request_metrics(100, true);
        
        let metrics = client.get_metrics();
        assert_eq!(metrics.total_requests, 1);
        assert_eq!(metrics.successful_requests, 1);
        assert_eq!(metrics.failed_requests, 0);
        assert_eq!(metrics.total_response_time_ms, 100);
        assert_eq!(metrics.min_response_time_ms, 100);
        assert_eq!(metrics.max_response_time_ms, 100);
        assert_eq!(client.get_average_response_time(), 100.0);
        assert_eq!(client.get_success_rate(), 1.0);
        
        // Record failed request
        client.record_request_metrics(200, false);
        
        let metrics = client.get_metrics();
        assert_eq!(metrics.total_requests, 2);
        assert_eq!(metrics.successful_requests, 1);
        assert_eq!(metrics.failed_requests, 1);
        assert_eq!(metrics.total_response_time_ms, 300);
        assert_eq!(metrics.min_response_time_ms, 100);
        assert_eq!(metrics.max_response_time_ms, 200);
        assert_eq!(client.get_average_response_time(), 150.0);
        assert_eq!(client.get_success_rate(), 0.5);
    }

    #[test]
    fn test_reset_metrics() {
        let client = OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap();
        
        // Record some metrics
        client.record_request_metrics(100, true);
        client.record_request_metrics(200, false);
        
        // Verify metrics are recorded
        let metrics = client.get_metrics();
        assert_eq!(metrics.total_requests, 2);
        
        // Reset metrics
        client.reset_metrics();
        
        // Verify metrics are reset
        let metrics = client.get_metrics();
        assert_eq!(metrics.total_requests, 0);
        assert_eq!(metrics.successful_requests, 0);
        assert_eq!(metrics.failed_requests, 0);
        assert_eq!(metrics.total_response_time_ms, 0);
    }

    #[test]
    fn test_queued_request_creation() {
        let request = QueuedRequest {
            id: "test-123".to_string(),
            context: "test context".to_string(),
            prefix: "git".to_string(),
            timestamp: Instant::now(),
            priority: 7,
        };
        
        assert_eq!(request.id, "test-123");
        assert_eq!(request.context, "test context");
        assert_eq!(request.prefix, "git");
        assert_eq!(request.priority, 7);
    }

    #[test]
    fn test_batch_processor_initialization() {
        let processor = BatchProcessor {
            batch_size: 5,
            batch_timeout_ms: 200,
            last_batch_time: None,
            pending_requests: Vec::new(),
        };
        
        assert_eq!(processor.batch_size, 5);
        assert_eq!(processor.batch_timeout_ms, 200);
        assert!(processor.last_batch_time.is_none());
        assert!(processor.pending_requests.is_empty());
    }

    #[test]
    fn test_api_metrics_default() {
        let metrics = ApiMetrics::default();
        
        assert_eq!(metrics.total_requests, 0);
        assert_eq!(metrics.successful_requests, 0);
        assert_eq!(metrics.failed_requests, 0);
        assert_eq!(metrics.total_response_time_ms, 0);
        assert_eq!(metrics.min_response_time_ms, 0);
        assert_eq!(metrics.max_response_time_ms, 0);
        assert_eq!(metrics.tokens_used, 0);
        assert_eq!(metrics.cache_hits, 0);
        assert_eq!(metrics.batch_requests, 0);
        assert_eq!(metrics.connection_pool_waits, 0);
    }
}
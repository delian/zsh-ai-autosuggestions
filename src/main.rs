use clap::Parser;
use std::path::PathBuf;
use std::sync::{Arc, RwLock, atomic::{AtomicU64, AtomicUsize, Ordering}};
use std::time::{Duration, Instant, SystemTime};
use tokio::signal;
use tracing::{info, error, warn, debug};
use zsh_ai_daemon::config::Config;
use zsh_ai_daemon::instance_manager::InstanceManager;
use zsh_ai_daemon::ipc::IpcServer;
use zsh_ai_daemon::logging::DaemonLogger;
use zsh_ai_daemon::types::{DaemonRequest, DaemonResponse, DaemonError};
use zsh_ai_daemon::api::OpenAIClient;
use zsh_ai_daemon::cache::CacheManager;
use zsh_ai_daemon::privacy::{PrivacyFilter, SecureKeyManager};

#[derive(Parser)]
#[command(name = "zsh-ai-daemon")]
#[command(about = "AI-powered zsh autosuggestions daemon")]
struct Cli {
    /// Configuration file path (TOML format)
    #[arg(short, long)]
    config: Option<PathBuf>,
    
    /// Socket path for IPC communication
    #[arg(short, long)]
    socket: Option<PathBuf>,
    
    /// Enable debug logging
    #[arg(short, long)]
    debug: bool,
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    
    // Initialize logging
    let subscriber = tracing_subscriber::fmt()
        .with_max_level(if cli.debug { 
            tracing::Level::DEBUG 
        } else { 
            tracing::Level::INFO 
        })
        .finish();
    tracing::subscriber::set_global_default(subscriber)?;
    
    info!("Starting zsh-ai-daemon");
    
    // Load configuration
    let default_config_path = std::env::var("HOME")
        .map(|home| std::path::PathBuf::from(home).join(".config/zsh-ai-daemon.toml"))
        .ok();
    
    let config_path = cli.config.as_deref()
        .or_else(|| default_config_path.as_deref());
    
    let config = Config::load(config_path)?;
    info!("Configuration loaded successfully");
    
    // Override socket path from CLI if provided
    let socket_path = cli.socket.unwrap_or(config.ipc.socket_path.clone());
    
    // Initialize logging system
    let log_path = socket_path.with_extension("log");
    let daemon_logger = DaemonLogger::new(&log_path, 50, 5) // 50MB max, 5 files
        .map_err(|e| Box::new(e) as Box<dyn std::error::Error>)?;
    
    // Initialize instance manager with logging and acquire lock
    let mut instance_manager = InstanceManager::new_with_logger(&socket_path, daemon_logger.clone());
    match instance_manager.acquire_lock() {
        Ok(_) => {
            info!("Successfully acquired daemon instance lock");
        }
        Err(e) => {
            error!("Failed to acquire daemon instance lock: {}", e);
            return Err(e.into());
        }
    }
    
    // Initialize daemon server
    // Clone config for IPC server configuration
    let ipc_config = config.clone();
    
    let daemon = DaemonServer::new(config).await?;
    let daemon = Arc::new(daemon);
    
    // Start IPC server with enhanced configuration
    let ipc_server = IpcServer::new_with_config(
        &socket_path,
        ipc_config.ipc.max_connections,
        ipc_config.ipc_timeout(),
    ).await?;
    info!("Daemon server started on socket: {}", socket_path.display());
    
    // Handle shutdown signal
    let shutdown_signal = async {
        signal::ctrl_c().await.expect("Failed to listen for ctrl+c");
        info!("Received shutdown signal");
    };
    
    // Start periodic cache cleanup and optimization with heartbeat updates
    let daemon_cleanup = Arc::clone(&daemon);
    let instance_manager_heartbeat = std::sync::Arc::new(std::sync::Mutex::new(instance_manager));
    let instance_manager_clone = Arc::clone(&instance_manager_heartbeat);
    
    let cleanup_task = tokio::spawn(async move {
        let mut cleanup_interval = tokio::time::interval(std::time::Duration::from_secs(300)); // 5 minutes
        let mut optimization_interval = tokio::time::interval(std::time::Duration::from_secs(900)); // 15 minutes
        let mut heartbeat_interval = tokio::time::interval(std::time::Duration::from_secs(60)); // 1 minute
        
        loop {
            tokio::select! {
                _ = cleanup_interval.tick() => {
                    let cleaned = daemon_cleanup.cache_manager.cleanup_expired();
                    if cleaned > 0 {
                        info!("Cleaned up {} expired cache entries", cleaned);
                    }
                }
                _ = optimization_interval.tick() => {
                    // Perform cache optimization
                    let optimization_result = daemon_cleanup.cache_manager.optimize_cache();
                    if optimization_result.entries_removed > 0 {
                        info!("Cache optimization removed {} entries, freed {} bytes", 
                               optimization_result.entries_removed, 
                               optimization_result.memory_freed_bytes);
                    }
                    
                    // Log recommendations
                    for recommendation in &optimization_result.recommendations {
                        match recommendation.priority.as_str() {
                            "High" => warn!("Cache optimization: {} - {}", recommendation.description, recommendation.action),
                            "Medium" => info!("Cache optimization: {} - {}", recommendation.description, recommendation.action),
                            _ => debug!("Cache optimization: {} - {}", recommendation.description, recommendation.action),
                        }
                    }
                }
                _ = heartbeat_interval.tick() => {
                    // Update instance lock heartbeat
                    if let Ok(instance_manager) = instance_manager_clone.lock() {
                        if let Err(e) = instance_manager.update_heartbeat() {
                            warn!("Failed to update instance lock heartbeat: {}", e);
                        }
                    }
                }
            }
        }
    });
    
    // Main server loop
    tokio::select! {
        result = run_server(ipc_server, daemon, Some(daemon_logger.clone())) => {
            match result {
                Ok(_) => info!("Server stopped normally"),
                Err(e) => error!("Server stopped with error: {}", e),
            }
        }
        _ = shutdown_signal => {
            info!("Shutting down gracefully");
        }
    }
    
    // Cancel cleanup task
    cleanup_task.abort();
    
    // Release instance lock
    if let Ok(mut instance_manager) = instance_manager_heartbeat.lock() {
        if let Err(e) = instance_manager.release_lock() {
            error!("Failed to release instance lock during shutdown: {}", e);
        }
    }
    
    Ok(())
}

/// Main daemon server that handles requests
pub struct DaemonServer {
    config: Config,
    api_client: OpenAIClient,
    cache_manager: CacheManager,
    privacy_filter: PrivacyFilter,
    key_manager: SecureKeyManager,
    performance_monitor: Arc<PerformanceMonitor>,
    start_time: SystemTime,
}

impl DaemonServer {
    /// Create a new daemon server
    pub async fn new(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        // Initialize OpenAI API client (legacy support)
        let api_client = if let Some(ref openai_config) = config.openai {
            OpenAIClient::new(
                openai_config.api_key.clone(),
                openai_config.base_url.clone(),
                openai_config.model.clone(),
                openai_config.max_tokens,
                openai_config.temperature,
                config.api_timeout(),
                openai_config.max_concurrent_requests,
            )?
        } else if let Some(ref openai_provider) = config.providers.openai {
            // Use new provider configuration
            OpenAIClient::new(
                openai_provider.api_key.clone(),
                openai_provider.base_url.clone(),
                openai_provider.model.clone(),
                openai_provider.max_tokens,
                openai_provider.temperature,
                config.api_timeout(),
                openai_provider.max_concurrent_requests,
            )?
        } else {
            return Err("No OpenAI configuration found".into());
        };
        
        // Initialize cache manager
        let cache_size = config.cache.max_size_mb * 1024 * 1024 / std::mem::size_of::<String>(); // Rough estimate
        let cache_manager = CacheManager::new(cache_size, config.cache_ttl());
        
        // Initialize privacy filter
        let privacy_filter = PrivacyFilter::new(config.privacy.clone())?;
        
        // Initialize secure key manager
        let mut key_manager = SecureKeyManager::new();
        
        // Store API keys for configured providers
        if let Some(ref openai_config) = config.openai {
            key_manager.store_key("openai", &openai_config.api_key)?;
        } else if let Some(ref openai_provider) = config.providers.openai {
            key_manager.store_key("openai", &openai_provider.api_key)?;
        }
        
        if let Some(ref anthropic_provider) = config.providers.anthropic {
            key_manager.store_key("anthropic", &anthropic_provider.api_key)?;
        }
        
        if let Some(ref gemini_provider) = config.providers.gemini {
            key_manager.store_key("gemini", &gemini_provider.api_key)?;
        }
        
        // Initialize performance monitor
        let performance_monitor = Arc::new(PerformanceMonitor::new());
        
        info!("Daemon server initialized with cache size: {} entries", cache_size);
        
        Ok(Self { 
            config,
            api_client,
            cache_manager,
            privacy_filter,
            key_manager,
            performance_monitor,
            start_time: SystemTime::now(),
        })
    }
    
    /// Handle a daemon request with comprehensive error handling
    pub async fn handle_request(&self, request: DaemonRequest) -> Result<DaemonResponse, DaemonError> {
        let start_time = Instant::now();
        let result = self.handle_request_internal(request).await;
        let response_time = start_time.elapsed().as_millis() as u64;
        
        // Record performance metrics
        self.performance_monitor.record_request(response_time, result.is_err());
        
        result
    }
    
    /// Internal request handling
    async fn handle_request_internal(&self, request: DaemonRequest) -> Result<DaemonResponse, DaemonError> {
        match request {
            DaemonRequest::Ping { id } => {
                Ok(DaemonResponse::Pong { id })
            }
            DaemonRequest::HealthCheck { id } => {
                // Perform comprehensive health check
                let api_healthy = self.api_client.health_check().await.unwrap_or(false);
                let cache_healthy = self.cache_manager.get_stats().size < 1000000; // Basic check
                let overall_healthy = api_healthy && cache_healthy;
                
                Ok(DaemonResponse::HealthStatus {
                    id,
                    healthy: overall_healthy,
                    api_healthy,
                    cache_healthy,
                    uptime_secs: 0, // TODO: Track actual uptime
                })
            }
            DaemonRequest::GetSuggestion { id, context } => {
                info!("Processing suggestion request for prefix: {}", context.prefix);
                
                // Apply privacy filtering to context
                let filtered_context = self.privacy_filter.filter_context(&context);
                
                // Validate that the filtered context is safe
                self.privacy_filter.validate_context(&filtered_context)?;
                
                // Generate cache key using filtered context
                let cache_key = CacheManager::generate_context_key(
                    &filtered_context.prefix,
                    &filtered_context.cwd.to_string_lossy(),
                    &filtered_context.history,
                    &filtered_context.env_vars,
                    filtered_context.git_status.as_ref(),
                );
                
                // Check cache first
                if let Some(cached_suggestion) = self.cache_manager.get(cache_key) {
                    info!("Returning cached suggestion for prefix: {}", filtered_context.prefix);
                    return Ok(DaemonResponse::Suggestion {
                        id,
                        suggestion: cached_suggestion,
                        confidence: 0.8, // Higher confidence for cached results
                        cached: true,
                        streaming: false,
                    });
                }
                
                // Generate context for API request using filtered data
                let api_context = OpenAIClient::format_context(
                    &filtered_context.cwd.to_string_lossy(),
                    &filtered_context.history,
                    &filtered_context.env_vars,
                    &filtered_context.git_status,
                );
                
                // Make API request with filtered context
                match self.api_client.complete_command(&api_context, &filtered_context.prefix).await {
                    Ok(suggestion) => {
                        // Cache the result
                        self.cache_manager.put(cache_key, suggestion.clone(), 0.7);
                        
                        Ok(DaemonResponse::Suggestion {
                            id,
                            suggestion,
                            confidence: 0.7,
                            cached: false,
                            streaming: false,
                        })
                    }
                    Err(e) => {
                        error!("API request failed: {}", e);
                        Err(e)
                    }
                }
            }
            DaemonRequest::InvalidateCache { id, pattern } => {
                info!("Cache invalidation requested for pattern: {}", pattern);
                let count = self.cache_manager.invalidate_pattern(&pattern);
                Ok(DaemonResponse::CacheInvalidated { id, count: count as u32 })
            }
            DaemonRequest::GetStats { id } => {
                info!("Stats requested");
                let cache_stats = self.cache_manager.get_stats();
                let performance_stats = self.performance_monitor.get_current_stats();
                let uptime = self.start_time.elapsed().unwrap_or(Duration::from_secs(0)).as_secs();
                
                Ok(DaemonResponse::Stats {
                    id,
                    cache_size: cache_stats.size,
                    cache_hits: cache_stats.hits,
                    cache_misses: cache_stats.misses,
                    api_requests: performance_stats.total_requests,
                    uptime_secs: uptime,
                    memory_usage_mb: performance_stats.memory_usage_bytes as f64 / (1024.0 * 1024.0),
                })
            }
            DaemonRequest::GetConfig { id } => {
                info!("Configuration requested");
                let config_summary = self.config.get_summary();
                Ok(DaemonResponse::Config {
                    id,
                    config: config_summary,
                })
            }
            DaemonRequest::UpdateConfig { id, updates } => {
                info!("Configuration update requested");
                // Note: This would require making config mutable, which is complex
                // For now, return a placeholder response
                Ok(DaemonResponse::ConfigUpdated {
                    id,
                    message: "Configuration updates not yet implemented".to_string(),
                })
            }
            DaemonRequest::ReloadConfig { id } => {
                info!("Configuration reload requested");
                // Note: This would require reloading from file, which is complex
                // For now, return a placeholder response
                Ok(DaemonResponse::ConfigReloaded {
                    id,
                    message: "Configuration reload not yet implemented".to_string(),
                })
            }
            DaemonRequest::ListProviders { id } => {
                info!("Provider list requested");
                // TODO: Implement with provider manager
                Ok(DaemonResponse::ProviderList {
                    id,
                    providers: vec!["openai".to_string()], // Placeholder
                })
            }
            DaemonRequest::CheckProviderHealth { id, provider } => {
                info!("Provider health check requested for: {}", provider);
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Provider health check not yet implemented".to_string(),
                })
            }
            DaemonRequest::SwitchProvider { id, provider } => {
                info!("Provider switch requested to: {}", provider);
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Provider switching not yet implemented".to_string(),
                })
            }
            DaemonRequest::GetProviderMetrics { id } => {
                info!("Provider metrics requested");
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Provider metrics not yet implemented".to_string(),
                })
            }
            DaemonRequest::AttemptProviderRecovery { id } => {
                info!("Provider recovery requested");
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Provider recovery not yet implemented".to_string(),
                })
            }
            DaemonRequest::GetLoadBalancingRecommendations { id } => {
                info!("Load balancing recommendations requested");
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Load balancing recommendations not yet implemented".to_string(),
                })
            }
            DaemonRequest::ResetProvider { id, provider } => {
                info!("Provider reset requested for: {}", provider);
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "Provider reset not yet implemented".to_string(),
                })
            }
            DaemonRequest::ResetAllProviders { id } => {
                info!("All providers reset requested");
                // TODO: Implement with provider manager
                Ok(DaemonResponse::Error {
                    id,
                    message: "All providers reset not yet implemented".to_string(),
                })
            }
            DaemonRequest::Shutdown { id } => {
                info!("Shutdown requested");
                Ok(DaemonResponse::Ack { id })
            }
        }
    }
}

/// Run the main server loop with enhanced error handling and connection queuing
async fn run_server(
    ipc_server: IpcServer,
    daemon: Arc<DaemonServer>,
    logger: Option<DaemonLogger>,
) -> Result<(), Box<dyn std::error::Error>> {
    let connection_count = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
    let mut consecutive_errors = 0u32;
    let max_consecutive_errors = 10;
    
    // Get connection health for monitoring
    let health_check_interval = tokio::time::interval(std::time::Duration::from_secs(30));
    tokio::pin!(health_check_interval);
    
    loop {
        tokio::select! {
            // Handle new connections
            accept_result = ipc_server.accept() => {
                match accept_result {
                    Ok(stream) => {
                        consecutive_errors = 0; // Reset error count on successful accept
                        let daemon_clone = Arc::clone(&daemon);
                        let connection_count_clone = Arc::clone(&connection_count);
                        let logger_clone = logger.clone();
                        
                        // Spawn a task to handle this connection
                        tokio::spawn(async move {
                            if let Err(e) = zsh_ai_daemon::ipc::handle_connection_with_logger(
                                stream,
                                |request| {
                                    // Convert async handler to sync for compatibility
                                    tokio::task::block_in_place(|| {
                                        tokio::runtime::Handle::current().block_on(
                                            daemon_clone.handle_request(request)
                                        )
                                    })
                                },
                                connection_count_clone,
                                std::time::Duration::from_secs(30),
                                logger_clone,
                            ).await {
                                error!("Connection handling error: {}", e);
                            }
                        });
                    }
                    Err(e) => {
                        consecutive_errors += 1;
                        
                        // Don't treat connection limit errors as fatal
                        if e.to_string().contains("Connection limit reached") {
                            debug!("Connection queued due to capacity limit");
                            consecutive_errors = 0; // Reset since this is expected behavior
                        } else {
                            error!("Failed to accept connection (error #{}/{}): {}", 
                                   consecutive_errors, max_consecutive_errors, e);
                            
                            if consecutive_errors >= max_consecutive_errors {
                                error!("Too many consecutive connection errors, shutting down server");
                                break;
                            }
                            
                            // Brief delay before retrying to avoid tight error loop
                            tokio::time::sleep(std::time::Duration::from_millis(100)).await;
                        }
                    }
                }
            }
            
            // Periodic health monitoring and metrics logging
            _ = health_check_interval.tick() => {
                let health = ipc_server.get_connection_health();
                if health.queued_connections > 0 {
                    info!("Connection status: {} active, {} queued", 
                          health.active_connections, health.queued_connections);
                }
                
                // Log warning if queue is getting large
                if health.current_queue_depth > 10 {
                    warn!("Large connection queue detected: {} connections waiting", 
                          health.current_queue_depth);
                }
                
                // Log detailed metrics if logger is available
                if let Some(ref logger) = logger {
                    if let Ok(connection_metrics) = logger.get_connection_metrics() {
                        debug!("Connection metrics: total={}, active={}, failed={}, avg_duration={:?}",
                               connection_metrics.total_connections,
                               connection_metrics.active_connections,
                               connection_metrics.failed_connections,
                               connection_metrics.average_connection_duration);
                    }
                    
                    if let Ok(instance_metrics) = logger.get_instance_metrics() {
                        debug!("Instance metrics: uptime={:?}, heartbeats={}, failures={}",
                               instance_metrics.current_uptime,
                               instance_metrics.heartbeat_updates,
                               instance_metrics.heartbeat_failures);
                    }
                }
            }
        }
    }
    
    // Attempt graceful shutdown
    if let Err(e) = ipc_server.shutdown().await {
        error!("Error during server shutdown: {}", e);
    }
    
    Ok(())
}

/// Handle a single IPC connection with async request processing
async fn handle_connection_async(
    mut stream: tokio::net::UnixStream,
    daemon: Arc<DaemonServer>,
) -> Result<(), DaemonError> {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    
    let (reader, mut writer) = stream.split();
    let mut buf_reader = BufReader::new(reader);
    let mut line = String::new();
    
    loop {
        line.clear();
        
        // Read request line
        match buf_reader.read_line(&mut line).await {
            Ok(0) => {
                info!("Client disconnected");
                break;
            }
            Ok(_) => {
                let line = line.trim();
                if line.is_empty() {
                    continue;
                }
                
                info!("Received request: {}", line);
                
                // Parse request
                match serde_json::from_str::<DaemonRequest>(line) {
                    Ok(request) => {
                        // Handle request asynchronously
                        let response = daemon.handle_request(request).await;
                        
                        // Send response
                        match response {
                            Ok(resp) => {
                                match serde_json::to_string(&resp) {
                                    Ok(resp_json) => {
                                        let resp_line = format!("{}\n", resp_json);
                                        if let Err(e) = writer.write_all(resp_line.as_bytes()).await {
                                            error!("Failed to write response: {}", e);
                                            break;
                                        }
                                    }
                                    Err(e) => {
                                        error!("Failed to serialize response: {}", e);
                                        break;
                                    }
                                }
                            }
                            Err(e) => {
                                let error_resp = DaemonResponse::Error {
                                    id: "unknown".to_string(),
                                    message: e.to_string(),
                                };
                                
                                if let Ok(resp_json) = serde_json::to_string(&error_resp) {
                                    let resp_line = format!("{}\n", resp_json);
                                    if let Err(e) = writer.write_all(resp_line.as_bytes()).await {
                                        error!("Failed to write error response: {}", e);
                                    }
                                }
                                break;
                            }
                        }
                    }
                    Err(e) => {
                        error!("Failed to parse request: {}", e);
                        
                        let error_resp = DaemonResponse::Error {
                            id: "unknown".to_string(),
                            message: format!("Invalid request format: {}", e),
                        };
                        
                        if let Ok(resp_json) = serde_json::to_string(&error_resp) {
                            let resp_line = format!("{}\n", resp_json);
                            if let Err(e) = writer.write_all(resp_line.as_bytes()).await {
                                error!("Failed to write parse error response: {}", e);
                            }
                        }
                        break;
                    }
                }
            }
            Err(e) => {
                error!("Failed to read from connection: {}", e);
                break;
            }
        }
    }
    
    Ok(())
}

/// Performance monitoring for the daemon
#[derive(Debug)]
pub struct PerformanceMonitor {
    pub request_count: AtomicU64,
    pub total_response_time_ms: AtomicU64,
    pub error_count: AtomicU64,
    pub memory_usage_bytes: AtomicU64,
    pub active_connections: AtomicUsize,
    pub last_performance_check: Arc<RwLock<Option<Instant>>>,
    pub performance_history: Arc<RwLock<Vec<PerformanceSnapshot>>>,
}

/// Performance snapshot for historical tracking
#[derive(Debug, Clone)]
pub struct PerformanceSnapshot {
    pub timestamp: Instant,
    pub requests_per_second: f64,
    pub avg_response_time_ms: f64,
    pub error_rate: f64,
    pub memory_usage_mb: f64,
    pub cache_hit_ratio: f64,
}

impl PerformanceMonitor {
    pub fn new() -> Self {
        Self {
            request_count: AtomicU64::new(0),
            total_response_time_ms: AtomicU64::new(0),
            error_count: AtomicU64::new(0),
            memory_usage_bytes: AtomicU64::new(0),
            active_connections: AtomicUsize::new(0),
            last_performance_check: Arc::new(RwLock::new(None)),
            performance_history: Arc::new(RwLock::new(Vec::new())),
        }
    }
    
    pub fn record_request(&self, response_time_ms: u64, is_error: bool) {
        self.request_count.fetch_add(1, Ordering::Relaxed);
        self.total_response_time_ms.fetch_add(response_time_ms, Ordering::Relaxed);
        
        if is_error {
            self.error_count.fetch_add(1, Ordering::Relaxed);
        }
    }
    
    pub fn update_memory_usage(&self, bytes: u64) {
        self.memory_usage_bytes.store(bytes, Ordering::Relaxed);
    }
    
    pub fn increment_connections(&self) {
        self.active_connections.fetch_add(1, Ordering::Relaxed);
    }
    
    pub fn decrement_connections(&self) {
        self.active_connections.fetch_sub(1, Ordering::Relaxed);
    }
    
    pub fn get_current_stats(&self) -> PerformanceStats {
        let request_count = self.request_count.load(Ordering::Relaxed);
        let total_response_time = self.total_response_time_ms.load(Ordering::Relaxed);
        let error_count = self.error_count.load(Ordering::Relaxed);
        let memory_usage = self.memory_usage_bytes.load(Ordering::Relaxed);
        let active_connections = self.active_connections.load(Ordering::Relaxed);
        
        let avg_response_time = if request_count > 0 {
            total_response_time as f64 / request_count as f64
        } else {
            0.0
        };
        
        let error_rate = if request_count > 0 {
            error_count as f64 / request_count as f64
        } else {
            0.0
        };
        
        PerformanceStats {
            total_requests: request_count,
            avg_response_time_ms: avg_response_time,
            error_rate,
            memory_usage_bytes: memory_usage,
            active_connections,
        }
    }
    
    pub fn take_snapshot(&self, cache_hit_ratio: f64) {
        let stats = self.get_current_stats();
        let now = Instant::now();
        
        // Calculate requests per second (simplified)
        let requests_per_second = if let Ok(last_check) = self.last_performance_check.try_read() {
            if let Some(last_time) = *last_check {
                let duration = now.duration_since(last_time).as_secs_f64();
                if duration > 0.0 {
                    stats.total_requests as f64 / duration
                } else {
                    0.0
                }
            } else {
                0.0
            }
        } else {
            0.0
        };
        
        let snapshot = PerformanceSnapshot {
            timestamp: now,
            requests_per_second,
            avg_response_time_ms: stats.avg_response_time_ms,
            error_rate: stats.error_rate,
            memory_usage_mb: stats.memory_usage_bytes as f64 / (1024.0 * 1024.0),
            cache_hit_ratio,
        };
        
        // Store snapshot
        if let Ok(mut history) = self.performance_history.try_write() {
            history.push(snapshot);
            
            // Keep only last 100 snapshots
            if history.len() > 100 {
                history.remove(0);
            }
        }
        
        // Update last check time
        if let Ok(mut last_check) = self.last_performance_check.try_write() {
            *last_check = Some(now);
        }
    }
}

/// Current performance statistics
#[derive(Debug, Clone)]
pub struct PerformanceStats {
    pub total_requests: u64,
    pub avg_response_time_ms: f64,
    pub error_rate: f64,
    pub memory_usage_bytes: u64,
    pub active_connections: usize,
}
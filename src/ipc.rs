use crate::types::{DaemonRequest, DaemonResponse, DaemonError};
use serde_json;
use std::path::Path;
use std::time::{Duration, Instant};
use tokio::net::{UnixListener, UnixStream};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::time::{sleep, timeout};
use tracing::{debug, error, info, warn};

/// IPC server for handling Unix socket communication
pub struct IpcServer {
    listener: UnixListener,
    socket_path: std::path::PathBuf,
    connection_count: std::sync::Arc<std::sync::atomic::AtomicUsize>,
    max_connections: usize,
    connection_timeout: Duration,
}

/// Connection health monitoring
#[derive(Debug, Clone)]
pub struct ConnectionHealth {
    pub active_connections: usize,
    pub total_connections: u64,
    pub failed_connections: u64,
    pub last_connection_time: Option<Instant>,
    pub average_connection_duration: Duration,
}

impl IpcServer {
    /// Create a new IPC server with enhanced error handling
    pub async fn new<P: AsRef<Path>>(socket_path: P) -> Result<Self, DaemonError> {
        Self::new_with_config(socket_path, 10, Duration::from_secs(30)).await
    }
    
    /// Create a new IPC server with configuration
    pub async fn new_with_config<P: AsRef<Path>>(
        socket_path: P, 
        max_connections: usize,
        connection_timeout: Duration
    ) -> Result<Self, DaemonError> {
        let socket_path = socket_path.as_ref().to_path_buf();
        
        // Validate socket path
        if let Some(parent) = socket_path.parent() {
            if !parent.exists() {
                std::fs::create_dir_all(parent)
                    .map_err(|e| DaemonError::IpcError(format!("Failed to create socket directory: {}", e)))?;
            }
        }
        
        // Remove existing socket file if it exists with retry logic
        if socket_path.exists() {
            for attempt in 0..3 {
                match std::fs::remove_file(&socket_path) {
                    Ok(_) => break,
                    Err(e) if attempt == 2 => {
                        return Err(DaemonError::IpcError(format!("Failed to remove existing socket after 3 attempts: {}", e)));
                    }
                    Err(e) => {
                        warn!("Failed to remove socket (attempt {}): {}", attempt + 1, e);
                        std::thread::sleep(std::time::Duration::from_millis(100));
                    }
                }
            }
        }
        
        // Create Unix domain socket listener with retry logic
        let listener = Self::create_listener_with_retry(&socket_path, 3).await?;
        
        info!("IPC server listening on: {} (max_connections: {}, timeout: {:?})", 
              socket_path.display(), max_connections, connection_timeout);
        
        Ok(Self {
            listener,
            socket_path,
            connection_count: std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0)),
            max_connections,
            connection_timeout,
        })
    }
    
    /// Create listener with retry logic
    async fn create_listener_with_retry(socket_path: &std::path::Path, max_retries: u32) -> Result<UnixListener, DaemonError> {
        let mut last_error = None;
        
        for attempt in 0..=max_retries {
            match UnixListener::bind(socket_path) {
                Ok(listener) => return Ok(listener),
                Err(e) => {
                    last_error = Some(e);
                    if attempt < max_retries {
                        warn!("Failed to bind socket (attempt {}): {}", attempt + 1, last_error.as_ref().unwrap());
                        sleep(Duration::from_millis(100 * (attempt + 1) as u64)).await;
                    }
                }
            }
        }
        
        Err(DaemonError::IpcError(format!(
            "Failed to bind socket after {} attempts: {}", 
            max_retries + 1, 
            last_error.unwrap()
        )))
    }
    
    /// Accept incoming connections with enhanced error handling
    pub async fn accept(&self) -> Result<UnixStream, DaemonError> {
        // Check connection limit
        let current_connections = self.connection_count.load(std::sync::atomic::Ordering::Relaxed);
        if current_connections >= self.max_connections {
            return Err(DaemonError::IpcError(format!(
                "Connection limit reached: {}/{}", 
                current_connections, 
                self.max_connections
            )));
        }
        
        // Accept connection with timeout
        let accept_result = timeout(
            self.connection_timeout,
            self.listener.accept()
        ).await;
        
        match accept_result {
            Ok(Ok((stream, _))) => {
                self.connection_count.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                debug!("New IPC connection accepted ({}/{})", 
                       current_connections + 1, 
                       self.max_connections);
                Ok(stream)
            }
            Ok(Err(e)) => {
                error!("Failed to accept connection: {}", e);
                Err(DaemonError::IpcError(format!("Failed to accept connection: {}", e)))
            }
            Err(_) => {
                error!("Connection accept timeout after {:?}", self.connection_timeout);
                Err(DaemonError::IpcError("Connection accept timeout".to_string()))
            }
        }
    }
    
    /// Get connection health status
    pub fn get_connection_health(&self) -> ConnectionHealth {
        let active_connections = self.connection_count.load(std::sync::atomic::Ordering::Relaxed);
        
        ConnectionHealth {
            active_connections,
            total_connections: 0, // Would need additional tracking
            failed_connections: 0, // Would need additional tracking
            last_connection_time: None, // Would need additional tracking
            average_connection_duration: Duration::from_secs(0), // Would need additional tracking
        }
    }
    
    /// Graceful shutdown with connection cleanup
    pub async fn shutdown(&self) -> Result<(), DaemonError> {
        info!("Shutting down IPC server gracefully");
        
        // Wait for existing connections to finish (with timeout)
        let shutdown_timeout = Duration::from_secs(10);
        let start_time = Instant::now();
        
        while self.connection_count.load(std::sync::atomic::Ordering::Relaxed) > 0 {
            if start_time.elapsed() > shutdown_timeout {
                warn!("Shutdown timeout reached, forcing close");
                break;
            }
            sleep(Duration::from_millis(100)).await;
        }
        
        // Clean up socket file
        if self.socket_path.exists() {
            if let Err(e) = std::fs::remove_file(&self.socket_path) {
                warn!("Failed to remove socket file during shutdown: {}", e);
            }
        }
        
        info!("IPC server shutdown complete");
        Ok(())
    }
    
    /// Get the socket path
    pub fn socket_path(&self) -> &Path {
        &self.socket_path
    }
}

impl Drop for IpcServer {
    fn drop(&mut self) {
        // Clean up socket file
        if self.socket_path.exists() {
            if let Err(e) = std::fs::remove_file(&self.socket_path) {
                warn!("Failed to remove socket file: {}", e);
            }
        }
    }
}

/// Handle a single IPC connection with comprehensive error recovery
pub async fn handle_connection(
    mut stream: UnixStream,
    request_handler: impl Fn(DaemonRequest) -> Result<DaemonResponse, DaemonError>,
    connection_count: std::sync::Arc<std::sync::atomic::AtomicUsize>,
    connection_timeout: Duration,
) -> Result<(), DaemonError> {
    let connection_start = Instant::now();
    let _connection_guard = ConnectionGuard::new(connection_count.clone());
    
    debug!("Handling new IPC connection");
    
    let (reader, mut writer) = stream.split();
    let mut buf_reader = BufReader::new(reader);
    let mut line = String::new();
    let mut request_count = 0u32;
    let max_requests_per_connection = 1000; // Prevent resource exhaustion
    
    loop {
        line.clear();
        
        // Check connection limits
        if request_count >= max_requests_per_connection {
            warn!("Connection exceeded maximum requests limit ({}), closing", max_requests_per_connection);
            break;
        }
        
        if connection_start.elapsed() > Duration::from_secs(300) { // 5 minute max connection time
            warn!("Connection exceeded maximum duration, closing");
            break;
        }
        
        // Read request line with timeout
        let read_result = timeout(
            connection_timeout,
            buf_reader.read_line(&mut line)
        ).await;
        
        match read_result {
            Ok(Ok(0)) => {
                debug!("Client disconnected gracefully");
                break;
            }
            Ok(Ok(_)) => {
                let line = line.trim();
                if line.is_empty() {
                    continue;
                }
                
                request_count += 1;
                debug!("Received request #{}: {}", request_count, line);
                
                // Parse and handle request with error recovery
                match handle_single_request(line, &request_handler, &mut writer).await {
                    Ok(should_continue) => {
                        if !should_continue {
                            break;
                        }
                    }
                    Err(e) => {
                        error!("Failed to handle request: {}", e);
                        break;
                    }
                }
            }
            Ok(Err(e)) => {
                error!("Failed to read from connection: {}", e);
                break;
            }
            Err(_) => {
                warn!("Connection read timeout after {:?}", connection_timeout);
                break;
            }
        }
    }
    
    debug!("Connection closed after {} requests, duration: {:?}", 
           request_count, connection_start.elapsed());
    Ok(())
}

/// Handle a single request with error recovery
async fn handle_single_request(
    line: &str,
    request_handler: &impl Fn(DaemonRequest) -> Result<DaemonResponse, DaemonError>,
    writer: &mut tokio::net::unix::WriteHalf<'_>,
) -> Result<bool, DaemonError> {
    // Parse request with enhanced error handling
    let request = match serde_json::from_str::<DaemonRequest>(line) {
        Ok(req) => req,
        Err(e) => {
            error!("Failed to parse request: {}", e);
            
            let error_resp = DaemonResponse::Error {
                id: "parse_error".to_string(),
                message: format!("Invalid request format: {}", e),
            };
            
            send_response(writer, &error_resp).await?;
            return Ok(true); // Continue processing other requests
        }
    };
    
    // Check for shutdown request
    if matches!(request, DaemonRequest::Shutdown { .. }) {
        info!("Received shutdown request");
        let response = DaemonResponse::Success {
            id: "shutdown".to_string(),
            message: "Shutdown initiated".to_string(),
        };
        send_response(writer, &response).await?;
        return Ok(false); // Signal to close connection
    }
    
    // Handle request with timeout
    let response = match timeout(Duration::from_secs(30), async {
        request_handler(request)
    }).await {
        Ok(result) => result,
        Err(_) => {
            error!("Request handler timeout");
            Err(DaemonError::IpcError("Request processing timeout".to_string()))
        }
    };
    
    // Send response
    match response {
        Ok(resp) => {
            send_response(writer, &resp).await?;
        }
        Err(e) => {
            let error_resp = DaemonResponse::Error {
                id: "handler_error".to_string(),
                message: e.to_string(),
            };
            send_response(writer, &error_resp).await?;
        }
    }
    
    Ok(true)
}

/// Send response with error handling
async fn send_response(
    writer: &mut tokio::net::unix::WriteHalf<'_>,
    response: &DaemonResponse,
) -> Result<(), DaemonError> {
    let resp_json = serde_json::to_string(response)
        .map_err(|e| DaemonError::IpcError(format!("Failed to serialize response: {}", e)))?;
    
    let resp_line = format!("{}\n", resp_json);
    
    // Send with timeout
    timeout(
        Duration::from_secs(5),
        writer.write_all(resp_line.as_bytes())
    ).await
    .map_err(|_| DaemonError::IpcError("Response write timeout".to_string()))?
    .map_err(|e| DaemonError::IpcError(format!("Failed to write response: {}", e)))?;
    
    Ok(())
}

/// RAII guard for connection counting
struct ConnectionGuard {
    counter: std::sync::Arc<std::sync::atomic::AtomicUsize>,
}

impl ConnectionGuard {
    fn new(counter: std::sync::Arc<std::sync::atomic::AtomicUsize>) -> Self {
        Self { counter }
    }
}

impl Drop for ConnectionGuard {
    fn drop(&mut self) {
        self.counter.fetch_sub(1, std::sync::atomic::Ordering::Relaxed);
        debug!("Connection closed, active connections decreased");
    }
}
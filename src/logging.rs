use std::collections::VecDeque;
use std::fs::{File, OpenOptions};
use std::io::{Write, BufWriter};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tracing::{debug, error, info, warn};
use crate::types::DaemonError;

/// Comprehensive logging system for daemon operations
pub struct DaemonLogger {
    log_file_path: PathBuf,
    log_writer: Arc<Mutex<Option<BufWriter<File>>>>,
    connection_metrics: Arc<Mutex<ConnectionMetrics>>,
    instance_metrics: Arc<Mutex<InstanceMetrics>>,
    max_log_size_mb: u64,
    max_log_files: u32,
}

/// Connection-related metrics and logging
#[derive(Debug, Clone)]
pub struct ConnectionMetrics {
    pub total_connections: u64,
    pub active_connections: u32,
    pub failed_connections: u64,
    pub queued_connections: u32,
    pub max_queue_depth: u32,
    pub total_queue_wait_time: Duration,
    pub connection_history: VecDeque<ConnectionEvent>,
    pub average_connection_duration: Duration,
    pub last_connection_time: Option<SystemTime>,
}

/// Instance-related metrics and logging
#[derive(Debug, Clone)]
pub struct InstanceMetrics {
    pub startup_attempts: u64,
    pub successful_startups: u64,
    pub lock_acquisition_failures: u64,
    pub heartbeat_updates: u64,
    pub heartbeat_failures: u64,
    pub instance_history: VecDeque<InstanceEvent>,
    pub current_uptime: Duration,
    pub last_startup_time: Option<SystemTime>,
}

/// Connection event for detailed logging
#[derive(Debug, Clone)]
pub struct ConnectionEvent {
    pub timestamp: SystemTime,
    pub event_type: ConnectionEventType,
    pub connection_id: String,
    pub duration: Option<Duration>,
    pub queue_wait_time: Option<Duration>,
    pub request_count: Option<u32>,
    pub error_message: Option<String>,
}

/// Instance event for detailed logging
#[derive(Debug, Clone)]
pub struct InstanceEvent {
    pub timestamp: SystemTime,
    pub event_type: InstanceEventType,
    pub pid: u32,
    pub socket_path: PathBuf,
    pub error_message: Option<String>,
    pub additional_info: Option<String>,
}

/// Types of connection events
#[derive(Debug, Clone)]
pub enum ConnectionEventType {
    Accepted,
    Queued,
    ProcessingStarted,
    ProcessingCompleted,
    Failed,
    Timeout,
    Closed,
}

/// Types of instance events
#[derive(Debug, Clone)]
pub enum InstanceEventType {
    StartupAttempt,
    LockAcquired,
    LockAcquisitionFailed,
    HeartbeatUpdate,
    HeartbeatFailed,
    ShutdownInitiated,
    ShutdownCompleted,
    StaleInstanceDetected,
    InstanceRecovery,
}

impl DaemonLogger {
    /// Create a new daemon logger
    pub fn new<P: AsRef<Path>>(
        log_file_path: P,
        max_log_size_mb: u64,
        max_log_files: u32,
    ) -> Result<Self, DaemonError> {
        let log_file_path = log_file_path.as_ref().to_path_buf();
        
        // Ensure log directory exists
        if let Some(parent) = log_file_path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| DaemonError::IoError(e))?;
        }
        
        // Initialize log file
        let log_writer = Self::create_log_writer(&log_file_path)?;
        
        Ok(Self {
            log_file_path,
            log_writer: Arc::new(Mutex::new(Some(log_writer))),
            connection_metrics: Arc::new(Mutex::new(ConnectionMetrics::new())),
            instance_metrics: Arc::new(Mutex::new(InstanceMetrics::new())),
            max_log_size_mb,
            max_log_files,
        })
    }
    
    /// Log a connection event
    pub fn log_connection_event(&self, event: ConnectionEvent) {
        // Update metrics
        if let Ok(mut metrics) = self.connection_metrics.lock() {
            metrics.update_with_event(&event);
        }
        
        // Write to log file
        let log_line = format!(
            "[{}] CONNECTION {} {} - ID: {}, Duration: {:?}, Queue Wait: {:?}, Requests: {:?}, Error: {:?}\n",
            event.timestamp.duration_since(UNIX_EPOCH).unwrap_or_default().as_secs(),
            event.event_type.as_str(),
            event.connection_id,
            event.connection_id,
            event.duration,
            event.queue_wait_time,
            event.request_count,
            event.error_message
        );
        
        self.write_log_line(&log_line);
        
        // Also log to tracing system
        match event.event_type {
            ConnectionEventType::Failed | ConnectionEventType::Timeout => {
                error!("Connection event: {} - {}", event.event_type.as_str(), event.connection_id);
            }
            ConnectionEventType::Queued => {
                warn!("Connection event: {} - {}", event.event_type.as_str(), event.connection_id);
            }
            _ => {
                debug!("Connection event: {} - {}", event.event_type.as_str(), event.connection_id);
            }
        }
    }
    
    /// Log an instance event
    pub fn log_instance_event(&self, event: InstanceEvent) {
        // Update metrics
        if let Ok(mut metrics) = self.instance_metrics.lock() {
            metrics.update_with_event(&event);
        }
        
        // Write to log file
        let log_line = format!(
            "[{}] INSTANCE {} PID:{} Socket:{} - Error: {:?}, Info: {:?}\n",
            event.timestamp.duration_since(UNIX_EPOCH).unwrap_or_default().as_secs(),
            event.event_type.as_str(),
            event.pid,
            event.socket_path.display(),
            event.error_message,
            event.additional_info
        );
        
        self.write_log_line(&log_line);
        
        // Also log to tracing system
        match event.event_type {
            InstanceEventType::LockAcquisitionFailed | InstanceEventType::HeartbeatFailed => {
                error!("Instance event: {} - PID {}", event.event_type.as_str(), event.pid);
            }
            InstanceEventType::StaleInstanceDetected => {
                warn!("Instance event: {} - PID {}", event.event_type.as_str(), event.pid);
            }
            InstanceEventType::LockAcquired | InstanceEventType::ShutdownCompleted => {
                info!("Instance event: {} - PID {}", event.event_type.as_str(), event.pid);
            }
            _ => {
                debug!("Instance event: {} - PID {}", event.event_type.as_str(), event.pid);
            }
        }
    }
    
    /// Get current connection metrics
    pub fn get_connection_metrics(&self) -> Result<ConnectionMetrics, DaemonError> {
        self.connection_metrics.lock()
            .map(|metrics| metrics.clone())
            .map_err(|e| DaemonError::IpcError(format!("Failed to get connection metrics: {}", e)))
    }
    
    /// Get current instance metrics
    pub fn get_instance_metrics(&self) -> Result<InstanceMetrics, DaemonError> {
        self.instance_metrics.lock()
            .map(|metrics| metrics.clone())
            .map_err(|e| DaemonError::InstanceError(format!("Failed to get instance metrics: {}", e)))
    }
    
    /// Rotate log files if needed
    pub fn rotate_logs_if_needed(&self) -> Result<(), DaemonError> {
        let file_size = std::fs::metadata(&self.log_file_path)
            .map(|metadata| metadata.len())
            .unwrap_or(0);
        
        let max_size_bytes = self.max_log_size_mb * 1024 * 1024;
        
        if file_size > max_size_bytes {
            info!("Rotating log file (size: {} MB)", file_size / (1024 * 1024));
            self.rotate_log_files()?;
        }
        
        Ok(())
    }
    
    /// Force log rotation
    fn rotate_log_files(&self) -> Result<(), DaemonError> {
        // Close current log writer
        if let Ok(mut writer) = self.log_writer.lock() {
            if let Some(mut buf_writer) = writer.take() {
                let _ = buf_writer.flush();
            }
        }
        
        // Rotate existing log files
        for i in (1..self.max_log_files).rev() {
            let old_path = if i == 1 {
                self.log_file_path.clone()
            } else {
                self.log_file_path.with_extension(format!("log.{}", i - 1))
            };
            
            let new_path = self.log_file_path.with_extension(format!("log.{}", i));
            
            if old_path.exists() {
                if let Err(e) = std::fs::rename(&old_path, &new_path) {
                    warn!("Failed to rotate log file {} to {}: {}", 
                          old_path.display(), new_path.display(), e);
                }
            }
        }
        
        // Create new log writer
        let new_writer = Self::create_log_writer(&self.log_file_path)?;
        if let Ok(mut writer) = self.log_writer.lock() {
            *writer = Some(new_writer);
        }
        
        Ok(())
    }
    
    /// Create a new log writer
    fn create_log_writer(path: &Path) -> Result<BufWriter<File>, DaemonError> {
        let file = OpenOptions::new()
            .create(true)
            .append(true)
            .open(path)
            .map_err(|e| DaemonError::IoError(e))?;
        
        Ok(BufWriter::new(file))
    }
    
    /// Write a line to the log file
    fn write_log_line(&self, line: &str) {
        if let Ok(mut writer_opt) = self.log_writer.lock() {
            if let Some(ref mut writer) = *writer_opt {
                if let Err(e) = writer.write_all(line.as_bytes()) {
                    error!("Failed to write to log file: {}", e);
                } else {
                    let _ = writer.flush(); // Ensure immediate write
                }
            }
        }
        
        // Check if log rotation is needed (async)
        let logger = self.clone();
        tokio::spawn(async move {
            if let Err(e) = logger.rotate_logs_if_needed() {
                error!("Failed to rotate logs: {}", e);
            }
        });
    }
}

impl Clone for DaemonLogger {
    fn clone(&self) -> Self {
        Self {
            log_file_path: self.log_file_path.clone(),
            log_writer: Arc::clone(&self.log_writer),
            connection_metrics: Arc::clone(&self.connection_metrics),
            instance_metrics: Arc::clone(&self.instance_metrics),
            max_log_size_mb: self.max_log_size_mb,
            max_log_files: self.max_log_files,
        }
    }
}

impl ConnectionMetrics {
    fn new() -> Self {
        Self {
            total_connections: 0,
            active_connections: 0,
            failed_connections: 0,
            queued_connections: 0,
            max_queue_depth: 0,
            total_queue_wait_time: Duration::from_secs(0),
            connection_history: VecDeque::with_capacity(1000),
            average_connection_duration: Duration::from_secs(0),
            last_connection_time: None,
        }
    }
    
    fn update_with_event(&mut self, event: &ConnectionEvent) {
        // Update counters
        match event.event_type {
            ConnectionEventType::Accepted => {
                self.total_connections += 1;
                self.active_connections += 1;
                self.last_connection_time = Some(event.timestamp);
            }
            ConnectionEventType::Queued => {
                self.queued_connections += 1;
            }
            ConnectionEventType::ProcessingStarted => {
                if self.queued_connections > 0 {
                    self.queued_connections -= 1;
                }
            }
            ConnectionEventType::ProcessingCompleted | ConnectionEventType::Closed => {
                if self.active_connections > 0 {
                    self.active_connections -= 1;
                }
            }
            ConnectionEventType::Failed | ConnectionEventType::Timeout => {
                self.failed_connections += 1;
                if self.active_connections > 0 {
                    self.active_connections -= 1;
                }
            }
        }
        
        // Update queue metrics
        if self.queued_connections > self.max_queue_depth {
            self.max_queue_depth = self.queued_connections;
        }
        
        if let Some(wait_time) = event.queue_wait_time {
            self.total_queue_wait_time += wait_time;
        }
        
        // Add to history (keep last 1000 events)
        self.connection_history.push_back(event.clone());
        if self.connection_history.len() > 1000 {
            self.connection_history.pop_front();
        }
        
        // Update average connection duration
        if let Some(duration) = event.duration {
            let total_duration = self.average_connection_duration.as_millis() as u64 * (self.total_connections - 1) + duration.as_millis() as u64;
            self.average_connection_duration = Duration::from_millis(total_duration / self.total_connections);
        }
    }
}

impl InstanceMetrics {
    fn new() -> Self {
        Self {
            startup_attempts: 0,
            successful_startups: 0,
            lock_acquisition_failures: 0,
            heartbeat_updates: 0,
            heartbeat_failures: 0,
            instance_history: VecDeque::with_capacity(1000),
            current_uptime: Duration::from_secs(0),
            last_startup_time: None,
        }
    }
    
    fn update_with_event(&mut self, event: &InstanceEvent) {
        // Update counters
        match event.event_type {
            InstanceEventType::StartupAttempt => {
                self.startup_attempts += 1;
            }
            InstanceEventType::LockAcquired => {
                self.successful_startups += 1;
                self.last_startup_time = Some(event.timestamp);
            }
            InstanceEventType::LockAcquisitionFailed => {
                self.lock_acquisition_failures += 1;
            }
            InstanceEventType::HeartbeatUpdate => {
                self.heartbeat_updates += 1;
            }
            InstanceEventType::HeartbeatFailed => {
                self.heartbeat_failures += 1;
            }
            _ => {}
        }
        
        // Update uptime
        if let Some(startup_time) = self.last_startup_time {
            self.current_uptime = event.timestamp.duration_since(startup_time).unwrap_or_default();
        }
        
        // Add to history (keep last 1000 events)
        self.instance_history.push_back(event.clone());
        if self.instance_history.len() > 1000 {
            self.instance_history.pop_front();
        }
    }
}

impl ConnectionEventType {
    fn as_str(&self) -> &'static str {
        match self {
            ConnectionEventType::Accepted => "ACCEPTED",
            ConnectionEventType::Queued => "QUEUED",
            ConnectionEventType::ProcessingStarted => "PROCESSING_STARTED",
            ConnectionEventType::ProcessingCompleted => "PROCESSING_COMPLETED",
            ConnectionEventType::Failed => "FAILED",
            ConnectionEventType::Timeout => "TIMEOUT",
            ConnectionEventType::Closed => "CLOSED",
        }
    }
}

impl InstanceEventType {
    fn as_str(&self) -> &'static str {
        match self {
            InstanceEventType::StartupAttempt => "STARTUP_ATTEMPT",
            InstanceEventType::LockAcquired => "LOCK_ACQUIRED",
            InstanceEventType::LockAcquisitionFailed => "LOCK_ACQUISITION_FAILED",
            InstanceEventType::HeartbeatUpdate => "HEARTBEAT_UPDATE",
            InstanceEventType::HeartbeatFailed => "HEARTBEAT_FAILED",
            InstanceEventType::ShutdownInitiated => "SHUTDOWN_INITIATED",
            InstanceEventType::ShutdownCompleted => "SHUTDOWN_COMPLETED",
            InstanceEventType::StaleInstanceDetected => "STALE_INSTANCE_DETECTED",
            InstanceEventType::InstanceRecovery => "INSTANCE_RECOVERY",
        }
    }
}

/// Utility functions for logging
pub mod utils {
    use super::*;
    use uuid::Uuid;
    
    /// Generate a unique connection ID
    pub fn generate_connection_id() -> String {
        Uuid::new_v4().to_string()[..8].to_string()
    }
    
    /// Create a connection event
    pub fn create_connection_event(
        event_type: ConnectionEventType,
        connection_id: String,
        duration: Option<Duration>,
        queue_wait_time: Option<Duration>,
        request_count: Option<u32>,
        error_message: Option<String>,
    ) -> ConnectionEvent {
        ConnectionEvent {
            timestamp: SystemTime::now(),
            event_type,
            connection_id,
            duration,
            queue_wait_time,
            request_count,
            error_message,
        }
    }
    
    /// Create an instance event
    pub fn create_instance_event(
        event_type: InstanceEventType,
        pid: u32,
        socket_path: PathBuf,
        error_message: Option<String>,
        additional_info: Option<String>,
    ) -> InstanceEvent {
        InstanceEvent {
            timestamp: SystemTime::now(),
            event_type,
            pid,
            socket_path,
            error_message,
            additional_info,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;
    
    #[test]
    fn test_daemon_logger_creation() {
        let temp_dir = TempDir::new().unwrap();
        let log_path = temp_dir.path().join("daemon.log");
        
        let logger = DaemonLogger::new(&log_path, 10, 5).unwrap();
        assert!(log_path.exists());
    }
    
    #[test]
    fn test_connection_metrics_update() {
        let mut metrics = ConnectionMetrics::new();
        
        let event = utils::create_connection_event(
            ConnectionEventType::Accepted,
            "test-123".to_string(),
            None,
            None,
            None,
            None,
        );
        
        metrics.update_with_event(&event);
        
        assert_eq!(metrics.total_connections, 1);
        assert_eq!(metrics.active_connections, 1);
        assert_eq!(metrics.connection_history.len(), 1);
    }
    
    #[test]
    fn test_instance_metrics_update() {
        let mut metrics = InstanceMetrics::new();
        
        let event = utils::create_instance_event(
            InstanceEventType::LockAcquired,
            12345,
            PathBuf::from("/tmp/test.sock"),
            None,
            None,
        );
        
        metrics.update_with_event(&event);
        
        assert_eq!(metrics.successful_startups, 1);
        assert_eq!(metrics.instance_history.len(), 1);
        assert!(metrics.last_startup_time.is_some());
    }
}
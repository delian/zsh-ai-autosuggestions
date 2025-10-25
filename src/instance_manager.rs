use std::fs::{File, OpenOptions};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tracing::{debug, error, info, warn};
use crate::types::DaemonError;
use crate::logging::{DaemonLogger, InstanceEventType, utils as logging_utils};

/// Manages daemon instance locking to prevent multiple instances
pub struct InstanceManager {
    lock_file_path: PathBuf,
    socket_path: PathBuf,
    lock_file: Option<File>,
    pid: u32,
    logger: Option<DaemonLogger>,
}

/// Information about a daemon instance lock
#[derive(Debug, Clone)]
pub struct LockInfo {
    pub pid: u32,
    pub socket_path: PathBuf,
    pub created_at: SystemTime,
    pub last_heartbeat: SystemTime,
}

impl InstanceManager {
    /// Create a new instance manager for the given socket path
    pub fn new<P: AsRef<Path>>(socket_path: P) -> Self {
        let socket_path = socket_path.as_ref().to_path_buf();
        let lock_file_path = socket_path.with_extension("lock");
        let pid = process::id();
        
        Self {
            lock_file_path,
            socket_path,
            lock_file: None,
            pid,
            logger: None,
        }
    }
    
    /// Create a new instance manager with logging
    pub fn new_with_logger<P: AsRef<Path>>(socket_path: P, logger: DaemonLogger) -> Self {
        let socket_path = socket_path.as_ref().to_path_buf();
        let lock_file_path = socket_path.with_extension("lock");
        let pid = process::id();
        
        Self {
            lock_file_path,
            socket_path,
            lock_file: None,
            pid,
            logger: Some(logger),
        }
    }
    
    /// Attempt to acquire the instance lock
    pub fn acquire_lock(&mut self) -> Result<(), DaemonError> {
        debug!("Attempting to acquire instance lock: {}", self.lock_file_path.display());
        
        // Log startup attempt
        if let Some(ref logger) = self.logger {
            let event = logging_utils::create_instance_event(
                InstanceEventType::StartupAttempt,
                self.pid,
                self.socket_path.clone(),
                None,
                Some(format!("Lock file: {}", self.lock_file_path.display())),
            );
            logger.log_instance_event(event);
        }
        
        // Check if lock file exists and validate it
        if self.lock_file_path.exists() {
            match self.validate_existing_lock() {
                Ok(true) => {
                    // Valid lock exists, another instance is running
                    let lock_info = self.read_lock_info()?;
                    let error_msg = format!(
                        "Another daemon instance is already running (PID: {}, Socket: {})",
                        lock_info.pid,
                        lock_info.socket_path.display()
                    );
                    
                    // Log lock acquisition failure
                    if let Some(ref logger) = self.logger {
                        let event = logging_utils::create_instance_event(
                            InstanceEventType::LockAcquisitionFailed,
                            self.pid,
                            self.socket_path.clone(),
                            Some(error_msg.clone()),
                            Some(format!("Existing PID: {}", lock_info.pid)),
                        );
                        logger.log_instance_event(event);
                    }
                    
                    return Err(DaemonError::InstanceError(error_msg));
                }
                Ok(false) => {
                    // Stale lock, clean it up
                    info!("Cleaning up stale lock file");
                    
                    // Log stale instance detection
                    if let Some(ref logger) = self.logger {
                        let event = logging_utils::create_instance_event(
                            InstanceEventType::StaleInstanceDetected,
                            self.pid,
                            self.socket_path.clone(),
                            None,
                            Some("Cleaning up stale lock file".to_string()),
                        );
                        logger.log_instance_event(event);
                    }
                    
                    self.cleanup_stale_lock()?;
                }
                Err(e) => {
                    warn!("Error validating existing lock: {}, attempting cleanup", e);
                    self.cleanup_stale_lock()?;
                }
            }
        }
        
        // Create lock file with exclusive access
        let lock_file = OpenOptions::new()
            .create(true)
            .write(true)
            .truncate(true)
            .open(&self.lock_file_path)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to create lock file {}: {}", 
                self.lock_file_path.display(), 
                e
            )))?;
        
        // Write lock information
        self.write_lock_info(&lock_file)?;
        
        // Store the lock file handle
        self.lock_file = Some(lock_file);
        
        info!("Successfully acquired instance lock (PID: {})", self.pid);
        
        // Log successful lock acquisition
        if let Some(ref logger) = self.logger {
            let event = logging_utils::create_instance_event(
                InstanceEventType::LockAcquired,
                self.pid,
                self.socket_path.clone(),
                None,
                Some(format!("Lock file: {}", self.lock_file_path.display())),
            );
            logger.log_instance_event(event);
        }
        
        Ok(())
    }
    
    /// Release the instance lock
    pub fn release_lock(&mut self) -> Result<(), DaemonError> {
        debug!("Releasing instance lock");
        
        // Log shutdown initiation
        if let Some(ref logger) = self.logger {
            let event = logging_utils::create_instance_event(
                InstanceEventType::ShutdownInitiated,
                self.pid,
                self.socket_path.clone(),
                None,
                None,
            );
            logger.log_instance_event(event);
        }
        
        // Close the lock file
        if let Some(_lock_file) = self.lock_file.take() {
            // File will be closed when dropped
        }
        
        // Remove the lock file
        if self.lock_file_path.exists() {
            std::fs::remove_file(&self.lock_file_path)
                .map_err(|e| DaemonError::InstanceError(format!(
                    "Failed to remove lock file {}: {}", 
                    self.lock_file_path.display(), 
                    e
                )))?;
        }
        
        info!("Successfully released instance lock");
        
        // Log shutdown completion
        if let Some(ref logger) = self.logger {
            let event = logging_utils::create_instance_event(
                InstanceEventType::ShutdownCompleted,
                self.pid,
                self.socket_path.clone(),
                None,
                None,
            );
            logger.log_instance_event(event);
        }
        
        Ok(())
    }
    
    /// Update the heartbeat in the lock file
    pub fn update_heartbeat(&self) -> Result<(), DaemonError> {
        if let Some(ref _lock_file) = self.lock_file {
            // Rewrite the lock file with updated timestamp
            let file = OpenOptions::new()
                .write(true)
                .truncate(true)
                .open(&self.lock_file_path)
                .map_err(|e| {
                    // Log heartbeat failure
                    if let Some(ref logger) = self.logger {
                        let event = logging_utils::create_instance_event(
                            InstanceEventType::HeartbeatFailed,
                            self.pid,
                            self.socket_path.clone(),
                            Some(e.to_string()),
                            None,
                        );
                        logger.log_instance_event(event);
                    }
                    
                    DaemonError::InstanceError(format!(
                        "Failed to open lock file for heartbeat update: {}", e
                    ))
                })?;
            
            self.write_lock_info(&file)?;
            debug!("Updated heartbeat in lock file");
            
            // Log successful heartbeat update
            if let Some(ref logger) = self.logger {
                let event = logging_utils::create_instance_event(
                    InstanceEventType::HeartbeatUpdate,
                    self.pid,
                    self.socket_path.clone(),
                    None,
                    None,
                );
                logger.log_instance_event(event);
            }
        }
        
        Ok(())
    }
    
    /// Check if another instance is running
    pub fn is_another_instance_running(&self) -> Result<bool, DaemonError> {
        if !self.lock_file_path.exists() {
            return Ok(false);
        }
        
        self.validate_existing_lock()
    }
    
    /// Get information about the current lock
    pub fn get_lock_info(&self) -> Result<Option<LockInfo>, DaemonError> {
        if !self.lock_file_path.exists() {
            return Ok(None);
        }
        
        Ok(Some(self.read_lock_info()?))
    }
    
    /// Validate an existing lock file
    fn validate_existing_lock(&self) -> Result<bool, DaemonError> {
        let lock_info = self.read_lock_info()?;
        
        // Check if the process is still running
        if !self.is_process_running(lock_info.pid) {
            debug!("Process {} is no longer running, lock is stale", lock_info.pid);
            return Ok(false);
        }
        
        // Check if the socket file exists
        if !lock_info.socket_path.exists() {
            debug!("Socket file {} does not exist, lock may be stale", lock_info.socket_path.display());
            return Ok(false);
        }
        
        // Check heartbeat age (if older than 5 minutes, consider stale)
        let heartbeat_age = SystemTime::now()
            .duration_since(lock_info.last_heartbeat)
            .unwrap_or(Duration::from_secs(0));
        
        if heartbeat_age > Duration::from_secs(300) { // 5 minutes
            debug!("Lock heartbeat is {} seconds old, considering stale", heartbeat_age.as_secs());
            return Ok(false);
        }
        
        debug!("Lock is valid (PID: {}, heartbeat age: {}s)", 
               lock_info.pid, heartbeat_age.as_secs());
        Ok(true)
    }
    
    /// Read lock information from the lock file
    fn read_lock_info(&self) -> Result<LockInfo, DaemonError> {
        let mut file = File::open(&self.lock_file_path)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to open lock file {}: {}", 
                self.lock_file_path.display(), 
                e
            )))?;
        
        let mut contents = String::new();
        file.read_to_string(&mut contents)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to read lock file: {}", e
            )))?;
        
        // Parse lock file format: PID|SOCKET_PATH|CREATED_AT|LAST_HEARTBEAT
        let parts: Vec<&str> = contents.trim().split('|').collect();
        if parts.len() != 4 {
            return Err(DaemonError::InstanceError(
                "Invalid lock file format".to_string()
            ));
        }
        
        let pid = parts[0].parse::<u32>()
            .map_err(|e| DaemonError::InstanceError(format!("Invalid PID in lock file: {}", e)))?;
        
        let socket_path = PathBuf::from(parts[1]);
        
        let created_at = UNIX_EPOCH + Duration::from_secs(
            parts[2].parse::<u64>()
                .map_err(|e| DaemonError::InstanceError(format!("Invalid created_at timestamp: {}", e)))?
        );
        
        let last_heartbeat = UNIX_EPOCH + Duration::from_secs(
            parts[3].parse::<u64>()
                .map_err(|e| DaemonError::InstanceError(format!("Invalid heartbeat timestamp: {}", e)))?
        );
        
        Ok(LockInfo {
            pid,
            socket_path,
            created_at,
            last_heartbeat,
        })
    }
    
    /// Write lock information to the lock file
    fn write_lock_info(&self, file: &File) -> Result<(), DaemonError> {
        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or(Duration::from_secs(0))
            .as_secs();
        
        let lock_content = format!("{}|{}|{}|{}\n", 
                                  self.pid,
                                  self.socket_path.display(),
                                  now,
                                  now);
        
        // We need to use a mutable reference to write
        let mut temp_file = OpenOptions::new()
            .write(true)
            .truncate(true)
            .open(&self.lock_file_path)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to open lock file for writing: {}", e
            )))?;
        
        temp_file.write_all(lock_content.as_bytes())
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to write lock file: {}", e
            )))?;
        
        Ok(())
    }
    
    /// Clean up a stale lock file
    fn cleanup_stale_lock(&self) -> Result<(), DaemonError> {
        if self.lock_file_path.exists() {
            std::fs::remove_file(&self.lock_file_path)
                .map_err(|e| DaemonError::InstanceError(format!(
                    "Failed to remove stale lock file {}: {}", 
                    self.lock_file_path.display(), 
                    e
                )))?;
            
            info!("Removed stale lock file: {}", self.lock_file_path.display());
        }
        
        Ok(())
    }
    
    /// Check if a process is running (Unix-specific)
    fn is_process_running(&self, pid: u32) -> bool {
        #[cfg(unix)]
        {
            // Use kill(pid, 0) to check if process exists
            let c_pid = pid as libc::pid_t;
            let result = unsafe { libc::kill(c_pid, 0) };
            
            if result == 0 {
                true // Process exists
            } else {
                let errno = unsafe { *libc::__errno_location() };
                match errno {
                    libc::ESRCH => false, // No such process
                    libc::EPERM => true,  // Process exists but no permission to signal
                    _ => false,           // Other error, assume process doesn't exist
                }
            }
        }
        
        #[cfg(not(unix))]
        {
            // Fallback for non-Unix systems - always return false for now
            warn!("Process existence check not implemented for this platform");
            false
        }
    }
    
    /// Get the lock file path
    pub fn lock_file_path(&self) -> &Path {
        &self.lock_file_path
    }
    
    /// Get the socket path
    pub fn socket_path(&self) -> &Path {
        &self.socket_path
    }
}

impl Drop for InstanceManager {
    fn drop(&mut self) {
        // Attempt to release the lock on drop
        if let Err(e) = self.release_lock() {
            error!("Failed to release lock during drop: {}", e);
        }
    }
}

/// Utility functions for instance management
pub mod utils {
    use super::*;
    
    /// Find and clean up all stale lock files in a directory
    pub fn cleanup_stale_locks<P: AsRef<Path>>(dir: P) -> Result<Vec<PathBuf>, DaemonError> {
        let dir = dir.as_ref();
        let mut cleaned_locks = Vec::new();
        
        if !dir.exists() {
            return Ok(cleaned_locks);
        }
        
        let entries = std::fs::read_dir(dir)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to read directory {}: {}", dir.display(), e
            )))?;
        
        for entry in entries {
            let entry = entry.map_err(|e| DaemonError::InstanceError(format!(
                "Failed to read directory entry: {}", e
            )))?;
            
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) == Some("lock") {
                // Try to determine the socket path from the lock file name
                let socket_path = path.with_extension("sock");
                let instance_manager = InstanceManager::new(&socket_path);
                
                match instance_manager.validate_existing_lock() {
                    Ok(false) => {
                        // Stale lock, clean it up
                        if let Err(e) = std::fs::remove_file(&path) {
                            warn!("Failed to remove stale lock file {}: {}", path.display(), e);
                        } else {
                            info!("Cleaned up stale lock file: {}", path.display());
                            cleaned_locks.push(path);
                        }
                    }
                    Ok(true) => {
                        debug!("Lock file {} is valid, skipping", path.display());
                    }
                    Err(e) => {
                        warn!("Error validating lock file {}: {}", path.display(), e);
                    }
                }
            }
        }
        
        Ok(cleaned_locks)
    }
    
    /// Get information about all daemon instances in a directory
    pub fn list_daemon_instances<P: AsRef<Path>>(dir: P) -> Result<Vec<LockInfo>, DaemonError> {
        let dir = dir.as_ref();
        let mut instances = Vec::new();
        
        if !dir.exists() {
            return Ok(instances);
        }
        
        let entries = std::fs::read_dir(dir)
            .map_err(|e| DaemonError::InstanceError(format!(
                "Failed to read directory {}: {}", dir.display(), e
            )))?;
        
        for entry in entries {
            let entry = entry.map_err(|e| DaemonError::InstanceError(format!(
                "Failed to read directory entry: {}", e
            )))?;
            
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) == Some("lock") {
                let socket_path = path.with_extension("sock");
                let instance_manager = InstanceManager::new(&socket_path);
                
                if let Ok(Some(lock_info)) = instance_manager.get_lock_info() {
                    instances.push(lock_info);
                }
            }
        }
        
        Ok(instances)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use tempfile::TempDir;
    
    #[test]
    fn test_instance_manager_creation() {
        let temp_dir = TempDir::new().unwrap();
        let socket_path = temp_dir.path().join("test.sock");
        
        let manager = InstanceManager::new(&socket_path);
        assert_eq!(manager.socket_path(), socket_path);
        assert_eq!(manager.lock_file_path(), socket_path.with_extension("lock"));
    }
    
    #[test]
    fn test_lock_acquisition_and_release() {
        let temp_dir = TempDir::new().unwrap();
        let socket_path = temp_dir.path().join("test.sock");
        
        let mut manager = InstanceManager::new(&socket_path);
        
        // Should be able to acquire lock
        assert!(manager.acquire_lock().is_ok());
        assert!(manager.lock_file_path().exists());
        
        // Should be able to release lock
        assert!(manager.release_lock().is_ok());
        assert!(!manager.lock_file_path().exists());
    }
    
    #[test]
    fn test_duplicate_lock_prevention() {
        let temp_dir = TempDir::new().unwrap();
        let socket_path = temp_dir.path().join("test.sock");
        
        let mut manager1 = InstanceManager::new(&socket_path);
        let mut manager2 = InstanceManager::new(&socket_path);
        
        // First manager should acquire lock successfully
        assert!(manager1.acquire_lock().is_ok());
        
        // Second manager should fail to acquire lock
        assert!(manager2.acquire_lock().is_err());
        
        // After first manager releases, second should succeed
        assert!(manager1.release_lock().is_ok());
        assert!(manager2.acquire_lock().is_ok());
        
        // Clean up
        assert!(manager2.release_lock().is_ok());
    }
    
    #[test]
    fn test_stale_lock_cleanup() {
        let temp_dir = TempDir::new().unwrap();
        let socket_path = temp_dir.path().join("test.sock");
        let lock_path = socket_path.with_extension("lock");
        
        // Create a stale lock file manually
        let stale_content = format!("99999|{}|{}|{}\n", 
                                   socket_path.display(),
                                   0, // Very old timestamp
                                   0);
        fs::write(&lock_path, stale_content).unwrap();
        
        let mut manager = InstanceManager::new(&socket_path);
        
        // Should be able to acquire lock despite existing stale lock
        assert!(manager.acquire_lock().is_ok());
        assert!(manager.release_lock().is_ok());
    }
}
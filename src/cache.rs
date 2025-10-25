use crate::types::CacheEntry;
use lru::LruCache;
use std::collections::{HashMap, hash_map::DefaultHasher};
use std::hash::{Hash, Hasher};
use std::num::NonZeroUsize;
use std::path::PathBuf;
use std::sync::{Arc, RwLock};
use std::time::{Duration, SystemTime};
use tracing::{debug, info, warn};

/// Cache manager for storing AI predictions
pub struct CacheManager {
    cache: Arc<RwLock<LruCache<u64, CacheEntry>>>,
    max_size: usize,
    default_ttl: Duration,
    stats: Arc<RwLock<CacheStats>>,
    invalidation_rules: Arc<RwLock<Vec<InvalidationRule>>>,
    directory_watchers: Arc<RwLock<HashMap<PathBuf, SystemTime>>>,
    warming_patterns: Arc<RwLock<Vec<WarmingPattern>>>,
}

/// Cache statistics
#[derive(Debug, Default)]
pub struct CacheStats {
    pub hits: u64,
    pub misses: u64,
    pub evictions: u64,
    pub size: usize,
    pub invalidations: u64,
    pub warming_hits: u64,
}

/// Cache invalidation rule
#[derive(Debug, Clone)]
pub struct InvalidationRule {
    pub trigger: InvalidationTrigger,
    pub pattern: String,
    pub description: String,
}

/// Triggers for cache invalidation
#[derive(Debug, Clone)]
pub enum InvalidationTrigger {
    DirectoryChange(PathBuf),
    CommandPattern(String),
    TimeElapsed(Duration),
    ContextChange(String),
}

/// Cache warming pattern for common commands
#[derive(Debug, Clone)]
pub struct WarmingPattern {
    pub prefix_pattern: String,
    pub context_requirements: Vec<String>,
    pub priority: u8,
    pub last_warmed: Option<SystemTime>,
}

/// Cache optimization result
#[derive(Debug, Default)]
pub struct CacheOptimizationResult {
    pub entries_removed: usize,
    pub memory_freed_bytes: usize,
    pub performance_improvement: f64,
    pub recommendations: Vec<CacheRecommendation>,
}

/// Cache optimization recommendation
#[derive(Debug, Clone)]
pub struct CacheRecommendation {
    pub category: String,
    pub priority: String,
    pub description: String,
    pub action: String,
}

/// Cache memory usage information
#[derive(Debug)]
pub struct CacheMemoryUsage {
    pub total_bytes: usize,
    pub entry_count: usize,
    pub avg_entry_size_bytes: usize,
    pub max_capacity: usize,
    pub utilization_percent: f64,
}

/// Context for cache warming
#[derive(Debug)]
pub struct CacheWarmingContext {
    pub current_directory: PathBuf,
    pub recent_commands: Vec<String>,
    pub environment_vars: HashMap<String, String>,
    pub time_of_day: u8, // Hour of day (0-23)
}

/// Cache resource limits
#[derive(Debug, Default)]
pub struct CacheResourceLimits {
    pub max_size: Option<usize>,
    pub default_ttl: Option<Duration>,
    pub max_memory_bytes: Option<usize>,
}

impl CacheManager {
    /// Create a new cache manager
    pub fn new(max_size: usize, default_ttl: Duration) -> Self {
        let capacity = NonZeroUsize::new(max_size).unwrap_or(NonZeroUsize::new(1000).unwrap());
        
        let manager = Self {
            cache: Arc::new(RwLock::new(LruCache::new(capacity))),
            max_size,
            default_ttl,
            stats: Arc::new(RwLock::new(CacheStats::default())),
            invalidation_rules: Arc::new(RwLock::new(Vec::new())),
            directory_watchers: Arc::new(RwLock::new(HashMap::new())),
            warming_patterns: Arc::new(RwLock::new(Vec::new())),
        };
        
        // Initialize default invalidation rules
        manager.setup_default_invalidation_rules();
        manager.setup_default_warming_patterns();
        
        manager
    }
    
    /// Generate a cache key from context
    pub fn generate_key(
        prefix: &str,
        cwd: &str,
        history: &[String],
        env_vars: &std::collections::HashMap<String, String>,
    ) -> u64 {
        let mut hasher = DefaultHasher::new();
        
        // Hash the prefix (most important)
        prefix.hash(&mut hasher);
        
        // Hash current directory
        cwd.hash(&mut hasher);
        
        // Hash recent history (limited to avoid too much variation)
        for cmd in history.iter().take(5) {
            cmd.hash(&mut hasher);
        }
        
        // Hash relevant environment variables
        for (key, value) in env_vars {
            if is_relevant_env_var(key) {
                key.hash(&mut hasher);
                value.hash(&mut hasher);
            }
        }
        
        hasher.finish()
    }
    
    /// Get a cached suggestion
    pub fn get(&self, key: u64) -> Option<String> {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        if let Some(entry) = cache.get(&key) {
            // Check if entry is still valid
            if !self.is_expired(entry) {
                stats.hits += 1;
                debug!("Cache hit for key: {}", key);
                return Some(entry.suggestion.clone());
            } else {
                // Remove expired entry
                cache.pop(&key);
                debug!("Removed expired cache entry for key: {}", key);
            }
        }
        
        stats.misses += 1;
        debug!("Cache miss for key: {}", key);
        None
    }
    
    /// Store a suggestion in the cache
    pub fn put(&self, key: u64, suggestion: String, confidence: f32) {
        let entry = CacheEntry {
            suggestion,
            confidence,
            context_hash: key,
            created_at: SystemTime::now(),
            ttl: self.default_ttl,
            access_count: 1,
        };
        
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        // Check if we're evicting an entry
        if cache.len() >= self.max_size {
            stats.evictions += 1;
        }
        
        cache.put(key, entry);
        stats.size = cache.len();
        
        debug!("Cached suggestion for key: {}", key);
    }
    
    /// Invalidate cache entries matching a pattern
    pub fn invalidate_pattern(&self, pattern: &str) -> usize {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        let mut removed_count = 0;
        let keys_to_remove: Vec<u64> = cache
            .iter()
            .filter_map(|(key, entry)| {
                if entry.suggestion.contains(pattern) {
                    Some(*key)
                } else {
                    None
                }
            })
            .collect();
        
        for key in keys_to_remove {
            cache.pop(&key);
            removed_count += 1;
        }
        
        stats.size = cache.len();
        
        if removed_count > 0 {
            info!("Invalidated {} cache entries matching pattern: {}", removed_count, pattern);
        }
        
        removed_count
    }
    
    /// Clear all cache entries
    pub fn clear(&self) {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        let cleared_count = cache.len();
        cache.clear();
        stats.size = 0;
        
        info!("Cleared {} cache entries", cleared_count);
    }
    
    /// Optimize cache performance and memory usage
    pub fn optimize_cache(&self) -> CacheOptimizationResult {
        let mut optimization_result = CacheOptimizationResult {
            entries_removed: 0,
            memory_freed_bytes: 0,
            performance_improvement: 0.0,
            recommendations: Vec::new(),
        };
        
        // Remove expired entries
        let expired_removed = self.cleanup_expired();
        optimization_result.entries_removed += expired_removed;
        
        // Remove low-confidence entries if cache is near capacity
        let low_confidence_removed = self.cleanup_low_confidence_entries();
        optimization_result.entries_removed += low_confidence_removed;
        
        // Optimize cache size based on usage patterns
        self.optimize_cache_size(&mut optimization_result);
        
        // Generate recommendations
        self.generate_cache_recommendations(&mut optimization_result);
        
        optimization_result
    }
    
    /// Remove low-confidence entries when cache is near capacity
    fn cleanup_low_confidence_entries(&self) -> usize {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        // Only cleanup if cache is more than 80% full
        if cache.len() < (self.max_size * 80 / 100) {
            return 0;
        }
        
        let mut low_confidence_keys = Vec::new();
        
        // Find entries with confidence < 0.3
        for (key, entry) in cache.iter() {
            if entry.confidence < 0.3 {
                low_confidence_keys.push(*key);
            }
        }
        
        // Remove up to 20% of low-confidence entries
        let max_to_remove = low_confidence_keys.len().min(self.max_size / 5);
        let mut removed_count = 0;
        
        for key in low_confidence_keys.into_iter().take(max_to_remove) {
            cache.pop(&key);
            removed_count += 1;
        }
        
        stats.size = cache.len();
        
        if removed_count > 0 {
            info!("Removed {} low-confidence cache entries", removed_count);
        }
        
        removed_count
    }
    
    /// Optimize cache size based on usage patterns
    fn optimize_cache_size(&self, result: &mut CacheOptimizationResult) {
        let stats = self.stats.read().unwrap();
        let hit_ratio = if stats.hits + stats.misses > 0 {
            stats.hits as f64 / (stats.hits + stats.misses) as f64
        } else {
            0.0
        };
        
        // Recommend cache size adjustments
        if hit_ratio < 0.3 && stats.size > 100 {
            result.recommendations.push(CacheRecommendation {
                category: "Size".to_string(),
                priority: "Medium".to_string(),
                description: "Low hit ratio suggests cache may be too small or TTL too short".to_string(),
                action: "Consider increasing cache size or TTL".to_string(),
            });
        } else if hit_ratio > 0.9 && stats.size < self.max_size / 2 {
            result.recommendations.push(CacheRecommendation {
                category: "Size".to_string(),
                priority: "Low".to_string(),
                description: "High hit ratio with low utilization suggests cache could be smaller".to_string(),
                action: "Consider reducing cache size to free memory".to_string(),
            });
        }
        
        result.performance_improvement = hit_ratio;
    }
    
    /// Generate cache optimization recommendations
    fn generate_cache_recommendations(&self, result: &mut CacheOptimizationResult) {
        let stats = self.stats.read().unwrap();
        
        // Check eviction rate
        if stats.evictions > stats.hits / 2 {
            result.recommendations.push(CacheRecommendation {
                category: "Evictions".to_string(),
                priority: "High".to_string(),
                description: "High eviction rate indicates cache thrashing".to_string(),
                action: "Increase cache size or reduce TTL for better performance".to_string(),
            });
        }
        
        // Check invalidation rate
        if stats.invalidations > stats.hits / 10 {
            result.recommendations.push(CacheRecommendation {
                category: "Invalidations".to_string(),
                priority: "Medium".to_string(),
                description: "High invalidation rate may indicate overly aggressive invalidation rules".to_string(),
                action: "Review and optimize invalidation rules".to_string(),
            });
        }
        
        // Check warming effectiveness
        if stats.warming_hits < stats.hits / 20 {
            result.recommendations.push(CacheRecommendation {
                category: "Warming".to_string(),
                priority: "Low".to_string(),
                description: "Cache warming is not very effective".to_string(),
                action: "Review and optimize cache warming patterns".to_string(),
            });
        }
    }
    
    /// Get memory usage estimation
    pub fn get_memory_usage(&self) -> CacheMemoryUsage {
        let cache = self.cache.read().unwrap();
        let stats = self.stats.read().unwrap();
        
        let mut total_memory = 0usize;
        let mut entry_count = 0usize;
        let mut avg_entry_size = 0usize;
        
        for (_, entry) in cache.iter() {
            let entry_size = std::mem::size_of::<CacheEntry>() + entry.suggestion.len();
            total_memory += entry_size;
            entry_count += 1;
        }
        
        if entry_count > 0 {
            avg_entry_size = total_memory / entry_count;
        }
        
        CacheMemoryUsage {
            total_bytes: total_memory,
            entry_count,
            avg_entry_size_bytes: avg_entry_size,
            max_capacity: self.max_size,
            utilization_percent: (entry_count as f64 / self.max_size as f64) * 100.0,
        }
    }
    
    /// Implement intelligent cache warming
    pub fn warm_cache(&self, context: &CacheWarmingContext) -> usize {
        let warming_patterns = self.warming_patterns.read().unwrap();
        let mut warmed_count = 0;
        
        for pattern in warming_patterns.iter() {
            if self.should_warm_pattern(pattern, context) {
                // This would typically involve making API calls to pre-populate cache
                // For now, we'll just track that warming was attempted
                let mut stats = self.stats.write().unwrap();
                stats.warming_hits += 1;
                warmed_count += 1;
                
                debug!("Warmed cache for pattern: {}", pattern.prefix_pattern);
            }
        }
        
        if warmed_count > 0 {
            info!("Warmed {} cache entries", warmed_count);
        }
        
        warmed_count
    }
    
    /// Check if a pattern should be warmed
    fn should_warm_pattern(&self, pattern: &WarmingPattern, context: &CacheWarmingContext) -> bool {
        // Check if pattern matches current context
        if !context.current_directory.to_string_lossy().contains(&pattern.prefix_pattern) {
            return false;
        }
        
        // Check if we've warmed this pattern recently
        if let Some(last_warmed) = pattern.last_warmed {
            if last_warmed.elapsed().unwrap_or(Duration::from_secs(0)) < Duration::from_secs(300) {
                return false; // Don't warm more than once every 5 minutes
            }
        }
        
        // Check context requirements
        for requirement in &pattern.context_requirements {
            if !context.environment_vars.contains_key(requirement) {
                return false;
            }
        }
        
        true
    }
    
    /// Set cache resource limits
    pub fn set_resource_limits(&mut self, limits: CacheResourceLimits) {
        // Update max size if provided
        if let Some(new_max_size) = limits.max_size {
            self.max_size = new_max_size;
            
            // Resize cache if needed
            let mut cache = self.cache.write().unwrap();
            if let Some(new_capacity) = NonZeroUsize::new(new_max_size) {
                cache.resize(new_capacity);
                info!("Updated cache max size to {}", new_max_size);
            }
        }
        
        // Update TTL if provided
        if let Some(new_ttl) = limits.default_ttl {
            self.default_ttl = new_ttl;
            info!("Updated cache default TTL to {:?}", new_ttl);
        }
    }
    
    /// Get cache statistics
    pub fn get_stats(&self) -> CacheStats {
        let stats = self.stats.read().unwrap();
        CacheStats {
            hits: stats.hits,
            misses: stats.misses,
            evictions: stats.evictions,
            size: stats.size,
            invalidations: stats.invalidations,
            warming_hits: stats.warming_hits,
        }
    }
    
    /// Clean up expired entries
    pub fn cleanup_expired(&self) -> usize {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        let mut removed_count = 0;
        let keys_to_remove: Vec<u64> = cache
            .iter()
            .filter_map(|(key, entry)| {
                if self.is_expired(entry) {
                    Some(*key)
                } else {
                    None
                }
            })
            .collect();
        
        for key in keys_to_remove {
            cache.pop(&key);
            removed_count += 1;
        }
        
        stats.size = cache.len();
        
        if removed_count > 0 {
            debug!("Cleaned up {} expired cache entries", removed_count);
        }
        
        removed_count
    }
    
    /// Check if a cache entry is expired
    fn is_expired(&self, entry: &CacheEntry) -> bool {
        match SystemTime::now().duration_since(entry.created_at) {
            Ok(age) => age > entry.ttl,
            Err(_) => {
                warn!("Invalid timestamp in cache entry");
                true // Treat as expired if timestamp is invalid
            }
        }
    }
    
    /// Setup default invalidation rules
    fn setup_default_invalidation_rules(&self) {
        let mut rules = self.invalidation_rules.write().unwrap();
        
        // Git operations invalidate git-related cache entries
        rules.push(InvalidationRule {
            trigger: InvalidationTrigger::CommandPattern("git".to_string()),
            pattern: "git".to_string(),
            description: "Invalidate git-related suggestions after git commands".to_string(),
        });
        
        // Package manager operations invalidate related cache
        rules.push(InvalidationRule {
            trigger: InvalidationTrigger::CommandPattern("npm|yarn|pip|cargo".to_string()),
            pattern: "npm|yarn|pip|cargo".to_string(),
            description: "Invalidate package manager suggestions after package operations".to_string(),
        });
        
        // Directory changes invalidate location-specific cache
        rules.push(InvalidationRule {
            trigger: InvalidationTrigger::ContextChange("cwd".to_string()),
            pattern: "*".to_string(),
            description: "Invalidate cache entries when directory changes significantly".to_string(),
        });
    }
    
    /// Setup default warming patterns for common commands
    fn setup_default_warming_patterns(&self) {
        let mut patterns = self.warming_patterns.write().unwrap();
        
        patterns.push(WarmingPattern {
            prefix_pattern: "git ".to_string(),
            context_requirements: vec!["git_repo".to_string()],
            priority: 9,
            last_warmed: None,
        });
        
        patterns.push(WarmingPattern {
            prefix_pattern: "npm ".to_string(),
            context_requirements: vec!["package_json".to_string()],
            priority: 8,
            last_warmed: None,
        });
        
        patterns.push(WarmingPattern {
            prefix_pattern: "docker ".to_string(),
            context_requirements: vec!["dockerfile".to_string()],
            priority: 7,
            last_warmed: None,
        });
        
        patterns.push(WarmingPattern {
            prefix_pattern: "cd ".to_string(),
            context_requirements: vec![],
            priority: 6,
            last_warmed: None,
        });
    }
    
    /// Generate context-aware cache key with improved hashing
    pub fn generate_context_key(
        prefix: &str,
        cwd: &str,
        history: &[String],
        env_vars: &std::collections::HashMap<String, String>,
        git_status: Option<&crate::types::GitStatus>,
    ) -> u64 {
        let mut hasher = DefaultHasher::new();
        
        // Hash the prefix with higher weight
        prefix.hash(&mut hasher);
        
        // Hash current directory with normalization
        let normalized_cwd = normalize_path(cwd);
        normalized_cwd.hash(&mut hasher);
        
        // Hash contextual command history (more intelligent selection)
        let relevant_history = extract_relevant_history(prefix, history);
        for cmd in relevant_history {
            cmd.hash(&mut hasher);
        }
        
        // Hash git context if available
        if let Some(git) = git_status {
            git.branch.hash(&mut hasher);
            git.has_changes.hash(&mut hasher);
            git.has_staged.hash(&mut hasher);
        }
        
        // Hash relevant environment variables with filtering
        for (key, value) in env_vars {
            if is_contextually_relevant_env_var(key, prefix) {
                key.hash(&mut hasher);
                value.hash(&mut hasher);
            }
        }
        
        hasher.finish()
    }
    
    /// Add invalidation rule
    pub fn add_invalidation_rule(&self, rule: InvalidationRule) {
        let mut rules = self.invalidation_rules.write().unwrap();
        let description = rule.description.clone();
        rules.push(rule);
        debug!("Added invalidation rule: {}", description);
    }
    
    /// Check and apply invalidation rules based on context change
    pub fn check_invalidation_triggers(
        &self,
        old_context: &crate::types::CommandContext,
        new_context: &crate::types::CommandContext,
    ) -> usize {
        let rules = self.invalidation_rules.read().unwrap();
        let mut total_invalidated = 0;
        
        for rule in rules.iter() {
            match &rule.trigger {
                InvalidationTrigger::DirectoryChange(watched_dir) => {
                    if old_context.cwd != new_context.cwd && 
                       (new_context.cwd.starts_with(watched_dir) || old_context.cwd.starts_with(watched_dir)) {
                        total_invalidated += self.invalidate_pattern(&rule.pattern);
                    }
                }
                InvalidationTrigger::CommandPattern(pattern) => {
                    if let Some(last_cmd) = new_context.history.last() {
                        if last_cmd.contains(pattern) {
                            total_invalidated += self.invalidate_pattern(&rule.pattern);
                        }
                    }
                }
                InvalidationTrigger::ContextChange(context_type) => {
                    match context_type.as_str() {
                        "cwd" => {
                            if old_context.cwd != new_context.cwd {
                                // Only invalidate if directory change is significant
                                if !is_subdirectory_change(&old_context.cwd, &new_context.cwd) {
                                    total_invalidated += self.invalidate_directory_specific_cache(&old_context.cwd);
                                }
                            }
                        }
                        _ => {}
                    }
                }
                InvalidationTrigger::TimeElapsed(_duration) => {
                    // Time-based invalidation handled by cleanup_expired
                }
            }
        }
        
        if total_invalidated > 0 {
            let mut stats = self.stats.write().unwrap();
            stats.invalidations += total_invalidated as u64;
        }
        
        total_invalidated
    }
    
    /// Invalidate cache entries specific to a directory
    pub fn invalidate_directory_specific_cache(&self, dir: &PathBuf) -> usize {
        let mut cache = self.cache.write().unwrap();
        let mut stats = self.stats.write().unwrap();
        
        let dir_str = dir.to_string_lossy();
        let mut removed_count = 0;
        
        let keys_to_remove: Vec<u64> = cache
            .iter()
            .filter_map(|(key, _entry)| {
                // Check if this cache entry was generated for the specific directory
                // This is a simplified check - in practice, you'd store directory info in cache entry
                if self.is_cache_entry_for_directory(*key, &dir_str) {
                    Some(*key)
                } else {
                    None
                }
            })
            .collect();
        
        for key in keys_to_remove {
            cache.pop(&key);
            removed_count += 1;
        }
        
        stats.size = cache.len();
        
        if removed_count > 0 {
            info!("Invalidated {} directory-specific cache entries for: {}", removed_count, dir_str);
        }
        
        removed_count
    }
    
    /// Check if cache entry is for specific directory (simplified implementation)
    fn is_cache_entry_for_directory(&self, _key: u64, _dir: &str) -> bool {
        // In a full implementation, you'd store directory context in cache entries
        // For now, this is a placeholder that could be enhanced with metadata
        false
    }
    

    

    

}

/// Check if an environment variable is relevant for caching
fn is_relevant_env_var(key: &str) -> bool {
    matches!(
        key,
        "PWD" | "OLDPWD" | "USER" | "HOME" | "SHELL" | "TERM" | "LANG" | "PATH"
    )
}

/// Check if an environment variable is contextually relevant for a specific command prefix
fn is_contextually_relevant_env_var(key: &str, prefix: &str) -> bool {
    // Always include basic environment variables
    if is_relevant_env_var(key) {
        return true;
    }
    
    // Include context-specific variables based on command prefix
    match prefix {
        p if p.starts_with("git") => {
            matches!(key, "GIT_AUTHOR_NAME" | "GIT_AUTHOR_EMAIL" | "GIT_COMMITTER_NAME" | "GIT_COMMITTER_EMAIL")
        }
        p if p.starts_with("npm") || p.starts_with("yarn") => {
            matches!(key, "NODE_ENV" | "NPM_CONFIG_REGISTRY" | "YARN_REGISTRY")
        }
        p if p.starts_with("docker") => {
            matches!(key, "DOCKER_HOST" | "DOCKER_CONTEXT")
        }
        p if p.starts_with("python") || p.starts_with("pip") => {
            matches!(key, "PYTHONPATH" | "VIRTUAL_ENV" | "CONDA_DEFAULT_ENV")
        }
        _ => false,
    }
}

/// Normalize path for consistent hashing
fn normalize_path(path: &str) -> String {
    // Remove trailing slashes and resolve relative components
    let path_buf = PathBuf::from(path);
    path_buf.to_string_lossy().trim_end_matches('/').to_string()
}

/// Extract relevant command history based on current prefix
fn extract_relevant_history<'a>(prefix: &str, history: &'a [String]) -> Vec<&'a String> {
    let mut relevant = Vec::new();
    let prefix_cmd = prefix.split_whitespace().next().unwrap_or("");
    
    // Take last few commands, prioritizing similar commands
    for cmd in history.iter().rev().take(10) {
        let cmd_name = cmd.split_whitespace().next().unwrap_or("");
        
        // Include commands with same base command
        if cmd_name == prefix_cmd {
            relevant.push(cmd);
        }
        // Include recent commands for context (limited)
        else if relevant.len() < 3 {
            relevant.push(cmd);
        }
        
        if relevant.len() >= 5 {
            break;
        }
    }
    
    relevant.reverse(); // Restore chronological order
    relevant
}

/// Check if directory change is just a subdirectory navigation
fn is_subdirectory_change(old_dir: &PathBuf, new_dir: &PathBuf) -> bool {
    // Check if one directory is a parent/child of the other
    new_dir.starts_with(old_dir) || old_dir.starts_with(new_dir)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;
    use std::time::Duration;
    use crate::types::{CommandContext, GitStatus};

    #[test]
    fn test_cache_manager_creation() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        let stats = cache.get_stats();
        
        assert_eq!(stats.hits, 0);
        assert_eq!(stats.misses, 0);
        assert_eq!(stats.size, 0);
    }

    #[test]
    fn test_cache_put_and_get() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        let key = 12345u64;
        let suggestion = "git commit -m 'test'".to_string();
        
        // Test cache miss
        assert!(cache.get(key).is_none());
        
        // Put suggestion in cache
        cache.put(key, suggestion.clone(), 0.8);
        
        // Test cache hit
        assert_eq!(cache.get(key), Some(suggestion));
        
        let stats = cache.get_stats();
        assert_eq!(stats.hits, 1);
        assert_eq!(stats.misses, 1);
        assert_eq!(stats.size, 1);
    }

    #[test]
    fn test_cache_expiration() {
        let cache = CacheManager::new(100, Duration::from_millis(10));
        let key = 12345u64;
        let suggestion = "git status".to_string();
        
        cache.put(key, suggestion.clone(), 0.8);
        
        // Should be available immediately
        assert_eq!(cache.get(key), Some(suggestion));
        
        // Wait for expiration
        std::thread::sleep(Duration::from_millis(20));
        
        // Should be expired now
        assert!(cache.get(key).is_none());
    }

    #[test]
    fn test_cache_invalidation_pattern() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        
        cache.put(1, "git status".to_string(), 0.8);
        cache.put(2, "git commit".to_string(), 0.8);
        cache.put(3, "npm install".to_string(), 0.8);
        
        // Invalidate git-related entries
        let invalidated = cache.invalidate_pattern("git");
        assert_eq!(invalidated, 2);
        
        // Only npm entry should remain
        assert!(cache.get(1).is_none());
        assert!(cache.get(2).is_none());
        assert_eq!(cache.get(3), Some("npm install".to_string()));
    }

    #[test]
    fn test_cache_cleanup_expired() {
        let cache = CacheManager::new(100, Duration::from_millis(10));
        
        cache.put(1, "suggestion1".to_string(), 0.8);
        cache.put(2, "suggestion2".to_string(), 0.8);
        
        // Wait for expiration
        std::thread::sleep(Duration::from_millis(20));
        
        // Add a fresh entry
        cache.put(3, "suggestion3".to_string(), 0.8);
        
        // Cleanup should remove 2 expired entries
        let cleaned = cache.cleanup_expired();
        assert_eq!(cleaned, 2);
        
        // Only fresh entry should remain
        assert!(cache.get(1).is_none());
        assert!(cache.get(2).is_none());
        assert_eq!(cache.get(3), Some("suggestion3".to_string()));
    }

    #[test]
    fn test_generate_key() {
        let mut env_vars = HashMap::new();
        env_vars.insert("PWD".to_string(), "/home/user".to_string());
        env_vars.insert("USER".to_string(), "testuser".to_string());
        
        let history = vec!["git status".to_string(), "ls -la".to_string()];
        
        let key1 = CacheManager::generate_key("git commit", "/home/user", &history, &env_vars);
        let key2 = CacheManager::generate_key("git commit", "/home/user", &history, &env_vars);
        let key3 = CacheManager::generate_key("git status", "/home/user", &history, &env_vars);
        
        // Same inputs should generate same key
        assert_eq!(key1, key2);
        
        // Different inputs should generate different keys
        assert_ne!(key1, key3);
    }

    #[test]
    fn test_generate_context_key() {
        let mut env_vars = HashMap::new();
        env_vars.insert("PWD".to_string(), "/home/user/project".to_string());
        
        let history = vec!["git status".to_string(), "git add .".to_string()];
        
        let git_status = GitStatus {
            branch: Some("main".to_string()),
            has_changes: true,
            has_staged: false,
        };
        
        let key1 = CacheManager::generate_context_key(
            "git commit",
            "/home/user/project",
            &history,
            &env_vars,
            Some(&git_status)
        );
        
        let key2 = CacheManager::generate_context_key(
            "git commit",
            "/home/user/project",
            &history,
            &env_vars,
            Some(&git_status)
        );
        
        // Same context should generate same key
        assert_eq!(key1, key2);
        
        // Different git status should generate different key
        let git_status_different = GitStatus {
            branch: Some("feature".to_string()),
            has_changes: true,
            has_staged: false,
        };
        
        let key3 = CacheManager::generate_context_key(
            "git commit",
            "/home/user/project",
            &history,
            &env_vars,
            Some(&git_status_different)
        );
        
        assert_ne!(key1, key3);
    }

    #[test]
    fn test_is_relevant_env_var() {
        assert!(is_relevant_env_var("PWD"));
        assert!(is_relevant_env_var("USER"));
        assert!(is_relevant_env_var("HOME"));
        assert!(!is_relevant_env_var("RANDOM_VAR"));
        assert!(!is_relevant_env_var("SECRET_KEY"));
    }

    #[test]
    fn test_is_contextually_relevant_env_var() {
        // Git context
        assert!(is_contextually_relevant_env_var("GIT_AUTHOR_NAME", "git commit"));
        assert!(!is_contextually_relevant_env_var("NODE_ENV", "git commit"));
        
        // Node context
        assert!(is_contextually_relevant_env_var("NODE_ENV", "npm install"));
        assert!(!is_contextually_relevant_env_var("GIT_AUTHOR_NAME", "npm install"));
        
        // Docker context
        assert!(is_contextually_relevant_env_var("DOCKER_HOST", "docker run"));
        assert!(!is_contextually_relevant_env_var("NODE_ENV", "docker run"));
        
        // Basic vars should always be relevant
        assert!(is_contextually_relevant_env_var("PWD", "any command"));
    }

    #[test]
    fn test_normalize_path() {
        assert_eq!(normalize_path("/home/user/"), "/home/user");
        assert_eq!(normalize_path("/home/user"), "/home/user");
        assert_eq!(normalize_path("./relative"), "./relative");
    }

    #[test]
    fn test_extract_relevant_history() {
        let history = vec![
            "ls -la".to_string(),
            "git status".to_string(),
            "git add .".to_string(),
            "npm install".to_string(),
            "git commit -m 'test'".to_string(),
        ];
        
        let relevant = extract_relevant_history("git push", &history);
        
        // Should prioritize git commands for git prefix
        assert!(relevant.iter().any(|cmd| cmd.contains("git")));
        assert!(relevant.len() <= 5);
    }

    #[test]
    fn test_is_subdirectory_change() {
        let parent = PathBuf::from("/home/user");
        let child = PathBuf::from("/home/user/project");
        let sibling = PathBuf::from("/home/other");
        
        assert!(is_subdirectory_change(&parent, &child));
        assert!(is_subdirectory_change(&child, &parent));
        assert!(!is_subdirectory_change(&parent, &sibling));
    }

    #[test]
    fn test_cache_stats_tracking() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        
        // Test misses
        cache.get(1);
        cache.get(2);
        
        // Test hits
        cache.put(1, "test".to_string(), 0.8);
        cache.get(1);
        
        let stats = cache.get_stats();
        assert_eq!(stats.misses, 2);
        assert_eq!(stats.hits, 1);
        assert_eq!(stats.size, 1);
    }

    #[test]
    fn test_cache_clear() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        
        cache.put(1, "test1".to_string(), 0.8);
        cache.put(2, "test2".to_string(), 0.8);
        
        assert_eq!(cache.get_stats().size, 2);
        
        cache.clear();
        
        assert_eq!(cache.get_stats().size, 0);
        assert!(cache.get(1).is_none());
        assert!(cache.get(2).is_none());
    }

    #[test]
    fn test_invalidation_rules() {
        let cache = CacheManager::new(100, Duration::from_secs(3600));
        
        // Add a custom invalidation rule
        let rule = InvalidationRule {
            trigger: InvalidationTrigger::CommandPattern("test".to_string()),
            pattern: "test".to_string(),
            description: "Test rule".to_string(),
        };
        
        cache.add_invalidation_rule(rule);
        
        // Add some cache entries
        cache.put(1, "test command".to_string(), 0.8);
        cache.put(2, "other command".to_string(), 0.8);
        
        // Invalidate based on pattern
        let invalidated = cache.invalidate_pattern("test");
        assert_eq!(invalidated, 1);
        
        assert!(cache.get(1).is_none());
        assert_eq!(cache.get(2), Some("other command".to_string()));
    }
}
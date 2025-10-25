# Developer Guide

This guide covers development setup, architecture, and extending the AI Strategy Module.

## Development Setup

### Prerequisites

- **Rust**: 1.70+ with cargo
- **Development Tools**: git, make, jq, nc
- **Testing Tools**: bats (for shell script testing)
- **Documentation**: mdbook (optional, for docs)

### Environment Setup

```bash
# Clone repository
git clone https://github.com/your-repo/ai-zsh-autosuggestions.git
cd ai-zsh-autosuggestions

# Install Rust dependencies
cargo build

# Install development dependencies
cargo install cargo-watch cargo-audit cargo-tarpaulin

# Install shell testing framework
git clone https://github.com/bats-core/bats-core.git
cd bats-core
sudo ./install.sh /usr/local
cd ..

# Install pre-commit hooks (optional)
pip install pre-commit
pre-commit install
```

### Development Workflow

```bash
# Start development daemon with auto-reload
cargo watch -x 'run -- --debug --socket /tmp/zsh-ai-daemon-dev.sock'

# Run tests continuously
cargo watch -x test

# Run shell tests
./tests/run_tests.sh

# Format code
cargo fmt

# Check for issues
cargo clippy

# Security audit
cargo audit
```

## Architecture Overview

### System Components

```
┌─────────────────┐    ┌──────────────────┐    ┌─────────────────┐
│   ZSH Shell     │    │   Rust Daemon    │    │   OpenAI API    │
│                 │    │                  │    │                 │
│ ┌─────────────┐ │    │ ┌──────────────┐ │    │                 │
│ │ AI Strategy │◄┼────┼►│ IPC Server   │ │    │                 │
│ │ Module      │ │    │ │              │ │    │                 │
│ └─────────────┘ │    │ └──────────────┘ │    │                 │
│                 │    │ ┌──────────────┐ │    │                 │
│ ┌─────────────┐ │    │ │ Cache        │ │    │                 │
│ │ Context     │ │    │ │ Manager      │ │    │                 │
│ │ Collector   │ │    │ └──────────────┘ │    │                 │
│ └─────────────┘ │    │ ┌──────────────┐ │    │                 │
│                 │    │ │ API Client   │◄┼────┼►                │
│                 │    │ └──────────────┘ │    │                 │
└─────────────────┘    └──────────────────┘    └─────────────────┘
```

### Data Flow

1. **User Input**: User types command prefix in shell
2. **Context Collection**: Shell collects context (history, directory, etc.)
3. **IPC Request**: Shell sends request to daemon via Unix socket
4. **Cache Check**: Daemon checks local cache for matching prediction
5. **API Request**: If cache miss, daemon queries OpenAI API
6. **Response Processing**: Daemon processes and caches response
7. **Suggestion Display**: Shell displays suggestion to user

### Module Structure

```
src/
├── main.rs          # Daemon entry point and server loop
├── lib.rs           # Library exports and module declarations
├── types.rs         # Data structures and type definitions
├── config.rs        # Configuration management
├── api.rs           # OpenAI API client with error handling
├── cache.rs         # Caching system with LRU and TTL
├── ipc.rs           # Unix socket IPC server
└── privacy.rs       # Privacy filtering and security
```

## Core Components

### 1. Type System (`types.rs`)

#### Key Types

```rust
// Request/Response types for IPC
pub enum DaemonRequest {
    GetSuggestion { id: String, context: CommandContext },
    InvalidateCache { id: String, pattern: String },
    GetStats { id: String },
    // ... other request types
}

pub enum DaemonResponse {
    Suggestion { id: String, suggestion: String, confidence: f32, cached: bool },
    Error { id: String, message: String },
    // ... other response types
}

// Context information
pub struct CommandContext {
    pub prefix: String,
    pub cwd: PathBuf,
    pub history: Vec<String>,
    pub env_vars: HashMap<String, String>,
    pub git_status: Option<GitStatus>,
    pub timestamp: SystemTime,
}
```

#### Adding New Types

```rust
// 1. Define the type
#[derive(Serialize, Deserialize, Debug, Clone)]
pub struct NewFeatureContext {
    pub feature_data: String,
    pub metadata: HashMap<String, String>,
}

// 2. Add to CommandContext if needed
pub struct CommandContext {
    // ... existing fields
    pub new_feature: Option<NewFeatureContext>,
}

// 3. Update request/response enums if needed
pub enum DaemonRequest {
    // ... existing variants
    NewFeatureRequest { id: String, data: NewFeatureContext },
}
```

### 2. Configuration System (`config.rs`)

#### Configuration Structure

```rust
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Config {
    pub version: String,
    pub openai: OpenAIConfig,
    pub cache: CacheConfig,
    pub ipc: IpcConfig,
    pub privacy: PrivacyConfig,
    pub runtime: RuntimeConfig,
}
```

#### Adding Configuration Options

```rust
// 1. Add to appropriate config section
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct OpenAIConfig {
    // ... existing fields
    pub new_option: String,
    pub new_numeric_option: u32,
}

// 2. Add validation in Config::validate()
fn validate(&self) -> Result<(), DaemonError> {
    // ... existing validation

    if self.openai.new_numeric_option == 0 {
        return Err(DaemonError::ConfigError(
            "new_numeric_option must be greater than 0".to_string()
        ));
    }

    Ok(())
}

// 3. Add environment variable loading in load_from_env()
fn load_from_env(&mut self) -> Result<(), DaemonError> {
    // ... existing env loading

    if let Ok(new_option) = std::env::var("NEW_OPTION") {
        self.openai.new_option = new_option;
    }

    Ok(())
}
```

### 3. API Client (`api.rs`)

#### Core Structure

```rust
pub struct OpenAIClient {
    client: Client,
    api_key: String,
    // ... configuration fields
    circuit_breaker: Arc<RwLock<CircuitBreaker>>,
    resource_monitor: Arc<ResourceMonitor>,
    performance_optimizer: Arc<PerformanceOptimizer>,
}
```

#### Adding New API Features

```rust
impl OpenAIClient {
    // Add new API method
    pub async fn new_api_feature(&self, input: &str) -> Result<String, DaemonError> {
        // Check circuit breaker
        if !self.should_allow_request().await {
            return Err(DaemonError::ApiError("Circuit breaker open".to_string()));
        }

        // Build request
        let request = NewApiRequest {
            model: self.model.clone(),
            input: input.to_string(),
            // ... other fields
        };

        // Make request with retry logic
        self.execute_with_retry(request).await
    }

    // Helper method for retry logic
    async fn execute_with_retry<T>(&self, request: T) -> Result<String, DaemonError>
    where
        T: Serialize,
    {
        // Implementation with exponential backoff
        // ... retry logic
    }
}
```

### 4. Cache System (`cache.rs`)

#### Cache Architecture

```rust
pub struct CacheManager {
    cache: Arc<RwLock<LruCache<u64, CacheEntry>>>,
    stats: Arc<RwLock<CacheStats>>,
    invalidation_rules: Arc<RwLock<Vec<InvalidationRule>>>,
    // ... other fields
}
```

#### Adding Cache Features

```rust
impl CacheManager {
    // Add new cache operation
    pub fn advanced_get(&self, key: u64, context: &CommandContext) -> Option<String> {
        // Custom logic for context-aware retrieval
        let mut cache = self.cache.write().unwrap();

        if let Some(entry) = cache.get(&key) {
            // Check if entry is contextually valid
            if self.is_contextually_valid(entry, context) {
                return Some(entry.suggestion.clone());
            }
        }

        None
    }

    // Helper method
    fn is_contextually_valid(&self, entry: &CacheEntry, context: &CommandContext) -> bool {
        // Custom validation logic
        true
    }
}
```

### 5. IPC System (`ipc.rs`)

#### Server Structure

```rust
pub struct IpcServer {
    listener: UnixListener,
    socket_path: PathBuf,
    connection_count: Arc<AtomicUsize>,
    max_connections: usize,
    connection_timeout: Duration,
}
```

#### Adding IPC Features

```rust
// Add new request handler
pub async fn handle_request(&self, request: DaemonRequest) -> Result<DaemonResponse, DaemonError> {
    match request {
        // ... existing handlers

        DaemonRequest::NewFeatureRequest { id, data } => {
            // Handle new feature
            let result = self.process_new_feature(data).await?;
            Ok(DaemonResponse::NewFeatureResponse { id, result })
        }
    }
}

async fn process_new_feature(&self, data: NewFeatureContext) -> Result<String, DaemonError> {
    // Implementation
    Ok("result".to_string())
}
```

## Shell Integration Development

### Strategy Module Structure

```bash
# Main strategy function
_zsh_autosuggest_strategy_ai() {
    # Core suggestion logic
}

# Context collection
_zsh_ai_build_context() {
    # Gather shell context
}

# IPC communication
_zsh_ai_send_request() {
    # Communicate with daemon
}

# Error handling
_zsh_ai_handle_ai_failure() {
    # Handle failures gracefully
}
```

### Adding Shell Features

```bash
# Add new context collector
_zsh_ai_collect_new_context() {
    local new_data=""

    # Collect new type of context
    if [[ -f ".special-file" ]]; then
        new_data=$(cat .special-file)
    fi

    echo "$new_data"
}

# Integrate into main context builder
_zsh_ai_build_context() {
    # ... existing context collection

    # Add new context
    local new_context
    new_context=$(_zsh_ai_collect_new_context)

    # Include in JSON
    local context_json=$(cat <<EOF
{
    "prefix": $(printf '%s' "$prefix" | jq -R .),
    "cwd": $(printf '%s' "$cwd" | jq -R .),
    "new_context": $(printf '%s' "$new_context" | jq -R .),
    ...
}
EOF
)

    echo "$context_json"
}
```

## Testing

### Rust Tests

```rust
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_new_feature() {
        let client = create_test_client();
        let result = client.new_feature("test input");
        assert!(result.is_ok());
    }

    #[tokio::test]
    async fn test_async_feature() {
        let client = create_test_client();
        let result = client.async_feature("test").await;
        assert!(result.is_ok());
    }

    fn create_test_client() -> OpenAIClient {
        OpenAIClient::new(
            "test-key".to_string(),
            "https://api.openai.com/v1".to_string(),
            "gpt-3.5-turbo".to_string(),
            100,
            0.7,
            Duration::from_secs(30),
            5,
        ).unwrap()
    }
}
```

### Shell Tests

```bash
#!/usr/bin/env bats

# Test file: tests/test_new_feature.bats

@test "new feature works correctly" {
    # Setup
    source zsh-ai-strategy.zsh

    # Test
    result=$(_zsh_ai_new_feature "test input")

    # Assert
    [ "$result" = "expected output" ]
}

@test "new feature handles errors" {
    # Setup error condition
    export ZSH_AI_TEST_ERROR=true
    source zsh-ai-strategy.zsh

    # Test
    run _zsh_ai_new_feature "invalid input"

    # Assert
    [ "$status" -eq 1 ]
}
```

### Integration Tests

```bash
#!/usr/bin/env bats

# Test file: tests/integration/test_end_to_end.bats

setup() {
    # Start test daemon
    cargo build --release
    ./target/release/zsh-ai-daemon --socket /tmp/test-daemon.sock &
    DAEMON_PID=$!
    sleep 1
}

teardown() {
    # Clean up
    kill $DAEMON_PID 2>/dev/null || true
    rm -f /tmp/test-daemon.sock
}

@test "end-to-end suggestion flow" {
    # Setup shell environment
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/test-daemon.sock"
    source zsh-ai-strategy.zsh

    # Test suggestion
    result=$(_zsh_autosuggest_strategy_ai "git")

    # Verify result
    [ -n "$result" ]
    [[ "$result" == "git"* ]]
}
```

## Performance Optimization

### Profiling

```bash
# Profile daemon performance
cargo build --release
perf record --call-graph=dwarf ./target/release/zsh-ai-daemon
perf report

# Memory profiling
valgrind --tool=massif ./target/release/zsh-ai-daemon
ms_print massif.out.*

# Benchmark specific functions
cargo bench
```

### Optimization Techniques

#### 1. Reduce Allocations

```rust
// Before: Creates new strings
fn inefficient_function(input: &str) -> String {
    let mut result = String::new();
    for char in input.chars() {
        result.push(char.to_uppercase().next().unwrap());
    }
    result
}

// After: Reuse buffers
fn efficient_function(input: &str, buffer: &mut String) {
    buffer.clear();
    for char in input.chars() {
        buffer.push(char.to_uppercase().next().unwrap());
    }
}
```

#### 2. Optimize Cache Access

```rust
// Use read locks when possible
pub fn get_cached(&self, key: u64) -> Option<String> {
    // Try read lock first
    if let Ok(cache) = self.cache.try_read() {
        if let Some(entry) = cache.peek(&key) {
            if !self.is_expired(entry) {
                return Some(entry.suggestion.clone());
            }
        }
    }

    // Fall back to write lock for cleanup
    let mut cache = self.cache.write().unwrap();
    // ... cleanup logic
}
```

#### 3. Batch Operations

```rust
// Batch multiple operations
pub fn batch_invalidate(&self, patterns: &[String]) -> usize {
    let mut cache = self.cache.write().unwrap();
    let mut removed = 0;

    // Collect keys to remove
    let keys_to_remove: Vec<u64> = cache
        .iter()
        .filter_map(|(key, entry)| {
            for pattern in patterns {
                if entry.suggestion.contains(pattern) {
                    return Some(*key);
                }
            }
            None
        })
        .collect();

    // Remove in batch
    for key in keys_to_remove {
        cache.pop(&key);
        removed += 1;
    }

    removed
}
```

## Debugging

### Logging

```rust
use tracing::{debug, info, warn, error, instrument};

#[instrument(skip(self))]
pub async fn complex_operation(&self, input: &str) -> Result<String, DaemonError> {
    debug!("Starting complex operation with input: {}", input);

    let result = self.internal_operation(input).await;

    match &result {
        Ok(output) => info!("Operation completed successfully: {}", output),
        Err(e) => error!("Operation failed: {}", e),
    }

    result
}
```

### Debug Builds

```bash
# Build with debug symbols
cargo build

# Run with debug logging
RUST_LOG=debug ./target/debug/zsh-ai-daemon

# Use debugger
rust-gdb ./target/debug/zsh-ai-daemon
```

### Shell Debugging

```bash
# Enable shell debugging
set -x  # Enable command tracing
set +x  # Disable command tracing

# Debug specific functions
_zsh_ai_debug_function() {
    echo "Debug: $FUNCNAME called with args: $@" >&2
    # ... function implementation
}
```

## Contributing Guidelines

### Code Style

#### Rust

- Follow `rustfmt` formatting
- Use `clippy` for linting
- Document public APIs
- Write tests for new features

#### Shell

- Use 4-space indentation
- Quote variables: `"$variable"`
- Use `[[ ]]` for conditionals
- Add error handling

### Commit Messages

```
type(scope): description

- feat: new feature
- fix: bug fix
- docs: documentation
- style: formatting
- refactor: code restructuring
- test: adding tests
- chore: maintenance

Examples:
feat(api): add streaming response support
fix(cache): resolve memory leak in cleanup
docs(readme): update installation instructions
```

### Pull Request Process

1. **Fork and Branch**: Create feature branch from main
2. **Implement**: Add feature with tests
3. **Test**: Run full test suite
4. **Document**: Update relevant documentation
5. **Review**: Submit PR with clear description

### Release Process

1. **Version Bump**: Update version in Cargo.toml
2. **Changelog**: Update CHANGELOG.md
3. **Tag**: Create git tag with version
4. **Build**: Create release binaries
5. **Publish**: Publish to package managers

## Architecture Decisions

### Why Rust for the Daemon?

- **Performance**: Low latency for real-time suggestions
- **Memory Safety**: Prevents crashes and security issues
- **Concurrency**: Excellent async support for API calls
- **Ecosystem**: Rich libraries for HTTP, JSON, caching

### Why Unix Sockets for IPC?

- **Performance**: Faster than TCP for local communication
- **Security**: File system permissions control access
- **Reliability**: Built-in connection management
- **Simplicity**: Easy to implement and debug

### Why LRU Cache?

- **Predictable Memory**: Bounded memory usage
- **Good Performance**: O(1) operations
- **Adaptive**: Automatically evicts old entries
- **Simple**: Easy to understand and maintain

## Future Enhancements

### Planned Features

1. **Plugin System**: Support for custom suggestion providers
2. **Machine Learning**: Local model support
3. **Collaboration**: Shared suggestions across teams
4. **Analytics**: Usage analytics and optimization
5. **Mobile**: Support for mobile terminals

### Extension Points

1. **Custom Strategies**: Add new suggestion strategies
2. **Context Providers**: Add new context sources
3. **Cache Backends**: Support different storage backends
4. **API Providers**: Support other AI providers
5. **Output Formatters**: Custom suggestion formatting

### API Stability

- **Public APIs**: Marked with stability guarantees
- **Internal APIs**: May change between versions
- **Configuration**: Backward compatibility maintained
- **IPC Protocol**: Versioned for compatibility

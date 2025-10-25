# AI Strategy Module Design Document

## Overview

The AI Strategy Module extends zsh-autosuggestions with multi-provider AI-powered command prediction capabilities. The design follows a modular architecture with a high-performance Rust daemon handling API communication and caching for multiple AI providers (OpenAI, Ollama, Anthropic Claude, Google Gemini), while maintaining seamless integration with the existing plugin ecosystem.

## Architecture

### High-Level Architecture

```mermaid
graph TB
    A[ZSH Shell] --> B[zsh-autosuggestions Plugin]
    B --> C[AI Strategy Module]
    C --> D[Prediction Engine]
    C --> E[Cache Manager]
    C --> F[Context Collector]
    D --> G[Rust Daemon]
    G --> H[Provider Manager]
    H --> M[OpenAI Provider]
    H --> N[Ollama Provider]
    H --> O[Anthropic Provider]
    H --> P[Gemini Provider]
    G --> I[Local Cache Store]
    E --> I

    subgraph "Existing Plugin"
        B
        J[History Strategy]
        K[Completion Strategy]
        L[Match Previous Strategy]
    end

    subgraph "AI Enhancement"
        C
        D
        E
        F
        G
        H
        I
    end
```

### Component Interaction Flow

```mermaid
sequenceDiagram
    participant U as User
    participant Z as ZSH Shell
    participant A as AI Strategy Module
    participant P as Prediction Engine
    participant C as Cache Manager
    participant R as Rust Daemon
    participant PM as Provider Manager
    participant AI as AI Provider

    U->>Z: Types command prefix
    Z->>A: Request suggestion
    A->>P: Evaluate context
    P->>C: Check cache
    alt Cache Hit
        C-->>A: Return cached suggestion
    else Cache Miss
        P->>R: Request AI prediction
        R->>PM: Route to provider
        PM->>AI: Stream API request
        AI-->>PM: Stream response tokens
        PM-->>R: Forward response
        R-->>A: Stream suggestion parts
        R->>C: Cache final result
    end
    A-->>Z: Return suggestion
    Z-->>U: Display suggestion
```

## Components and Interfaces

### AI Strategy Module (Shell Script)

**Purpose**: Main integration point with zsh-autosuggestions plugin

**Key Functions**:

- `_zsh_autosuggest_strategy_ai()`: Main strategy function following plugin conventions
- `_zsh_autosuggest_ai_setup()`: Initialize AI strategy and daemon connection
- `_zsh_autosuggest_ai_cleanup()`: Cleanup resources on shell exit

**Configuration Variables**:

```bash
ZSH_AUTOSUGGEST_AI_ENABLED=true
ZSH_AUTOSUGGEST_AI_PRIORITY=1
ZSH_AUTOSUGGEST_AI_CACHE_TTL=3600
ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/zsh-ai-daemon.sock"
ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=10
ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="openai"
ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="ollama,anthropic"
ZSH_AUTOSUGGEST_AI_LOCAL_ONLY=false
```

### Prediction Engine (Shell Script)

**Purpose**: Orchestrates AI prediction requests and caching decisions

**Key Functions**:

- `_ai_should_request_prediction()`: Determines if new API call is needed
- `_ai_build_context()`: Collects relevant context for API request
- `_ai_format_suggestion()`: Formats AI response for display

**Decision Logic**:

- Check cache first based on context hash
- Evaluate if partial input has changed significantly
- Consider time since last request
- Fall back to existing strategies on errors

### Context Collector (Shell Script)

**Purpose**: Gathers relevant shell context for AI predictions

**Context Elements**:

- Current working directory
- Last N commands from history
- Current command prefix
- Environment variables (filtered for privacy)
- Git repository status (if applicable)

**Privacy Controls**:

- Configurable context inclusion/exclusion rules
- Sensitive environment variable filtering
- Optional command history sanitization

### Rust Daemon

**Purpose**: High-performance API communication and caching backend

**Core Modules**:

#### Provider Manager Module

```rust
pub struct ProviderManager {
    providers: HashMap<String, Box<dyn AIProvider>>,
    primary_provider: String,
    fallback_providers: Vec<String>,
    health_checker: ProviderHealthChecker,
}

impl ProviderManager {
    pub async fn get_suggestion(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    pub async fn stream_suggestion(&self, request: CompletionRequest) -> Result<CompletionStream>;
    pub fn get_available_providers(&self) -> Vec<String>;
    pub async fn check_provider_health(&self, provider: &str) -> ProviderHealth;
}
```

#### AI Provider Trait

```rust
#[async_trait]
pub trait AIProvider: Send + Sync {
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    async fn stream_complete(&self, request: CompletionRequest) -> Result<CompletionStream>;
    fn provider_name(&self) -> &str;
    fn supports_streaming(&self) -> bool;
    async fn health_check(&self) -> Result<ProviderHealth>;
    fn format_request(&self, context: &CommandContext) -> CompletionRequest;
}
```

#### OpenAI Provider

```rust
pub struct OpenAIProvider {
    client: reqwest::Client,
    api_key: String,
    base_url: String,
    model: String,
}

impl AIProvider for OpenAIProvider {
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    async fn stream_complete(&self, request: CompletionRequest) -> Result<CompletionStream>;
    // ... other trait methods
}
```

#### Ollama Provider

```rust
pub struct OllamaProvider {
    client: reqwest::Client,
    base_url: String,
    model: String,
    is_local: bool,
}

impl AIProvider for OllamaProvider {
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    async fn stream_complete(&self, request: CompletionRequest) -> Result<CompletionStream>;
    // ... other trait methods
}
```

#### Anthropic Provider

```rust
pub struct AnthropicProvider {
    client: reqwest::Client,
    api_key: String,
    model: String,
}

impl AIProvider for AnthropicProvider {
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    async fn stream_complete(&self, request: CompletionRequest) -> Result<CompletionStream>;
    // ... other trait methods
}
```

#### Gemini Provider

```rust
pub struct GeminiProvider {
    client: reqwest::Client,
    api_key: String,
    model: String,
}

impl AIProvider for GeminiProvider {
    async fn complete(&self, request: CompletionRequest) -> Result<CompletionResponse>;
    async fn stream_complete(&self, request: CompletionRequest) -> Result<CompletionStream>;
    // ... other trait methods
}
```

#### Cache Module

```rust
pub struct CacheManager {
    store: Arc<RwLock<LruCache<String, CacheEntry>>>,
    config: CacheConfig,
}

pub struct CacheEntry {
    suggestion: String,
    timestamp: SystemTime,
    context_hash: u64,
    ttl: Duration,
}
```

#### IPC Module

```rust
pub struct DaemonServer {
    socket_path: PathBuf,
    cache: Arc<CacheManager>,
    provider_manager: Arc<ProviderManager>,
}

pub enum DaemonRequest {
    GetSuggestion { context: CommandContext, provider: Option<String> },
    InvalidateCache { pattern: String },
    GetStats,
    ListProviders,
    CheckProviderHealth { provider: String },
    SwitchProvider { provider: String },
}
```

### Inter-Process Communication

**Protocol**: Unix Domain Sockets with JSON messaging

**Message Format**:

```json
{
  "id": "request-uuid",
  "type": "get_suggestion",
  "provider": "openai",
  "context": {
    "prefix": "git checkout ",
    "cwd": "/home/user/project",
    "history": ["git status", "git add .", "git commit -m 'fix'"],
    "env": { "BRANCH": "main" }
  }
}
```

**Response Format**:

```json
{
  "id": "request-uuid",
  "type": "suggestion",
  "suggestion": "git checkout -b feature/new-feature",
  "confidence": 0.85,
  "cached": false,
  "streaming": true,
  "provider": "openai",
  "model": "gpt-3.5-turbo"
}
```

## Data Models

### Command Context

```rust
#[derive(Serialize, Deserialize, Clone)]
pub struct CommandContext {
    pub prefix: String,
    pub cwd: PathBuf,
    pub history: Vec<String>,
    pub env_vars: HashMap<String, String>,
    pub git_status: Option<GitStatus>,
    pub timestamp: SystemTime,
}
```

### Cache Entry

```rust
#[derive(Clone)]
pub struct CacheEntry {
    pub suggestion: String,
    pub confidence: f32,
    pub context_hash: u64,
    pub created_at: SystemTime,
    pub ttl: Duration,
    pub access_count: u32,
}
```

### Provider Configuration

```rust
#[derive(Serialize, Deserialize, Clone)]
pub struct ProviderConfig {
    pub openai: Option<OpenAIConfig>,
    pub ollama: Option<OllamaConfig>,
    pub anthropic: Option<AnthropicConfig>,
    pub gemini: Option<GeminiConfig>,
    pub primary_provider: String,
    pub fallback_providers: Vec<String>,
    pub local_only: bool,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct OpenAIConfig {
    pub api_key: String,
    pub base_url: String,
    pub model: String,
    pub max_tokens: u32,
    pub temperature: f32,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct OllamaConfig {
    pub base_url: String,
    pub model: String,
    pub is_local: bool,
    pub timeout: u64,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct AnthropicConfig {
    pub api_key: String,
    pub model: String,
    pub max_tokens: u32,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct GeminiConfig {
    pub api_key: String,
    pub model: String,
    pub max_tokens: u32,
}
```

### AI Request/Response

```rust
#[derive(Serialize)]
pub struct CompletionRequest {
    pub model: String,
    pub messages: Vec<ChatMessage>,
    pub max_tokens: u32,
    pub temperature: f32,
    pub stream: bool,
    pub provider: String,
}

#[derive(Deserialize)]
pub struct CompletionResponse {
    pub choices: Vec<Choice>,
    pub usage: Option<Usage>,
    pub provider: String,
    pub model: String,
}

#[derive(Clone)]
pub struct ProviderHealth {
    pub provider: String,
    pub status: HealthStatus,
    pub latency: Option<Duration>,
    pub last_check: SystemTime,
    pub error_message: Option<String>,
}

#[derive(Clone)]
pub enum HealthStatus {
    Healthy,
    Degraded,
    Unhealthy,
    Unknown,
}
```

## Error Handling

### Error Categories

1. **Network Errors**: API timeouts, connection failures
2. **Authentication Errors**: Invalid API keys, quota exceeded
3. **Cache Errors**: Disk space, permission issues
4. **IPC Errors**: Socket communication failures
5. **Context Errors**: Invalid shell state, missing data

### Error Recovery Strategies

```rust
pub enum ErrorRecovery {
    FallbackToCache,
    FallbackToExistingStrategies,
    RetryWithBackoff,
    DisableAITemporarily,
    LogAndContinue,
}
```

### Graceful Degradation

- API failures → Use cached suggestions or fall back to history
- Cache failures → Direct API calls with in-memory caching
- Daemon failures → Disable AI strategy, use existing strategies
- Context collection failures → Use minimal context or skip AI

## Testing Strategy

### Unit Tests

**Shell Script Tests** (using bats framework):

- Context collection accuracy
- Cache hit/miss logic
- Configuration parsing
- Error handling paths

**Rust Tests**:

- API client functionality with mock responses
- Cache operations and expiration
- IPC message serialization/deserialization
- Context hashing and comparison

### Integration Tests

**Daemon Integration**:

- Socket communication reliability
- Concurrent request handling
- Cache persistence across restarts
- Memory usage under load

**Plugin Integration**:

- Compatibility with existing zsh-autosuggestions
- Strategy priority handling
- Configuration override behavior
- Performance impact measurement

### End-to-End Tests

**User Workflow Tests**:

- Complete suggestion flow from keystroke to display
- Cache warming and utilization
- Fallback behavior during failures
- Multi-session cache sharing

**Performance Tests**:

- Response time benchmarks
- Memory usage profiling
- API rate limiting compliance
- Cache efficiency metrics

## Performance Considerations

### Optimization Strategies

1. **Aggressive Caching**: Context-aware cache keys with intelligent invalidation
2. **Request Batching**: Combine similar requests when possible
3. **Streaming Responses**: Display partial results immediately
4. **Background Prefetching**: Predict likely next commands
5. **Connection Pooling**: Reuse HTTP connections to OpenAI

### Resource Limits

- Maximum cache size: 100MB (configurable)
- Request timeout: 2 seconds
- Maximum concurrent requests: 5
- Cache TTL: 1 hour (configurable)
- History context limit: 10 commands (configurable)

## Security and Privacy

### Data Protection

- Local caching only (no cloud storage of commands)
- Configurable context filtering
- API key secure storage
- Optional command sanitization before API calls

### Privacy Controls

```bash
# Privacy configuration options
ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=false
ZSH_AUTOSUGGEST_AI_SHARE_ENV=false
ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true
ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*" "*secret*" "*token*")
ZSH_AUTOSUGGEST_AI_LOCAL_ONLY=true  # Only use local providers (Ollama)
```

### Multi-Provider Configuration

The system supports configuration through a TOML file with provider-specific sections:

```toml
[providers]
primary = "openai"
fallback = ["ollama", "anthropic"]
local_only = false

[providers.openai]
api_key = "sk-..."
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30

[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-haiku-20240307"
max_tokens = 100

[providers.gemini]
api_key = "AIza..."
model = "gemini-pro"
max_tokens = 100
```

## Installation and Configuration

### Installation Process

1. Install Rust daemon binary
2. Add AI strategy module to zsh-autosuggestions
3. Configure AI provider credentials (OpenAI, Anthropic, Gemini) or setup local Ollama
4. Start daemon service
5. Enable AI strategy in shell configuration
6. Test provider connectivity and fallback configuration

### Configuration Management

- Environment variable based configuration
- Runtime configuration updates via IPC
- Configuration validation and defaults
- Migration support for configuration changes

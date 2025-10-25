# Configuration Guide

This guide covers all configuration options for the AI Strategy Module, including performance tuning, privacy settings, and advanced features.

## Configuration Methods

The system supports multiple configuration methods with the following precedence (highest to lowest):

1. **Environment Variables** - Runtime configuration
2. **Configuration File** - Persistent settings
3. **Default Values** - Built-in defaults

## Configuration File

### Location

The configuration file is loaded from these locations (in order):

1. Path specified with `--config` flag
2. `~/.config/zsh-ai-daemon/config.toml`
3. `~/.config/zsh-ai-daemon.toml`
4. `./config.toml` (current directory)

### Format

The configuration uses TOML format:

```toml
# Configuration version for migration support
version = "1.0"

[openai]
api_key = "sk-your-api-key-here"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3
timeout_secs = 10
max_concurrent_requests = 5

[cache]
max_size_mb = 100
default_ttl_secs = 3600
cache_file = ""  # Empty for memory-only cache
persist = false

[ipc]
socket_path = "/tmp/zsh-ai-daemon.sock"
max_connections = 10
connection_timeout_secs = 30

[privacy]
share_history = true
share_env = false
sanitize_commands = true
exclude_patterns = ["*password*", "*secret*", "*token*", "*key*"]
max_history_size = 10

[runtime]
enabled = true
log_level = "info"
debug = false
monitor_performance = false
```

## Environment Variables

### OpenAI Configuration

| Variable             | Description               | Default                     | Example         |
| -------------------- | ------------------------- | --------------------------- | --------------- |
| `OPENAI_API_KEY`     | OpenAI API key (required) | -                           | `sk-abc123...`  |
| `OPENAI_BASE_URL`    | API base URL              | `https://api.openai.com/v1` | Custom endpoint |
| `OPENAI_MODEL`       | Model to use              | `gpt-3.5-turbo`             | `gpt-4`         |
| `OPENAI_MAX_TOKENS`  | Max tokens per request    | `100`                       | `150`           |
| `OPENAI_TEMPERATURE` | Response randomness       | `0.3`                       | `0.7`           |

### Daemon Configuration

| Variable                | Description          | Default                   | Example                |
| ----------------------- | -------------------- | ------------------------- | ---------------------- |
| `ZSH_AI_DAEMON_SOCKET`  | Unix socket path     | `/tmp/zsh-ai-daemon.sock` | `/var/run/zsh-ai.sock` |
| `ZSH_AI_CACHE_SIZE_MB`  | Cache size in MB     | `100`                     | `200`                  |
| `ZSH_AI_CACHE_TTL_SECS` | Cache TTL in seconds | `3600`                    | `7200`                 |
| `ZSH_AI_LOG_LEVEL`      | Logging level        | `info`                    | `debug`                |
| `ZSH_AI_DEBUG`          | Enable debug mode    | `false`                   | `true`                 |

### Privacy Configuration

| Variable                   | Description                 | Default | Example |
| -------------------------- | --------------------------- | ------- | ------- |
| `ZSH_AI_SHARE_HISTORY`     | Include command history     | `true`  | `false` |
| `ZSH_AI_SHARE_ENV`         | Include environment vars    | `false` | `true`  |
| `ZSH_AI_SANITIZE_COMMANDS` | Sanitize sensitive commands | `true`  | `false` |

## Shell Configuration

### Basic Settings

```bash
# Enable/disable AI suggestions
export ZSH_AUTOSUGGEST_AI_ENABLED=true

# Strategy priority (1 = highest)
export ZSH_AUTOSUGGEST_AI_PRIORITY=1

# Request timeout in seconds
export ZSH_AUTOSUGGEST_AI_TIMEOUT=2

# Minimum prefix length for AI suggestions
export ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2

# Maximum retry attempts
export ZSH_AUTOSUGGEST_AI_MAX_RETRIES=2
```

### Strategy Configuration

```bash
# Configure strategy list (AI first)
export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)

# Fallback strategies when AI fails
export ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES="history completion match_prev_cmd"

# Strategy positioning
export ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="first"  # first, last, before:history, after:completion

# Enable fallback on errors
export ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true

# Fallback timeout
export ZSH_AUTOSUGGEST_AI_FALLBACK_TIMEOUT=1

# Preserve existing strategies
export ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES=true
```

### Multi-Source Configuration

```bash
# Enable multi-source suggestions
export ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true

# Merge suggestions from multiple sources
export ZSH_AUTOSUGGEST_AI_MERGE_SUGGESTIONS=true

# Remove duplicate suggestions
export ZSH_AUTOSUGGEST_AI_DEDUPLICATE=true

# Source weights (source:weight format)
export ZSH_AUTOSUGGEST_AI_SOURCE_WEIGHTS="ai:1.0 history:0.8 completion:0.6 match_prev_cmd:0.4"

# Minimum confidence threshold
export ZSH_AUTOSUGGEST_AI_MIN_CONFIDENCE=0.3

# Maximum suggestions to consider
export ZSH_AUTOSUGGEST_AI_MAX_SUGGESTIONS=3

# Enable intelligent selection
export ZSH_AUTOSUGGEST_AI_INTELLIGENT_SELECTION=true
```

### Privacy and Security

```bash
# Context sharing
export ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=true
export ZSH_AUTOSUGGEST_AI_SHARE_ENV=false
export ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true

# Exclude patterns (array format)
export ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*" "*secret*" "*token*" "*key*" "*auth*" "*ssh*" "*gpg*")

# Filter sensitive file paths
export ZSH_AUTOSUGGEST_AI_FILTER_SENSITIVE_PATHS=true

# Redact credentials in context
export ZSH_AUTOSUGGEST_AI_REDACT_CREDENTIALS=true

# Maximum context size in bytes
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=1000

# History context size
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=10
```

## Performance Tuning

### Cache Optimization

```toml
[cache]
# Increase cache size for better hit ratio
max_size_mb = 200

# Longer TTL for stable suggestions
default_ttl_secs = 7200

# Enable persistent cache
persist = true
cache_file = "~/.cache/zsh-ai-daemon/cache.db"
```

### API Optimization

```toml
[openai]
# Increase concurrent requests for high usage
max_concurrent_requests = 10

# Reduce timeout for faster fallback
timeout_secs = 5

# Lower temperature for more consistent suggestions
temperature = 0.1

# Optimize token usage
max_tokens = 50
```

### Connection Optimization

```toml
[ipc]
# Increase connection limit for multiple shells
max_connections = 20

# Reduce timeout for faster error detection
connection_timeout_secs = 15
```

## Advanced Features

### Circuit Breaker Configuration

The circuit breaker is configured in the Rust code but can be influenced by:

```bash
# Reduce retries to fail faster
export ZSH_AUTOSUGGEST_AI_MAX_RETRIES=1

# Enable aggressive fallback
export ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
```

### Health Monitoring

```bash
# Health check interval (internal setting)
_ZSH_AI_HEALTH_CHECK_INTERVAL=60

# Maximum daemon restarts before giving up
_ZSH_AI_MAX_DAEMON_RESTARTS=5
```

### Debug Configuration

```bash
# Enable comprehensive debugging
export ZSH_AUTOSUGGEST_AI_DEBUG=true

# Show performance metrics
export ZSH_AI_MONITOR_PERFORMANCE=true

# Log all IPC communication
export ZSH_AI_DEBUG_IPC=true
```

## Configuration Validation

The system validates all configuration values:

### Numeric Ranges

- `max_tokens`: 1-4096
- `temperature`: 0.0-2.0
- `timeout_secs`: 1-60
- `max_concurrent_requests`: 1-20
- `max_size_mb`: 1-1024
- `default_ttl_secs`: 1-86400

### String Validation

- `api_key`: Must start with "sk-"
- `log_level`: Must be one of "error", "warn", "info", "debug", "trace"
- `socket_path`: Must be a valid file path

### Array Validation

- `exclude_patterns`: Must be valid glob patterns
- Strategy lists: Must reference existing strategy functions

## Runtime Configuration Updates

Some settings can be updated at runtime without restarting:

```bash
# Update via daemon IPC (if implemented)
echo '{"type":"UpdateConfig","id":"update1","updates":{"log_level":"debug"}}' | nc -U /tmp/zsh-ai-daemon.sock

# Update shell variables
export ZSH_AUTOSUGGEST_AI_TIMEOUT=5
```

## Configuration Migration

The system supports automatic configuration migration:

1. **Version Detection**: Checks `version` field in config
2. **Automatic Migration**: Updates config format if needed
3. **Backup Creation**: Saves original config as `.backup`
4. **Validation**: Ensures migrated config is valid

## Best Practices

### Performance

1. **Start Conservative**: Begin with default settings
2. **Monitor Usage**: Use `zsh_ai_status` to check performance
3. **Adjust Gradually**: Make incremental changes
4. **Test Changes**: Verify improvements with `zsh_ai_test`

### Security

1. **Limit Context**: Only share necessary information
2. **Use Patterns**: Configure exclude patterns for sensitive commands
3. **Regular Review**: Periodically review shared context
4. **Monitor Logs**: Check for sensitive data in logs

### Reliability

1. **Enable Fallback**: Always configure fallback strategies
2. **Set Timeouts**: Use reasonable timeout values
3. **Monitor Health**: Regular health checks
4. **Plan Recovery**: Test recovery procedures

## Example Configurations

### High Performance Setup

```toml
[openai]
max_concurrent_requests = 15
timeout_secs = 3
max_tokens = 75

[cache]
max_size_mb = 300
default_ttl_secs = 10800

[ipc]
max_connections = 25
```

### Privacy-Focused Setup

```toml
[privacy]
share_history = false
share_env = false
sanitize_commands = true
exclude_patterns = ["*", "sudo *", "ssh *", "*password*", "*secret*"]
max_history_size = 0
```

### Development Setup

```toml
[runtime]
log_level = "debug"
debug = true
monitor_performance = true

[openai]
timeout_secs = 30  # Longer timeout for debugging

[cache]
default_ttl_secs = 60  # Short TTL for testing
```

## Troubleshooting Configuration

### Validation Errors

```bash
# Check configuration validity
zsh-ai-daemon --config ~/.config/zsh-ai-daemon.toml --validate

# Show current configuration
zsh_ai_status | grep -A 20 "Configuration"
```

### Performance Issues

```bash
# Check cache efficiency
zsh_ai_status | grep -A 10 "Cache"

# Monitor API usage
zsh_ai_status | grep -A 10 "API"
```

### Connection Problems

```bash
# Test socket connectivity
nc -U /tmp/zsh-ai-daemon.sock < /dev/null

# Check socket permissions
ls -la /tmp/zsh-ai-daemon.sock
```

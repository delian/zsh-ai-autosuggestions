# Configuration Fix Guide

## Problem Solved
The daemon was failing to start due to missing required fields in the configuration file:
- `max_concurrent_requests` in provider sections
- `cache_file` in cache section  
- `custom_settings` in runtime section

## ✅ Solution Applied

### 1. Fixed Configuration File
Created a complete configuration file with all required fields at:
`~/.config/zsh-ai-daemon/config.toml`

### 2. Required Fields Added
- **Provider sections**: Added `max_concurrent_requests` field
- **Cache section**: Added `cache_file` field (can be empty string)
- **Runtime section**: Added `custom_settings` subsection

## 🚀 How to Use

### 1. Set Your API Key
```bash
# For OpenAI (required)
export OPENAI_API_KEY="your-openai-api-key-here"

# Optional: Add to your ~/.zshrc for persistence
echo 'export OPENAI_API_KEY="your-openai-api-key-here"' >> ~/.zshrc
```

### 2. Test the Daemon
```bash
# Test with your API key
OPENAI_API_KEY="your-key" target/release/zsh-ai-daemon --config ~/.config/zsh-ai-daemon/config.toml --socket /tmp/zsh-ai-daemon-test.sock

# Should see:
# INFO zsh_ai_daemon: Starting zsh-ai-daemon
# INFO zsh_ai_daemon: Configuration loaded successfully
# INFO zsh_ai_daemon: Successfully acquired daemon instance lock
```

### 3. Use with Shell Integration
```bash
# Source the shell script
source zsh-ai-strategy.zsh

# The daemon will start automatically when you use AI suggestions
```

## 📋 Configuration Options

### Provider Priority
Edit `~/.config/zsh-ai-daemon/config.toml`:
```toml
[providers]
primary = "openai"        # Primary provider
fallback = ["ollama"]     # Fallback providers
local_only = false        # Set to true for privacy mode
```

### Performance Tuning
```toml
[providers.openai]
max_concurrent_requests = 5    # Concurrent requests
timeout_secs = 10             # Request timeout
max_tokens = 100              # Response length

[cache]
max_size_mb = 100            # Cache size
default_ttl_secs = 3600      # Cache duration
```

### Privacy Settings
```toml
[privacy]
share_history = true         # Include command history
share_env = false           # Include environment variables
sanitize_commands = true    # Filter sensitive commands
```

## 🔧 Troubleshooting

### If daemon still won't start:
1. **Check API key**: Make sure `OPENAI_API_KEY` is set
2. **Validate config**: Run daemon manually to see errors
3. **Check permissions**: Ensure config directory is writable
4. **Reset config**: Copy `config_complete.toml` to replace broken config

### Common Issues:
- **"OpenAI API key is required"**: Set the `OPENAI_API_KEY` environment variable
- **"Permission denied"**: Check socket path permissions
- **"Address already in use"**: Another daemon instance is running

### Debug Mode:
```bash
# Enable debug logging
OPENAI_API_KEY="your-key" target/release/zsh-ai-daemon --config ~/.config/zsh-ai-daemon/config.toml --socket /tmp/zsh-ai-daemon-test.sock --debug
```

## 📁 Files Created/Updated

- `~/.config/zsh-ai-daemon/config.toml` - Complete working configuration
- `config_complete.toml` - Template configuration file
- `CONFIG_FIX_GUIDE.md` - This guide

## ✅ Verification

To verify everything works:

1. **Test daemon startup**:
   ```bash
   OPENAI_API_KEY="test-key" target/release/zsh-ai-daemon --config ~/.config/zsh-ai-daemon/config.toml --socket /tmp/test.sock
   ```

2. **Should see successful startup messages** without configuration errors

3. **Test with shell integration**:
   ```bash
   source zsh-ai-strategy.zsh
   # Try typing a command prefix and see if suggestions appear
   ```

The configuration is now complete and should work without the missing field errors you encountered.
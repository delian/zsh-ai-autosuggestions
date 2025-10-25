# Troubleshooting Guide

This guide helps you diagnose and resolve common issues with the AI Strategy Module.

## Quick Diagnostics

### System Status Check

```bash
# Get comprehensive system status
zsh_ai_status

# Test AI functionality
zsh_ai_test

# Check if daemon is running
ps aux | grep zsh-ai-daemon

# Check socket connectivity
ls -la /tmp/zsh-ai-daemon.sock
```

### Debug Mode

Enable debug mode for detailed troubleshooting:

```bash
# Enable debug output
zsh_ai_debug

# Try some commands to see debug info
git <TAB>
ls <TAB>

# Disable debug mode when done
zsh_ai_debug_off
```

## Common Issues

### 1. AI Suggestions Not Appearing

#### Symptoms

- No AI suggestions when typing commands
- Only traditional suggestions appear
- Commands complete normally but without AI input

#### Diagnosis

```bash
# Check if AI is enabled
echo $ZSH_AUTOSUGGEST_AI_ENABLED

# Check strategy configuration
echo $ZSH_AUTOSUGGEST_STRATEGY

# Check system status
zsh_ai_status
```

#### Solutions

**AI Disabled**

```bash
export ZSH_AUTOSUGGEST_AI_ENABLED=true
```

**Wrong Strategy Configuration**

```bash
export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
```

**Daemon Not Running**

```bash
# Start daemon manually
zsh-ai-daemon --socket /tmp/zsh-ai-daemon.sock &

# Or use recovery command
zsh_ai_recover
```

**API Key Issues**

```bash
# Check API key is set
echo $OPENAI_API_KEY

# Set API key
export OPENAI_API_KEY="sk-your-key-here"
```

### 2. Slow Response Times

#### Symptoms

- Long delays before suggestions appear
- Timeouts and fallback to other strategies
- Poor interactive experience

#### Diagnosis

```bash
# Check performance metrics
zsh_ai_status | grep -A 10 "Performance"

# Check cache hit ratio
zsh_ai_status | grep "Cache"

# Monitor response times
zsh_ai_debug  # Then try commands
```

#### Solutions

**Increase Cache Size**

```bash
export ZSH_AI_CACHE_SIZE_MB=200
zsh_ai_reset  # Restart with new settings
```

**Reduce Timeout**

```bash
export ZSH_AUTOSUGGEST_AI_TIMEOUT=1
```

**Optimize API Settings**

```bash
# Use faster model
export OPENAI_MODEL="gpt-3.5-turbo"

# Reduce token count
export OPENAI_MAX_TOKENS=50

# Lower temperature for faster responses
export OPENAI_TEMPERATURE=0.1
```

**Enable Request Batching**

```bash
# This is handled automatically by the daemon
# Check if batching is working
zsh_ai_status | grep -i batch
```

### 3. High Memory Usage

#### Symptoms

- System becomes slow
- High memory usage by zsh-ai-daemon
- Out of memory errors

#### Diagnosis

```bash
# Check memory usage
zsh_ai_status | grep -A 5 "Memory"

# Monitor daemon memory
ps aux | grep zsh-ai-daemon

# Check cache size
zsh_ai_status | grep "Cache Size"
```

#### Solutions

**Reduce Cache Size**

```bash
export ZSH_AI_CACHE_SIZE_MB=50
zsh_ai_reset
```

**Force Garbage Collection**

```bash
zsh_ai_reset  # This clears all memory
```

**Limit Context Size**

```bash
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=500
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5
```

### 4. Daemon Crashes or Errors

#### Symptoms

- Daemon process not found
- Connection refused errors
- Frequent restarts

#### Diagnosis

```bash
# Check if daemon is running
pgrep zsh-ai-daemon

# Check daemon logs (if using systemd)
journalctl -u zsh-ai-daemon -f

# Check socket file
ls -la /tmp/zsh-ai-daemon.sock

# Test manual start
zsh-ai-daemon --debug --socket /tmp/zsh-ai-daemon.sock
```

#### Solutions

**Restart Daemon**

```bash
zsh_ai_recover
```

**Check Dependencies**

```bash
# Verify required tools
which jq nc

# Install missing dependencies
sudo apt install jq netcat-openbsd  # Ubuntu/Debian
brew install jq netcat              # macOS
```

**Fix Permissions**

```bash
# Check socket directory permissions
ls -ld /tmp

# Fix if needed
sudo chmod 1777 /tmp
```

**Configuration Issues**

```bash
# Validate configuration
zsh-ai-daemon --config ~/.config/zsh-ai-daemon.toml --validate

# Use default configuration
mv ~/.config/zsh-ai-daemon.toml ~/.config/zsh-ai-daemon.toml.backup
```

### 5. API Errors

#### Symptoms

- "API request failed" errors
- Authentication errors
- Rate limit errors

#### Diagnosis

```bash
# Check API key
echo $OPENAI_API_KEY | cut -c1-10  # Show first 10 chars

# Test API connectivity
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models

# Check error logs
zsh_ai_debug  # Then try commands to see errors
```

#### Solutions

**Invalid API Key**

```bash
# Get new API key from OpenAI dashboard
export OPENAI_API_KEY="sk-new-key-here"
```

**Rate Limiting**

```bash
# Reduce request frequency
export ZSH_AUTOSUGGEST_AI_TIMEOUT=3

# Enable more aggressive caching
export ZSH_AI_CACHE_TTL_SECS=7200
```

**Network Issues**

```bash
# Test network connectivity
ping api.openai.com

# Check proxy settings
echo $HTTP_PROXY $HTTPS_PROXY

# Use different endpoint if needed
export OPENAI_BASE_URL="https://api.openai.com/v1"
```

### 6. Context/Privacy Issues

#### Symptoms

- Sensitive information in suggestions
- Commands not being filtered properly
- Privacy concerns about shared data

#### Diagnosis

```bash
# Check privacy settings
echo $ZSH_AUTOSUGGEST_AI_SHARE_HISTORY
echo $ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS

# Check exclude patterns
echo $ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS

# Enable debug to see what's being sent
zsh_ai_debug
```

#### Solutions

**Disable History Sharing**

```bash
export ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=false
```

**Enable Command Sanitization**

```bash
export ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true
```

**Add Exclude Patterns**

```bash
export ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*" "*secret*" "*token*" "*ssh*" "*sudo*")
```

**Limit Context Size**

```bash
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=500
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=3
```

## Advanced Troubleshooting

### Network Debugging

```bash
# Monitor network traffic
sudo tcpdump -i any host api.openai.com

# Check DNS resolution
nslookup api.openai.com

# Test with curl
curl -v -H "Authorization: Bearer $OPENAI_API_KEY" \
     -H "Content-Type: application/json" \
     -d '{"model":"gpt-3.5-turbo","messages":[{"role":"user","content":"test"}],"max_tokens":1}' \
     https://api.openai.com/v1/chat/completions
```

### IPC Debugging

```bash
# Test socket manually
echo '{"type":"Ping","id":"test"}' | nc -U /tmp/zsh-ai-daemon.sock

# Monitor socket activity
sudo lsof /tmp/zsh-ai-daemon.sock

# Check socket permissions
ls -la /tmp/zsh-ai-daemon.sock
```

### Performance Profiling

```bash
# Monitor daemon performance
top -p $(pgrep zsh-ai-daemon)

# Check file descriptors
lsof -p $(pgrep zsh-ai-daemon)

# Monitor system calls
strace -p $(pgrep zsh-ai-daemon)
```

### Configuration Debugging

```bash
# Dump current configuration
zsh_ai_status | grep -A 50 "Configuration"

# Validate configuration file
zsh-ai-daemon --config ~/.config/zsh-ai-daemon.toml --validate

# Test with minimal configuration
cat > /tmp/minimal-config.toml << 'EOF'
[openai]
api_key = "$OPENAI_API_KEY"
EOF

zsh-ai-daemon --config /tmp/minimal-config.toml --debug
```

## Error Messages and Solutions

### "Connection refused"

- **Cause**: Daemon not running or socket path incorrect
- **Solution**: Start daemon with `zsh_ai_recover` or check socket path

### "Invalid API key"

- **Cause**: Wrong or expired API key
- **Solution**: Update `OPENAI_API_KEY` with valid key

### "Request timeout"

- **Cause**: Network issues or API overload
- **Solution**: Increase timeout or check network connectivity

### "Cache full"

- **Cause**: Cache size limit reached
- **Solution**: Increase cache size or reduce TTL

### "Context too large"

- **Cause**: Context exceeds size limits
- **Solution**: Reduce context size or history length

### "Rate limit exceeded"

- **Cause**: Too many API requests
- **Solution**: Reduce request frequency or upgrade API plan

## Recovery Procedures

### Complete System Reset

```bash
# Stop all processes
pkill zsh-ai-daemon

# Clear cache and state
rm -f /tmp/zsh-ai-daemon.sock
rm -rf ~/.cache/zsh-ai-daemon/

# Reset configuration
zsh_ai_reset

# Test functionality
zsh_ai_test
```

### Fallback Mode

If AI completely fails, the system should automatically fall back:

```bash
# Force fallback mode
export ZSH_AUTOSUGGEST_AI_ENABLED=false

# Use traditional strategies only
export ZSH_AUTOSUGGEST_STRATEGY=(history completion)
```

### Emergency Disable

```bash
# Completely disable AI integration
unset ZSH_AUTOSUGGEST_AI_ENABLED
export ZSH_AUTOSUGGEST_STRATEGY=(history completion match_prev_cmd)

# Remove from shell startup
# Comment out AI-related lines in ~/.zshrc
```

## Performance Optimization

### Cache Tuning

```bash
# Monitor cache performance
zsh_ai_status | grep -A 10 "Cache"

# Optimize based on hit ratio
# If hit ratio < 30%: increase cache size or TTL
# If hit ratio > 90%: can reduce cache size

# Example optimization
export ZSH_AI_CACHE_SIZE_MB=150
export ZSH_AI_CACHE_TTL_SECS=5400
```

### API Optimization

```bash
# Reduce API calls
export OPENAI_MAX_TOKENS=30        # Smaller responses
export OPENAI_TEMPERATURE=0.0      # More deterministic
export ZSH_AUTOSUGGEST_AI_TIMEOUT=1 # Faster fallback
```

### System Resource Optimization

```bash
# Limit concurrent requests
export OPENAI_MAX_CONCURRENT_REQUESTS=3

# Reduce memory usage
export ZSH_AI_CACHE_SIZE_MB=50
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5
```

## Getting Help

### Collect Diagnostic Information

```bash
# Create diagnostic report
{
    echo "=== System Information ==="
    uname -a
    echo

    echo "=== ZSH AI Status ==="
    zsh_ai_status
    echo

    echo "=== Environment Variables ==="
    env | grep -E "(ZSH_|OPENAI_)" | sort
    echo

    echo "=== Process Information ==="
    ps aux | grep zsh-ai-daemon
    echo

    echo "=== Socket Information ==="
    ls -la /tmp/zsh-ai-daemon.sock 2>/dev/null || echo "Socket not found"
    echo

    echo "=== Recent Logs ==="
    journalctl -u zsh-ai-daemon --since "1 hour ago" 2>/dev/null || echo "No systemd logs"

} > zsh-ai-diagnostic.txt

echo "Diagnostic information saved to zsh-ai-diagnostic.txt"
```

### Support Channels

1. **GitHub Issues**: Report bugs and feature requests
2. **Documentation**: Check latest docs for updates
3. **Community**: Join discussions and get help from other users

### Before Reporting Issues

1. **Update**: Ensure you're using the latest version
2. **Test**: Try with minimal configuration
3. **Search**: Check existing issues for similar problems
4. **Collect**: Gather diagnostic information
5. **Reproduce**: Provide clear steps to reproduce the issue

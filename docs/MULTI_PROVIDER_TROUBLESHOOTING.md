# Multi-Provider Troubleshooting Guide

This guide helps you diagnose and resolve issues specific to multi-provider configurations in the AI Strategy Module.

## Quick Diagnostics

Run these commands first to get an overview of your system:

```bash
# Check overall system status
zsh_ai_status

# List all configured providers
zsh_ai_list_providers

# Check provider health
zsh_ai_provider_status

# Test all providers
zsh_ai_test

# Run comprehensive diagnostics
zsh_ai_diagnostics
```

## Common Multi-Provider Issues

### 1. No AI Suggestions Appearing

**Symptoms**: Only traditional history/completion suggestions appear, no AI suggestions.

**Diagnosis**:
```bash
# Check if AI is enabled
echo $ZSH_AUTOSUGGEST_AI_ENABLED

# Check strategy configuration
echo $ZSH_AUTOSUGGEST_STRATEGY

# Check provider status
zsh_ai_provider_status
```

**Solutions**:
1. **Enable AI strategy**:
   ```bash
   export ZSH_AUTOSUGGEST_AI_ENABLED=true
   export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
   ```

2. **Check provider configuration**:
   ```bash
   # Test each provider individually
   zsh_ai_test_provider openai
   zsh_ai_test_provider ollama
   zsh_ai_test_provider anthropic
   zsh_ai_test_provider gemini
   ```

3. **Verify API keys**:
   ```bash
   env | grep -E "(OPENAI|ANTHROPIC|GEMINI)_API_KEY"
   ```

### 2. Primary Provider Not Working

**Symptoms**: Suggestions come from fallback providers instead of primary.

**Diagnosis**:
```bash
# Check primary provider setting
grep "primary" ~/.config/zsh-ai-daemon/config.toml

# Test primary provider specifically
zsh_ai_test_provider $(grep "primary" ~/.config/zsh-ai-daemon/config.toml | cut -d'"' -f2)

# Check provider health
zsh_ai_check_provider your-primary-provider
```

**Solutions**:
1. **Fix primary provider**:
   ```bash
   # Check API key for primary provider
   zsh_ai_test_provider openai  # Replace with your primary
   
   # Switch to working provider temporarily
   zsh_ai_switch_provider ollama
   ```

2. **Update configuration**:
   ```toml
   [providers]
   primary = "working-provider-name"
   ```

### 3. Failover Not Working

**Symptoms**: When primary provider fails, no fallback occurs.

**Diagnosis**:
```bash
# Check failover configuration
grep -A 5 "fallback" ~/.config/zsh-ai-daemon/config.toml

# Test failover functionality
zsh_ai_test_failover

# Enable debug to see failover attempts
zsh_ai_debug
```

**Solutions**:
1. **Configure fallback providers**:
   ```toml
   [providers]
   primary = "openai"
   fallback = ["ollama", "anthropic", "gemini"]
   ```

2. **Test each fallback provider**:
   ```bash
   zsh_ai_test_provider ollama
   zsh_ai_test_provider anthropic
   zsh_ai_test_provider gemini
   ```

### 4. Slow Response Times

**Symptoms**: Long delays before suggestions appear.

**Diagnosis**:
```bash
# Check which provider is being used
zsh_ai_debug
git <TAB>  # Try a command and see which provider responds

# Check provider response times
zsh_ai_test  # Look for timing information
```

**Solutions**:
1. **Switch to faster provider**:
   ```bash
   zsh_ai_switch_provider gemini  # Generally fast
   # or
   zsh_ai_switch_provider openai  # Also fast
   ```

2. **Optimize configuration**:
   ```bash
   # Reduce timeout
   export ZSH_AUTOSUGGEST_AI_TIMEOUT=1
   
   # Increase cache
   export ZSH_AI_CACHE_SIZE_MB=200
   ```

3. **Use local provider for speed**:
   ```bash
   zsh_ai_switch_provider ollama  # No network latency
   ```

### 5. High API Costs

**Symptoms**: Unexpected high bills from cloud providers.

**Diagnosis**:
```bash
# Check cache hit ratio
zsh_ai_status | grep -A 5 "Cache"

# Check which provider is being used most
zsh_ai_provider_status
```

**Solutions**:
1. **Use local provider as primary**:
   ```bash
   zsh_ai_switch_provider ollama
   ```

2. **Increase caching**:
   ```bash
   export ZSH_AI_CACHE_SIZE_MB=500
   export ZSH_AUTOSUGGEST_AI_CACHE_TTL=14400  # 4 hours
   ```

3. **Use cheaper models**:
   ```toml
   [providers.openai]
   model = "gpt-3.5-turbo"  # Instead of gpt-4
   
   [providers.anthropic]
   model = "claude-3-haiku-20240307"  # Instead of opus
   ```

## Provider-Specific Issues

### OpenAI Issues

**Rate Limiting (429 Error)**:
```bash
# Check your OpenAI plan
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/usage

# Switch to different provider temporarily
zsh_ai_switch_provider anthropic
```

**Invalid API Key**:
```bash
# Verify key format
echo $OPENAI_API_KEY | grep -E "^sk-[a-zA-Z0-9]{48}$"

# Test key
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models
```

### Ollama Issues

**Ollama Not Running**:
```bash
# Check if Ollama is running
ps aux | grep ollama

# Start Ollama
ollama serve &

# Check if model is available
ollama list
```

**Model Not Found**:
```bash
# Pull required model
ollama pull codellama:7b

# Update configuration to use available model
ollama list  # See what's available
```

**Out of Memory**:
```bash
# Check memory usage
free -h

# Use smaller model
ollama pull phi:2.7b

# Update configuration
[providers.ollama]
model = "phi:2.7b"
```

### Anthropic Issues

**Billing Not Set Up**:
```bash
# Test API key
curl -H "x-api-key: $ANTHROPIC_API_KEY" \
     -H "anthropic-version: 2023-06-01" \
     https://api.anthropic.com/v1/messages

# Check Anthropic console for billing status
```

**Model Access Issues**:
```bash
# Try different model
export ANTHROPIC_MODEL="claude-3-haiku-20240307"
zsh_ai_test_provider anthropic
```

### Gemini Issues

**API Not Enabled**:
```bash
# Check if API is enabled in Google Cloud Console
# Enable "Generative Language API"

# Test API key
curl -H "Content-Type: application/json" \
     -d '{"contents":[{"parts":[{"text":"Hello"}]}]}' \
     "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=$GEMINI_API_KEY"
```

**Geographic Restrictions**:
```bash
# Gemini may not be available in your region
# Check Google AI Studio for availability
```

## Configuration Issues

### Invalid Configuration File

**Symptoms**: Daemon fails to start or providers not recognized.

**Diagnosis**:
```bash
# Check configuration syntax
cat ~/.config/zsh-ai-daemon/config.toml

# Test configuration
zsh_ai_test
```

**Solutions**:
1. **Validate TOML syntax**:
   ```bash
   # Use online TOML validator or
   python3 -c "import toml; toml.load('~/.config/zsh-ai-daemon/config.toml')"
   ```

2. **Reset to default configuration**:
   ```bash
   cp config.example.toml ~/.config/zsh-ai-daemon/config.toml
   ```

### Missing Provider Configuration

**Symptoms**: Provider listed in fallbacks but not configured.

**Diagnosis**:
```bash
# Check for missing provider sections
grep -A 10 "\[providers\." ~/.config/zsh-ai-daemon/config.toml
```

**Solutions**:
1. **Add missing provider configuration**:
   ```toml
   [providers.missing-provider]
   api_key = "your-key"
   model = "model-name"
   ```

### Environment Variable Conflicts

**Symptoms**: Configuration not taking effect.

**Diagnosis**:
```bash
# Check for conflicting environment variables
env | grep -E "ZSH_AUTOSUGGEST_AI|OPENAI|ANTHROPIC|GEMINI"
```

**Solutions**:
1. **Clear conflicting variables**:
   ```bash
   unset CONFLICTING_VARIABLE
   ```

2. **Set correct variables**:
   ```bash
   export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="openai"
   ```

## Performance Issues

### Memory Usage

**High Memory Usage**:
```bash
# Check daemon memory usage
ps aux | grep zsh-ai-daemon

# Reduce cache size
export ZSH_AI_CACHE_SIZE_MB=50

# Restart daemon
zsh_ai_recover
```

### Network Issues

**Connection Timeouts**:
```bash
# Test network connectivity
curl -I https://api.openai.com/v1/models
curl -I https://api.anthropic.com/v1/messages
curl -I https://generativelanguage.googleapis.com/v1beta/models

# Increase timeout
export ZSH_AUTOSUGGEST_AI_TIMEOUT=10
```

**Proxy Issues**:
```bash
# Set proxy if needed
export https_proxy=http://your-proxy:port
export http_proxy=http://your-proxy:port
```

## Debug Mode

Enable comprehensive debugging to see what's happening:

```bash
# Enable debug mode
zsh_ai_debug

# Try commands to see detailed logs
git <TAB>
docker <TAB>

# Check specific provider
zsh_ai_test_provider openai

# View debug output
tail -f ~/.cache/zsh-ai-daemon/daemon.log

# Disable debug mode when done
zsh_ai_debug_off
```

## Recovery Procedures

### Automatic Recovery

```bash
# Try automatic recovery first
zsh_ai_recover_enhanced

# Check if issues are resolved
zsh_ai_status
```

### Manual Recovery

```bash
# Stop daemon
pkill zsh-ai-daemon

# Clear cache
rm -rf ~/.cache/zsh-ai-daemon/*

# Restart daemon
zsh_ai_recover

# Test providers
zsh_ai_test
```

### Full Reset

```bash
# Complete system reset
zsh_ai_reset

# Reconfigure providers
zsh_ai_switch_provider your-preferred-provider

# Test system
zsh_ai_test
```

## Monitoring and Maintenance

### Regular Health Checks

```bash
# Add to cron for regular monitoring
# 0 */6 * * * /path/to/zsh_ai_health_check
```

### Log Monitoring

```bash
# Monitor daemon logs
tail -f ~/.cache/zsh-ai-daemon/daemon.log

# Check for errors
grep -i error ~/.cache/zsh-ai-daemon/daemon.log
```

### Usage Monitoring

```bash
# Check API usage regularly
zsh_ai_status | grep -A 10 "Usage"

# Monitor costs in provider dashboards
# - OpenAI: https://platform.openai.com/usage
# - Anthropic: https://console.anthropic.com/account/usage
# - Google: https://console.cloud.google.com/
```

## Getting Help

### Information to Collect

When reporting issues, include:

1. **System information**:
   ```bash
   zsh_ai_diagnostics > diagnostics.txt
   ```

2. **Configuration**:
   ```bash
   cat ~/.config/zsh-ai-daemon/config.toml
   ```

3. **Environment variables**:
   ```bash
   env | grep -E "ZSH_AUTOSUGGEST|OPENAI|ANTHROPIC|GEMINI"
   ```

4. **Recent logs**:
   ```bash
   tail -100 ~/.cache/zsh-ai-daemon/daemon.log
   ```

### Support Channels

1. **Check documentation**: Review provider-specific guides
2. **Search issues**: Look for similar problems in project issues
3. **Enable debug mode**: Get detailed error information
4. **Test individual components**: Isolate the problem

### Emergency Fallback

If all else fails, disable AI and use traditional suggestions:

```bash
# Disable AI temporarily
export ZSH_AUTOSUGGEST_AI_ENABLED=false

# Or remove AI from strategy
export ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# Restart shell
exec zsh
```

This ensures you still have autosuggestions while troubleshooting the AI providers.
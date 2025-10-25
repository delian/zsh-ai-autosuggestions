# OpenAI Provider Setup Guide

OpenAI provides cloud-based AI models including GPT-3.5-turbo and GPT-4, offering excellent code completion quality with fast response times and streaming support.

## Quick Start

1. Get API key from [OpenAI Platform](https://platform.openai.com/api-keys)
2. Set environment variable: `export OPENAI_API_KEY="sk-your-key"`
3. Test: `zsh_ai_test_provider openai`

## Prerequisites

- OpenAI account with billing enabled
- Valid payment method on file
- API key with appropriate permissions

## Detailed Setup

### Step 1: Create OpenAI Account

1. Visit [OpenAI Platform](https://platform.openai.com/)
2. Sign up or log in to your account
3. Navigate to "Billing" and add a payment method
4. Set up usage limits if desired

### Step 2: Generate API Key

1. Go to [API Keys](https://platform.openai.com/api-keys)
2. Click "Create new secret key"
3. Give it a descriptive name (e.g., "zsh-ai-daemon")
4. Copy the key immediately (starts with `sk-`)
5. Store it securely - you won't be able to see it again

### Step 3: Configure Environment

**Option A: Environment Variable**
```bash
# Add to ~/.zshrc or ~/.zshenv
export OPENAI_API_KEY="sk-your-api-key-here"
```

**Option B: Configuration File**
```toml
# ~/.config/zsh-ai-daemon/config.toml
[providers.openai]
api_key = "sk-your-api-key-here"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3
```

### Step 4: Test Setup

```bash
# Test OpenAI provider
zsh_ai_test_provider openai

# Check API connectivity
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models
```

## Model Selection

### Available Models

| Model | Speed | Quality | Cost/1K tokens | Best For |
|-------|-------|---------|----------------|----------|
| `gpt-3.5-turbo` | Fast | Good | $0.0015 | General use, cost-effective |
| `gpt-4` | Medium | Excellent | $0.03 | Complex commands, high quality |
| `gpt-4-turbo` | Fast | Excellent | $0.01 | Latest features, balanced |
| `gpt-4o` | Fast | Excellent | $0.005 | Newest, most efficient |

### Model Recommendations

**For Cost Optimization**:
```toml
[providers.openai]
model = "gpt-3.5-turbo"
max_tokens = 50
temperature = 0.1
```

**For Quality**:
```toml
[providers.openai]
model = "gpt-4-turbo"
max_tokens = 150
temperature = 0.3
```

**For Speed**:
```toml
[providers.openai]
model = "gpt-3.5-turbo"
max_tokens = 75
temperature = 0.2
```

## Configuration Options

### Basic Configuration

```toml
[providers.openai]
api_key = "sk-your-key"           # Required: Your OpenAI API key
base_url = "https://api.openai.com/v1"  # API endpoint
model = "gpt-3.5-turbo"           # Model to use
max_tokens = 100                  # Maximum response length
temperature = 0.3                 # Randomness (0.0-1.0)
```

### Advanced Configuration

```toml
[providers.openai]
api_key = "sk-your-key"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3
top_p = 1.0                      # Nucleus sampling
frequency_penalty = 0.0          # Reduce repetition
presence_penalty = 0.0           # Encourage new topics
timeout = 10                     # Request timeout (seconds)
```

### Custom Endpoints

For OpenAI-compatible services:

```toml
[providers.openai]
api_key = "your-custom-key"
base_url = "https://your-service.com/v1"
model = "your-model-name"
max_tokens = 100
temperature = 0.3
```

## Environment Variables

You can override configuration with environment variables:

```bash
# API Configuration
export OPENAI_API_KEY="sk-your-key"
export OPENAI_BASE_URL="https://api.openai.com/v1"
export OPENAI_MODEL="gpt-4"

# Request Parameters
export OPENAI_MAX_TOKENS="150"
export OPENAI_TEMPERATURE="0.3"
export OPENAI_TIMEOUT="15"
```

## Usage Examples

### Basic Usage

Once configured, OpenAI will provide suggestions automatically:

```bash
$ git che<TAB>
# AI suggests: git checkout main

$ docker run -it ubuntu:<TAB>
# AI suggests: docker run -it ubuntu:latest /bin/bash

$ kubectl get po<TAB>
# AI suggests: kubectl get pods --all-namespaces
```

### Testing Commands

```bash
# Test provider connectivity
zsh_ai_test_provider openai

# Check provider status
zsh_ai_check_provider openai

# Switch to OpenAI as primary
zsh_ai_switch_provider openai

# Test with debug output
zsh_ai_debug
git <TAB>
```

## Performance Tuning

### Response Time Optimization

```toml
[providers.openai]
model = "gpt-3.5-turbo"    # Fastest model
max_tokens = 50            # Shorter responses
temperature = 0.1          # More deterministic
timeout = 5                # Shorter timeout
```

### Quality Optimization

```toml
[providers.openai]
model = "gpt-4-turbo"      # Best quality
max_tokens = 150           # Longer responses
temperature = 0.3          # Balanced creativity
```

### Cost Optimization

```bash
# Increase cache to reduce API calls
export ZSH_AI_CACHE_SIZE_MB=200
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200

# Use cheaper model
export OPENAI_MODEL="gpt-3.5-turbo"

# Limit context size
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=3
```

## Troubleshooting

### Common Issues

**1. API Key Not Working**
```bash
# Check key format (should be 51 characters starting with sk-)
echo $OPENAI_API_KEY | wc -c
echo $OPENAI_API_KEY | grep "^sk-"

# Test API directly
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models
```

**2. Rate Limiting (429 Error)**
- Upgrade your OpenAI plan
- Increase cache TTL to reduce requests
- Add delays between requests

**3. Billing Issues**
- Check your OpenAI billing dashboard
- Ensure payment method is valid
- Set up usage alerts

**4. Network Issues**
```bash
# Test connectivity
curl -I https://api.openai.com/v1/models

# Check for proxy/firewall issues
export https_proxy=your-proxy:port
```

### Error Codes

| Code | Meaning | Solution |
|------|---------|----------|
| 401 | Invalid API key | Check key, regenerate if needed |
| 429 | Rate limit exceeded | Upgrade plan, reduce requests |
| 500 | OpenAI server error | Wait and retry |
| 503 | Service unavailable | Check OpenAI status page |

### Debug Mode

Enable detailed logging:

```bash
# Enable debug mode
zsh_ai_debug

# Try commands to see API requests/responses
git <TAB>
docker <TAB>

# Check specific errors
zsh_ai_test_provider openai

# Disable debug mode
zsh_ai_debug_off
```

### Performance Issues

**Slow Responses**:
1. Use faster model: `gpt-3.5-turbo`
2. Reduce max_tokens: `50-75`
3. Lower temperature: `0.1-0.2`
4. Increase cache size

**High Costs**:
1. Enable aggressive caching
2. Use cheaper models
3. Limit context size
4. Set usage alerts in OpenAI dashboard

## Best Practices

### Security

1. **Never commit API keys to version control**
2. **Use environment variables or secure config files**
3. **Set appropriate file permissions**: `chmod 600 config.toml`
4. **Rotate keys periodically**
5. **Monitor usage for unexpected activity**

### Performance

1. **Use appropriate models for your needs**
2. **Enable caching to reduce API calls**
3. **Set reasonable timeouts**
4. **Monitor response times**

### Cost Management

1. **Set usage limits in OpenAI dashboard**
2. **Monitor daily/monthly usage**
3. **Use cheaper models when possible**
4. **Enable aggressive caching**
5. **Set up billing alerts**

## Integration Examples

### Multi-Provider Setup

Use OpenAI as primary with fallbacks:

```toml
[providers]
primary = "openai"
fallback = ["ollama", "anthropic"]

[providers.openai]
api_key = "sk-your-key"
model = "gpt-3.5-turbo"

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true

[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"
```

### Environment-Specific Configuration

**Development**:
```bash
export OPENAI_MODEL="gpt-3.5-turbo"
export OPENAI_MAX_TOKENS="75"
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=1800
```

**Production**:
```bash
export OPENAI_MODEL="gpt-4-turbo"
export OPENAI_MAX_TOKENS="150"
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200
```

## Support

### Getting Help

1. **Check provider status**: `zsh_ai_check_provider openai`
2. **Test connectivity**: `zsh_ai_test_provider openai`
3. **Enable debug mode**: `zsh_ai_debug`
4. **Check OpenAI status**: https://status.openai.com/
5. **Review usage**: https://platform.openai.com/usage

### Useful Commands

```bash
# Provider management
zsh_ai_list_providers
zsh_ai_switch_provider openai
zsh_ai_check_provider openai

# Testing and debugging
zsh_ai_test_provider openai
zsh_ai_debug
zsh_ai_diagnostics

# System status
zsh_ai_status
zsh_ai_provider_status
```

### Resources

- [OpenAI API Documentation](https://platform.openai.com/docs)
- [OpenAI Pricing](https://openai.com/pricing)
- [OpenAI Status Page](https://status.openai.com/)
- [OpenAI Community Forum](https://community.openai.com/)
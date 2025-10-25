# Anthropic Claude Provider Setup Guide

Anthropic's Claude models are known for their high-quality contextual understanding, helpful responses, and strong reasoning capabilities. Claude excels at understanding complex contexts and providing thoughtful command suggestions.

## Quick Start

1. Get API key from [Anthropic Console](https://console.anthropic.com/)
2. Set environment variable: `export ANTHROPIC_API_KEY="sk-ant-your-key"`
3. Test: `zsh_ai_test_provider anthropic`

## Prerequisites

- Anthropic account with billing enabled
- Valid payment method on file
- API key with appropriate permissions

## Detailed Setup

### Step 1: Create Anthropic Account

1. Visit [Anthropic Console](https://console.anthropic.com/)
2. Sign up for an account
3. Complete account verification
4. Navigate to "Billing" and add a payment method
5. Set up usage limits if desired

### Step 2: Generate API Key

1. Go to [API Keys](https://console.anthropic.com/account/keys)
2. Click "Create Key"
3. Give it a descriptive name (e.g., "zsh-ai-daemon")
4. Copy the key immediately (starts with `sk-ant-`)
5. Store it securely - you won't be able to see it again

### Step 3: Configure Environment

**Option A: Environment Variable**
```bash
# Add to ~/.zshrc or ~/.zshenv
export ANTHROPIC_API_KEY="sk-ant-your-api-key-here"
```

**Option B: Configuration File**
```toml
# ~/.config/zsh-ai-daemon/config.toml
[providers.anthropic]
api_key = "sk-ant-your-api-key-here"
model = "claude-3-haiku-20240307"
max_tokens = 100
```

### Step 4: Test Setup

```bash
# Test Anthropic provider
zsh_ai_test_provider anthropic

# Check API connectivity
curl -H "x-api-key: $ANTHROPIC_API_KEY" \
     -H "anthropic-version: 2023-06-01" \
     https://api.anthropic.com/v1/messages
```

## Model Selection

### Available Models

| Model | Speed | Quality | Cost/1M tokens | Context | Best For |
|-------|-------|---------|----------------|---------|----------|
| `claude-3-haiku-20240307` | Fast | Good | $0.25 | 200K | Quick responses, cost-effective |
| `claude-3-sonnet-20240229` | Medium | Excellent | $3.00 | 200K | Balanced performance and quality |
| `claude-3-opus-20240229` | Slower | Outstanding | $15.00 | 200K | Complex reasoning, highest quality |
| `claude-3-5-sonnet-20240620` | Fast | Outstanding | $3.00 | 200K | Latest, best balance |

### Model Recommendations

**For Cost Optimization**:
```toml
[providers.anthropic]
model = "claude-3-haiku-20240307"
max_tokens = 50
```

**For Quality**:
```toml
[providers.anthropic]
model = "claude-3-5-sonnet-20240620"
max_tokens = 150
```

**For Complex Commands**:
```toml
[providers.anthropic]
model = "claude-3-opus-20240229"
max_tokens = 200
```

## Configuration Options

### Basic Configuration

```toml
[providers.anthropic]
api_key = "sk-ant-your-key"              # Required: Your Anthropic API key
model = "claude-3-haiku-20240307"        # Model to use
max_tokens = 100                         # Maximum response length
```

### Advanced Configuration

```toml
[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"
max_tokens = 100
temperature = 0.3                        # Randomness (0.0-1.0)
top_p = 0.9                             # Nucleus sampling
top_k = 40                              # Top-k sampling
timeout = 30                            # Request timeout (seconds)
```

### Environment Variables

Override configuration with environment variables:

```bash
# API Configuration
export ANTHROPIC_API_KEY="sk-ant-your-key"
export ANTHROPIC_MODEL="claude-3-haiku-20240307"

# Request Parameters
export ANTHROPIC_MAX_TOKENS="150"
export ANTHROPIC_TEMPERATURE="0.3"
export ANTHROPIC_TIMEOUT="30"
```

## Usage Examples

### Basic Usage

Once configured, Claude provides intelligent suggestions:

```bash
$ git che<TAB>
# Claude suggests: git checkout main

$ docker run -it ubuntu:<TAB>
# Claude suggests: docker run -it ubuntu:latest /bin/bash

$ kubectl get po<TAB>
# Claude suggests: kubectl get pods --all-namespaces
```

### Testing Commands

```bash
# Test provider connectivity
zsh_ai_test_provider anthropic

# Check provider status
zsh_ai_check_provider anthropic

# Switch to Anthropic as primary
zsh_ai_switch_provider anthropic

# Test with debug output
zsh_ai_debug
git <TAB>
```

## Performance Tuning

### Response Time Optimization

```toml
[providers.anthropic]
model = "claude-3-haiku-20240307"  # Fastest model
max_tokens = 50                    # Shorter responses
temperature = 0.1                  # More deterministic
timeout = 15                       # Shorter timeout
```

### Quality Optimization

```toml
[providers.anthropic]
model = "claude-3-5-sonnet-20240620"  # Best current model
max_tokens = 150                      # Longer responses
temperature = 0.3                     # Balanced creativity
```

### Cost Optimization

```bash
# Increase cache to reduce API calls
export ZSH_AI_CACHE_SIZE_MB=200
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200

# Use cheapest model
export ANTHROPIC_MODEL="claude-3-haiku-20240307"

# Limit context size
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=3
```

## Troubleshooting

### Common Issues

**1. API Key Not Working**
```bash
# Check key format (should start with sk-ant- and be ~100 characters)
echo $ANTHROPIC_API_KEY | grep "^sk-ant-"
echo $ANTHROPIC_API_KEY | wc -c

# Test API directly
curl -H "x-api-key: $ANTHROPIC_API_KEY" \
     -H "anthropic-version: 2023-06-01" \
     -H "content-type: application/json" \
     -d '{"model":"claude-3-haiku-20240307","max_tokens":10,"messages":[{"role":"user","content":"Hi"}]}' \
     https://api.anthropic.com/v1/messages
```

**2. Rate Limiting (429 Error)**
- Check your usage limits in the Anthropic Console
- Increase cache TTL to reduce requests
- Consider upgrading your plan

**3. Billing Issues**
- Check your Anthropic billing dashboard
- Ensure payment method is valid
- Set up usage alerts

**4. Model Access Issues**
- Some models may not be available in all regions
- Check model availability in your account
- Try a different model

### Error Codes

| Code | Meaning | Solution |
|------|---------|----------|
| 400 | Bad request | Check request format, model name |
| 401 | Invalid API key | Check key, regenerate if needed |
| 403 | Forbidden | Check billing, model access |
| 429 | Rate limit exceeded | Reduce requests, upgrade plan |
| 500 | Server error | Wait and retry |
| 529 | Overloaded | Wait and retry |

### Debug Mode

Enable detailed logging:

```bash
# Enable debug mode
zsh_ai_debug

# Try commands to see API requests/responses
git <TAB>
docker <TAB>

# Check specific errors
zsh_ai_test_provider anthropic

# Disable debug mode
zsh_ai_debug_off
```

### Performance Issues

**Slow Responses**:
1. Use faster model: `claude-3-haiku-20240307`
2. Reduce max_tokens: `50-75`
3. Lower temperature: `0.1-0.2`
4. Increase cache size

**High Costs**:
1. Enable aggressive caching
2. Use cheaper models (`claude-3-haiku`)
3. Limit context size
4. Set usage alerts in Anthropic Console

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

1. **Set usage limits in Anthropic Console**
2. **Monitor daily/monthly usage**
3. **Use cheaper models when possible**
4. **Enable aggressive caching**
5. **Set up billing alerts**

## Integration Examples

### Multi-Provider Setup

Use Anthropic as primary with fallbacks:

```toml
[providers]
primary = "anthropic"
fallback = ["ollama", "openai"]

[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true

[providers.openai]
api_key = "sk-your-key"
model = "gpt-3.5-turbo"
```

### Quality-Focused Setup

Use Claude for high-quality suggestions:

```toml
[providers]
primary = "anthropic"
fallback = ["openai"]

[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-5-sonnet-20240620"
max_tokens = 150
temperature = 0.3

[providers.openai]
api_key = "sk-your-key"
model = "gpt-4"
```

### Cost-Balanced Setup

Use Haiku for cost-effectiveness:

```toml
[providers]
primary = "anthropic"
fallback = ["ollama"]

[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"
max_tokens = 75

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
```

## Advanced Features

### System Messages

Customize Claude's behavior with system messages:

```toml
[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"
system_message = "You are a helpful shell command assistant. Provide concise, accurate command completions."
```

### Context Management

Claude has a large context window (200K tokens):

```bash
# Increase context for better suggestions
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=10
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=1000
```

### Streaming Responses

Claude supports streaming for real-time suggestions:

```toml
[providers.anthropic]
api_key = "sk-ant-your-key"
model = "claude-3-haiku-20240307"
stream = true
```

## Support

### Getting Help

1. **Check provider status**: `zsh_ai_check_provider anthropic`
2. **Test connectivity**: `zsh_ai_test_provider anthropic`
3. **Enable debug mode**: `zsh_ai_debug`
4. **Check Anthropic status**: https://status.anthropic.com/
5. **Review usage**: https://console.anthropic.com/account/usage

### Useful Commands

```bash
# Provider management
zsh_ai_list_providers
zsh_ai_switch_provider anthropic
zsh_ai_check_provider anthropic

# Testing and debugging
zsh_ai_test_provider anthropic
zsh_ai_debug
zsh_ai_diagnostics

# System status
zsh_ai_status
zsh_ai_provider_status
```

### Resources

- [Anthropic Documentation](https://docs.anthropic.com/)
- [Claude API Reference](https://docs.anthropic.com/claude/reference/)
- [Anthropic Console](https://console.anthropic.com/)
- [Anthropic Status Page](https://status.anthropic.com/)
- [Anthropic Pricing](https://www.anthropic.com/pricing)

### Model Comparison

**When to use each Claude model**:

- **Haiku**: Fast responses, cost-sensitive applications, simple commands
- **Sonnet**: Balanced performance, most general use cases
- **Opus**: Complex reasoning, highest quality requirements
- **3.5 Sonnet**: Latest features, best overall balance (recommended)

### Migration from Other Providers

**From OpenAI**:
- Similar API structure, easy migration
- Claude often provides more detailed explanations
- May be more conservative in suggestions

**From Local Models**:
- Much faster responses than local models
- Higher quality but with API costs
- No privacy concerns with command history

**To Claude**:
- Excellent for users who value response quality
- Good for complex command scenarios
- Strong contextual understanding
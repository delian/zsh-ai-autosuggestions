# AI Providers Guide

This guide provides detailed setup instructions, configuration examples, and troubleshooting information for each supported AI provider.

## Table of Contents

- [OpenAI](#openai)
- [Ollama (Local AI)](#ollama-local-ai)
- [Anthropic Claude](#anthropic-claude)
- [Google Gemini](#google-gemini)
- [Multi-Provider Configuration](#multi-provider-configuration)
- [Performance Comparison](#performance-comparison)
- [Cost Comparison](#cost-comparison)
- [Troubleshooting](#troubleshooting)

## OpenAI

OpenAI provides cloud-based AI models including GPT-3.5-turbo and GPT-4, offering excellent code completion quality with fast response times.

### Prerequisites

- OpenAI account with billing enabled
- API key from [OpenAI Platform](https://platform.openai.com/api-keys)

### Setup

1. **Get API Key**:
   - Visit https://platform.openai.com/api-keys
   - Click "Create new secret key"
   - Copy the key (starts with `sk-`)

2. **Set Environment Variable**:
   ```bash
   export OPENAI_API_KEY="sk-your-api-key-here"
   ```

3. **Configuration**:
   ```toml
   [providers.openai]
   api_key = "sk-your-api-key-here"
   base_url = "https://api.openai.com/v1"
   model = "gpt-3.5-turbo"
   max_tokens = 100
   temperature = 0.3
   ```

### Available Models

| Model | Speed | Quality | Cost | Best For |
|-------|-------|---------|------|----------|
| `gpt-3.5-turbo` | Fast | Good | Low | General use, cost-effective |
| `gpt-4` | Medium | Excellent | High | Complex commands, high quality |
| `gpt-4-turbo` | Fast | Excellent | Medium | Latest features, balanced |

### Configuration Examples

**Cost-Optimized**:
```toml
[providers.openai]
api_key = "sk-..."
model = "gpt-3.5-turbo"
max_tokens = 50
temperature = 0.1
```

**Quality-Focused**:
```toml
[providers.openai]
api_key = "sk-..."
model = "gpt-4-turbo"
max_tokens = 150
temperature = 0.3
```

**Custom Endpoint** (for OpenAI-compatible services):
```toml
[providers.openai]
api_key = "your-key"
base_url = "https://your-custom-endpoint.com/v1"
model = "your-model"
```

### Testing

```bash
# Test OpenAI provider
zsh_ai_test_provider openai

# Test with specific model
export ZSH_AUTOSUGGEST_AI_OPENAI_MODEL="gpt-4"
zsh_ai_test_provider openai
```

### Troubleshooting

**API Key Issues**:
```bash
# Verify API key format
echo $OPENAI_API_KEY | grep -E "^sk-[a-zA-Z0-9]{48}$"

# Test API connectivity
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models
```

**Rate Limiting**:
- OpenAI has rate limits based on your plan
- Increase cache TTL to reduce API calls
- Consider upgrading your OpenAI plan

**Common Errors**:
- `401 Unauthorized`: Invalid API key
- `429 Too Many Requests`: Rate limit exceeded
- `500 Internal Server Error`: OpenAI service issues

## Ollama (Local AI)

Ollama provides local AI model hosting, offering complete privacy and no API costs. Supports both local and remote instances.

### Prerequisites

- Ollama installed locally or access to remote Ollama server
- Sufficient system resources (8GB+ RAM recommended)

### Local Setup

1. **Install Ollama**:
   ```bash
   curl -fsSL https://ollama.ai/install.sh | sh
   ```

2. **Pull a Model**:
   ```bash
   # Recommended for code completion
   ollama pull codellama:7b
   
   # Other good options
   ollama pull llama2:7b      # General purpose
   ollama pull mistral:7b     # Fast and efficient
   ollama pull phi:2.7b       # Lightweight
   ```

3. **Start Ollama** (if not auto-started):
   ```bash
   ollama serve
   ```

4. **Configuration**:
   ```toml
   [providers.ollama]
   base_url = "http://localhost:11434"
   model = "codellama:7b"
   is_local = true
   timeout = 30
   ```

### Remote Setup

1. **Configure Remote Server**:
   ```toml
   [providers.ollama]
   base_url = "http://your-server:11434"
   model = "codellama:7b"
   is_local = false
   timeout = 60
   ```

2. **With Authentication** (if required):
   ```toml
   [providers.ollama]
   base_url = "http://your-server:11434"
   model = "codellama:7b"
   is_local = false
   timeout = 60
   # Add authentication headers if needed
   ```

### Recommended Models

| Model | Size | Speed | Quality | Best For |
|-------|------|-------|---------|----------|
| `codellama:7b` | 3.8GB | Good | Excellent | Code completion, shell commands |
| `llama2:7b` | 3.8GB | Good | Good | General purpose |
| `mistral:7b` | 4.1GB | Fast | Good | Quick responses |
| `phi:2.7b` | 1.6GB | Very Fast | Fair | Lightweight, simple commands |
| `codellama:13b` | 7.3GB | Slower | Excellent | High-quality code (if you have RAM) |

### Configuration Examples

**Local Development**:
```toml
[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30
```

**Remote Server**:
```toml
[providers.ollama]
base_url = "http://192.168.1.100:11434"
model = "codellama:13b"
is_local = false
timeout = 60
```

**Lightweight Setup**:
```toml
[providers.ollama]
base_url = "http://localhost:11434"
model = "phi:2.7b"
is_local = true
timeout = 15
```

### Testing

```bash
# Test Ollama provider
zsh_ai_test_provider ollama

# Test Ollama directly
curl http://localhost:11434/api/generate -d '{
  "model": "codellama:7b",
  "prompt": "git checkout",
  "stream": false
}'
```

### Troubleshooting

**Ollama Not Running**:
```bash
# Check if Ollama is running
ps aux | grep ollama

# Start Ollama
ollama serve &

# Check available models
ollama list
```

**Model Not Found**:
```bash
# List available models
ollama list

# Pull missing model
ollama pull codellama:7b
```

**Performance Issues**:
- Ensure sufficient RAM (8GB+ recommended)
- Use smaller models (phi:2.7b) on limited hardware
- Close other applications to free memory
- Consider using remote Ollama server

**Connection Issues**:
```bash
# Test connectivity
curl http://localhost:11434/api/tags

# Check firewall (for remote)
telnet your-server 11434
```

## Anthropic Claude

Anthropic provides Claude models known for high-quality contextual understanding and helpful responses.

### Prerequisites

- Anthropic account with billing enabled
- API key from [Anthropic Console](https://console.anthropic.com/)

### Setup

1. **Get API Key**:
   - Visit https://console.anthropic.com/
   - Create account and set up billing
   - Generate API key (starts with `sk-ant-`)

2. **Set Environment Variable**:
   ```bash
   export ANTHROPIC_API_KEY="sk-ant-your-api-key-here"
   ```

3. **Configuration**:
   ```toml
   [providers.anthropic]
   api_key = "sk-ant-your-api-key-here"
   model = "claude-3-haiku-20240307"
   max_tokens = 100
   ```

### Available Models

| Model | Speed | Quality | Cost | Best For |
|-------|-------|---------|------|----------|
| `claude-3-haiku-20240307` | Fast | Good | Low | Quick responses, cost-effective |
| `claude-3-sonnet-20240229` | Medium | Excellent | Medium | Balanced performance |
| `claude-3-opus-20240229` | Slower | Outstanding | High | Complex reasoning, highest quality |

### Configuration Examples

**Cost-Effective**:
```toml
[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-haiku-20240307"
max_tokens = 50
```

**Balanced**:
```toml
[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-sonnet-20240229"
max_tokens = 100
```

**High-Quality**:
```toml
[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-opus-20240229"
max_tokens = 150
```

### Testing

```bash
# Test Anthropic provider
zsh_ai_test_provider anthropic

# Test API connectivity
curl -H "x-api-key: $ANTHROPIC_API_KEY" \
     -H "anthropic-version: 2023-06-01" \
     https://api.anthropic.com/v1/messages
```

### Troubleshooting

**API Key Issues**:
```bash
# Verify API key format
echo $ANTHROPIC_API_KEY | grep -E "^sk-ant-[a-zA-Z0-9-]{95}$"
```

**Common Errors**:
- `401 Unauthorized`: Invalid API key
- `400 Bad Request`: Invalid request format
- `429 Too Many Requests`: Rate limit exceeded

## Google Gemini

Google's Gemini provides competitive AI capabilities with good performance and pricing.

### Prerequisites

- Google account
- API key from [Google AI Studio](https://makersuite.google.com/app/apikey)

### Setup

1. **Get API Key**:
   - Visit https://makersuite.google.com/app/apikey
   - Create new API key (starts with `AIza`)

2. **Set Environment Variable**:
   ```bash
   export GEMINI_API_KEY="AIza-your-api-key-here"
   ```

3. **Configuration**:
   ```toml
   [providers.gemini]
   api_key = "AIza-your-api-key-here"
   model = "gemini-pro"
   max_tokens = 100
   ```

### Available Models

| Model | Speed | Quality | Cost | Best For |
|-------|-------|---------|------|----------|
| `gemini-pro` | Fast | Excellent | Low | Text generation, code completion |
| `gemini-pro-vision` | Medium | Excellent | Medium | Multimodal (text + images) |

### Configuration Examples

**Standard Setup**:
```toml
[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro"
max_tokens = 100
```

**Multimodal** (if supported in future):
```toml
[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro-vision"
max_tokens = 150
```

### Testing

```bash
# Test Gemini provider
zsh_ai_test_provider gemini
```

### Troubleshooting

**API Key Issues**:
```bash
# Verify API key format
echo $GEMINI_API_KEY | grep -E "^AIza[a-zA-Z0-9_-]{35}$"
```

**Common Errors**:
- `400 Bad Request`: Invalid API key or request
- `403 Forbidden`: API not enabled or quota exceeded
- `429 Too Many Requests`: Rate limit exceeded

## Multi-Provider Configuration

Configure multiple providers with automatic failover for maximum reliability.

### Configuration Examples

**Privacy-First** (Local only):
```toml
[providers]
primary = "ollama"
fallback = []
local_only = true

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
```

**Balanced** (Cloud + Local fallback):
```toml
[providers]
primary = "openai"
fallback = ["ollama", "anthropic"]
local_only = false

[providers.openai]
api_key = "sk-..."
model = "gpt-3.5-turbo"

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true

[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-haiku-20240307"
```

**Cost-Optimized**:
```toml
[providers]
primary = "ollama"
fallback = ["gemini"]
local_only = false

[providers.ollama]
base_url = "http://localhost:11434"
model = "phi:2.7b"
is_local = true

[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro"
```

**High-Performance**:
```toml
[providers]
primary = "openai"
fallback = ["anthropic", "gemini"]
local_only = false

[providers.openai]
api_key = "sk-..."
model = "gpt-4-turbo"

[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-sonnet-20240229"

[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro"
```

### Provider Management

```bash
# List configured providers
zsh_ai_list_providers

# Check provider health
zsh_ai_check_provider openai
zsh_ai_check_provider ollama

# Switch primary provider
zsh_ai_switch_provider anthropic

# Test failover
zsh_ai_test_failover
```

## Performance Comparison

| Provider | Avg Response Time | Quality Score | Streaming | Local Option |
|----------|------------------|---------------|-----------|--------------|
| OpenAI GPT-3.5 | 500-1500ms | 8.5/10 | ✅ | ❌ |
| OpenAI GPT-4 | 1000-3000ms | 9.5/10 | ✅ | ❌ |
| Ollama (local) | 2000-8000ms | 8.0/10 | ✅ | ✅ |
| Anthropic Claude | 800-2000ms | 9.0/10 | ✅ | ❌ |
| Google Gemini | 600-1800ms | 8.5/10 | ✅ | ❌ |

*Performance varies based on network, hardware, and model size*

## Cost Comparison

### Monthly Costs (Estimated)

| Provider | Light Use (<100 req/day) | Moderate Use (100-500 req/day) | Heavy Use (500+ req/day) |
|----------|--------------------------|-------------------------------|-------------------------|
| **OpenAI GPT-3.5** | $1-3 | $3-10 | $10-30 |
| **OpenAI GPT-4** | $3-10 | $10-30 | $30-100 |
| **Ollama** | **FREE** | **FREE** | **FREE** |
| **Anthropic Haiku** | $1-2 | $2-8 | $8-25 |
| **Anthropic Sonnet** | $2-5 | $5-15 | $15-50 |
| **Google Gemini** | $1-2 | $2-7 | $7-20 |

### Cost Optimization Tips

1. **Use Ollama for free processing**
2. **Enable aggressive caching**:
   ```bash
   export ZSH_AI_CACHE_SIZE_MB=200
   export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200
   ```
3. **Use cheaper models as primary**:
   ```toml
   primary = "ollama"
   fallback = ["openai"]
   ```
4. **Limit context size**:
   ```bash
   export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=3
   export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=300
   ```

## Troubleshooting

### General Issues

**No AI Suggestions**:
1. Check provider status: `zsh_ai_provider_status`
2. Test providers: `zsh_ai_test`
3. Verify API keys: `env | grep -E "(OPENAI|ANTHROPIC|GEMINI)_API_KEY"`
4. Check configuration: `cat ~/.config/zsh-ai-daemon/config.toml`

**Slow Responses**:
1. Try different provider: `zsh_ai_switch_provider ollama`
2. Increase cache: `export ZSH_AI_CACHE_SIZE_MB=200`
3. Reduce timeout: `export ZSH_AUTOSUGGEST_AI_TIMEOUT=1`

**Provider Failover Not Working**:
1. Test failover: `zsh_ai_test_failover`
2. Check configuration: `zsh_ai_provider_status`
3. Enable debug: `zsh_ai_debug`

### Provider-Specific Issues

**OpenAI**:
- Rate limits: Upgrade plan or increase cache
- Invalid key: Regenerate at platform.openai.com
- Network issues: Check firewall/proxy

**Ollama**:
- Not running: `ollama serve`
- Model missing: `ollama pull codellama:7b`
- Out of memory: Use smaller model or add RAM

**Anthropic**:
- Billing required: Set up payment method
- Invalid key: Check console.anthropic.com
- Model access: Ensure model is available in your region

**Gemini**:
- API not enabled: Enable in Google Cloud Console
- Quota exceeded: Check usage limits
- Invalid key: Regenerate at makersuite.google.com

### Debug Mode

Enable comprehensive debugging:

```bash
# Enable debug output
zsh_ai_debug

# Try commands to see detailed logs
git <TAB>
docker <TAB>

# Check specific provider
zsh_ai_test_provider openai

# Disable debug
zsh_ai_debug_off
```

### Getting Help

1. **Check system status**: `zsh_ai_status`
2. **Run diagnostics**: `zsh_ai_diagnostics`
3. **Test providers**: `zsh_ai_test`
4. **Enable debug mode**: `zsh_ai_debug`
5. **Check logs**: `tail -f ~/.cache/zsh-ai-daemon/daemon.log`

For additional help, include the output of `zsh_ai_diagnostics` when reporting issues.
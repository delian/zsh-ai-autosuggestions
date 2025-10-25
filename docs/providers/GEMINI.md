# Google Gemini Provider Setup Guide

Google's Gemini provides competitive AI capabilities with good performance, competitive pricing, and strong integration with Google's ecosystem. Gemini offers fast responses and high-quality code completion.

## Quick Start

1. Get API key from [Google AI Studio](https://makersuite.google.com/app/apikey)
2. Set environment variable: `export GEMINI_API_KEY="AIza-your-key"`
3. Test: `zsh_ai_test_provider gemini`

## Prerequisites

- Google account
- Access to Google AI Studio
- API key with appropriate permissions

## Detailed Setup

### Step 1: Access Google AI Studio

1. Visit [Google AI Studio](https://makersuite.google.com/)
2. Sign in with your Google account
3. Accept the terms of service
4. Navigate to the API key section

### Step 2: Generate API Key

1. Go to [API Keys](https://makersuite.google.com/app/apikey)
2. Click "Create API key"
3. Choose "Create API key in new project" or select existing project
4. Copy the key immediately (starts with `AIza`)
5. Store it securely

### Step 3: Configure Environment

**Option A: Environment Variable**
```bash
# Add to ~/.zshrc or ~/.zshenv
export GEMINI_API_KEY="AIza-your-api-key-here"
```

**Option B: Configuration File**
```toml
# ~/.config/zsh-ai-daemon/config.toml
[providers.gemini]
api_key = "AIza-your-api-key-here"
model = "gemini-pro"
max_tokens = 100
```

### Step 4: Test Setup

```bash
# Test Gemini provider
zsh_ai_test_provider gemini

# Check API connectivity (requires curl and jq)
curl -H "Content-Type: application/json" \
     -d '{"contents":[{"parts":[{"text":"Hello"}]}]}' \
     "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=$GEMINI_API_KEY"
```

## Model Selection

### Available Models

| Model | Speed | Quality | Cost/1M tokens | Context | Best For |
|-------|-------|---------|----------------|---------|----------|
| `gemini-pro` | Fast | Excellent | $0.50 | 30K | Text generation, code completion |
| `gemini-pro-vision` | Medium | Excellent | $0.50 | 16K | Multimodal (text + images) |
| `gemini-1.5-pro` | Medium | Outstanding | $3.50 | 1M | Latest, highest quality |
| `gemini-1.5-flash` | Very Fast | Good | $0.35 | 1M | Fast responses, cost-effective |

### Model Recommendations

**For Speed**:
```toml
[providers.gemini]
model = "gemini-1.5-flash"
max_tokens = 75
```

**For Quality**:
```toml
[providers.gemini]
model = "gemini-1.5-pro"
max_tokens = 150
```

**For Cost Optimization**:
```toml
[providers.gemini]
model = "gemini-1.5-flash"
max_tokens = 50
```

## Configuration Options

### Basic Configuration

```toml
[providers.gemini]
api_key = "AIza-your-key"                # Required: Your Gemini API key
model = "gemini-pro"                     # Model to use
max_tokens = 100                         # Maximum response length
```

### Advanced Configuration

```toml
[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-pro"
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
export GEMINI_API_KEY="AIza-your-key"
export GEMINI_MODEL="gemini-pro"

# Request Parameters
export GEMINI_MAX_TOKENS="150"
export GEMINI_TEMPERATURE="0.3"
export GEMINI_TIMEOUT="30"
```

## Usage Examples

### Basic Usage

Once configured, Gemini provides intelligent suggestions:

```bash
$ git che<TAB>
# Gemini suggests: git checkout main

$ docker run -it ubuntu:<TAB>
# Gemini suggests: docker run -it ubuntu:latest /bin/bash

$ kubectl get po<TAB>
# Gemini suggests: kubectl get pods --all-namespaces
```

### Testing Commands

```bash
# Test provider connectivity
zsh_ai_test_provider gemini

# Check provider status
zsh_ai_check_provider gemini

# Switch to Gemini as primary
zsh_ai_switch_provider gemini

# Test with debug output
zsh_ai_debug
git <TAB>
```

## Performance Tuning

### Response Time Optimization

```toml
[providers.gemini]
model = "gemini-1.5-flash"     # Fastest model
max_tokens = 50                # Shorter responses
temperature = 0.1              # More deterministic
timeout = 15                   # Shorter timeout
```

### Quality Optimization

```toml
[providers.gemini]
model = "gemini-1.5-pro"       # Best quality
max_tokens = 150               # Longer responses
temperature = 0.3              # Balanced creativity
```

### Cost Optimization

```bash
# Increase cache to reduce API calls
export ZSH_AI_CACHE_SIZE_MB=200
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200

# Use cheapest model
export GEMINI_MODEL="gemini-1.5-flash"

# Limit context size
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=3
```

## Troubleshooting

### Common Issues

**1. API Key Not Working**
```bash
# Check key format (should start with AIza and be ~40 characters)
echo $GEMINI_API_KEY | grep "^AIza"
echo $GEMINI_API_KEY | wc -c

# Test API directly
curl -H "Content-Type: application/json" \
     -d '{"contents":[{"parts":[{"text":"Hello"}]}]}' \
     "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=$GEMINI_API_KEY"
```

**2. API Not Enabled**
- Visit [Google Cloud Console](https://console.cloud.google.com/)
- Enable the "Generative Language API"
- Ensure billing is set up if required

**3. Quota Exceeded (429 Error)**
- Check your quota limits in Google Cloud Console
- Increase cache TTL to reduce requests
- Consider upgrading your quota

**4. Geographic Restrictions**
- Gemini may not be available in all regions
- Use VPN if necessary (check terms of service)
- Try different Google account

### Error Codes

| Code | Meaning | Solution |
|------|---------|----------|
| 400 | Bad request | Check request format, model name |
| 403 | Forbidden | Check API key, enable API, set up billing |
| 429 | Quota exceeded | Reduce requests, increase quota |
| 500 | Server error | Wait and retry |
| 503 | Service unavailable | Check Google AI status |

### Debug Mode

Enable detailed logging:

```bash
# Enable debug mode
zsh_ai_debug

# Try commands to see API requests/responses
git <TAB>
docker <TAB>

# Check specific errors
zsh_ai_test_provider gemini

# Disable debug mode
zsh_ai_debug_off
```

### Performance Issues

**Slow Responses**:
1. Use faster model: `gemini-1.5-flash`
2. Reduce max_tokens: `50-75`
3. Lower temperature: `0.1-0.2`
4. Increase cache size

**High Costs**:
1. Enable aggressive caching
2. Use cheaper models (`gemini-1.5-flash`)
3. Limit context size
4. Monitor usage in Google Cloud Console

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

1. **Set quota limits in Google Cloud Console**
2. **Monitor daily/monthly usage**
3. **Use cheaper models when possible**
4. **Enable aggressive caching**
5. **Set up billing alerts**

## Integration Examples

### Multi-Provider Setup

Use Gemini as primary with fallbacks:

```toml
[providers]
primary = "gemini"
fallback = ["ollama", "openai"]

[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-pro"

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true

[providers.openai]
api_key = "sk-your-key"
model = "gpt-3.5-turbo"
```

### Cost-Optimized Setup

Use Gemini for competitive pricing:

```toml
[providers]
primary = "gemini"
fallback = ["ollama"]

[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-1.5-flash"
max_tokens = 75

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
```

### Speed-Focused Setup

Use Gemini Flash for fast responses:

```toml
[providers]
primary = "gemini"
fallback = ["openai"]

[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-1.5-flash"
max_tokens = 50
temperature = 0.1

[providers.openai]
api_key = "sk-your-key"
model = "gpt-3.5-turbo"
```

## Advanced Features

### Large Context Window

Gemini 1.5 models support very large context windows:

```bash
# Increase context for better suggestions
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=15
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=2000
```

### Safety Settings

Configure content filtering:

```toml
[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-pro"
safety_threshold = "BLOCK_MEDIUM_AND_ABOVE"
```

### System Instructions

Customize Gemini's behavior:

```toml
[providers.gemini]
api_key = "AIza-your-key"
model = "gemini-pro"
system_instruction = "You are a helpful shell command assistant. Provide concise, accurate command completions."
```

## Google Cloud Integration

### Using Google Cloud Console

1. **Enable APIs**:
   - Visit [Google Cloud Console](https://console.cloud.google.com/)
   - Enable "Generative Language API"
   - Set up billing if required

2. **Monitor Usage**:
   - View API usage statistics
   - Set up quota alerts
   - Monitor costs

3. **Manage Keys**:
   - Create service account keys
   - Set up key rotation
   - Configure access restrictions

### Service Account Setup

For production environments:

```bash
# Create service account
gcloud iam service-accounts create gemini-ai-service

# Grant permissions
gcloud projects add-iam-policy-binding PROJECT_ID \
    --member="serviceAccount:gemini-ai-service@PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

# Create key
gcloud iam service-accounts keys create key.json \
    --iam-account=gemini-ai-service@PROJECT_ID.iam.gserviceaccount.com

# Use service account
export GOOGLE_APPLICATION_CREDENTIALS="key.json"
```

## Support

### Getting Help

1. **Check provider status**: `zsh_ai_check_provider gemini`
2. **Test connectivity**: `zsh_ai_test_provider gemini`
3. **Enable debug mode**: `zsh_ai_debug`
4. **Check Google AI status**: https://status.cloud.google.com/
5. **Review usage**: https://console.cloud.google.com/

### Useful Commands

```bash
# Provider management
zsh_ai_list_providers
zsh_ai_switch_provider gemini
zsh_ai_check_provider gemini

# Testing and debugging
zsh_ai_test_provider gemini
zsh_ai_debug
zsh_ai_diagnostics

# System status
zsh_ai_status
zsh_ai_provider_status
```

### Resources

- [Google AI Studio](https://makersuite.google.com/)
- [Gemini API Documentation](https://ai.google.dev/docs)
- [Google Cloud Console](https://console.cloud.google.com/)
- [Google AI Status](https://status.cloud.google.com/)
- [Gemini Pricing](https://ai.google.dev/pricing)

### Model Comparison

**When to use each Gemini model**:

- **Gemini Pro**: General use, good balance of speed and quality
- **Gemini 1.5 Pro**: Highest quality, large context window
- **Gemini 1.5 Flash**: Fastest responses, most cost-effective
- **Gemini Pro Vision**: When multimodal capabilities are needed (future)

### Migration from Other Providers

**From OpenAI**:
- Similar performance with competitive pricing
- Faster responses in many cases
- Good alternative for cost optimization

**From Anthropic**:
- Generally faster responses
- Lower costs
- Similar quality for most use cases

**From Local Models**:
- Much faster than local models
- Higher quality with reasonable costs
- Good balance of performance and price

### Regional Availability

Gemini availability varies by region:

- **Available**: US, EU, UK, Canada, Australia, and others
- **Limited**: Some regions may have restrictions
- **Check**: Visit Google AI Studio to verify access

For the most current availability, check the [Google AI documentation](https://ai.google.dev/available_regions).
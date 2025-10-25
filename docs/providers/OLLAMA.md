# Ollama Provider Setup Guide

Ollama provides local AI model hosting, offering complete privacy and no API costs. Perfect for users who want to keep their command history private or avoid cloud API costs.

## Quick Start

1. Install Ollama: `curl -fsSL https://ollama.ai/install.sh | sh`
2. Pull a model: `ollama pull codellama:7b`
3. Test: `zsh_ai_test_provider ollama`

## Prerequisites

- **System Requirements**: 8GB+ RAM recommended (4GB minimum)
- **Storage**: 4-8GB per model
- **OS**: Linux, macOS, or Windows (WSL)
- **Network**: Internet connection for initial model download

## Installation

### Local Installation

**Step 1: Install Ollama**
```bash
# Linux/macOS
curl -fsSL https://ollama.ai/install.sh | sh

# Or using package managers
# macOS with Homebrew
brew install ollama

# Arch Linux
yay -S ollama
```

**Step 2: Start Ollama Service**
```bash
# Start Ollama (usually auto-starts)
ollama serve

# Check if running
ps aux | grep ollama
```

**Step 3: Pull a Model**
```bash
# Recommended for code completion
ollama pull codellama:7b

# Other good options
ollama pull llama2:7b      # General purpose
ollama pull mistral:7b     # Fast and efficient  
ollama pull phi:2.7b       # Lightweight
ollama pull deepseek-coder:6.7b  # Code-focused
```

**Step 4: Configure**
```toml
# ~/.config/zsh-ai-daemon/config.toml
[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30
```

### Remote Installation

Use a remote Ollama server for better performance or shared resources:

**Step 1: Configure Remote Server**
```toml
[providers.ollama]
base_url = "http://your-server:11434"
model = "codellama:7b"
is_local = false
timeout = 60
```

**Step 2: Test Connection**
```bash
# Test remote connectivity
curl http://your-server:11434/api/tags

# Test with zsh-ai
zsh_ai_test_provider ollama
```

## Model Selection

### Recommended Models for Shell Commands

| Model | Size | RAM Needed | Speed | Quality | Best For |
|-------|------|------------|-------|---------|----------|
| `codellama:7b` | 3.8GB | 8GB | Good | Excellent | Code completion, shell commands |
| `codellama:13b` | 7.3GB | 16GB | Slower | Outstanding | High-quality code (if you have RAM) |
| `deepseek-coder:6.7b` | 3.8GB | 8GB | Good | Excellent | Code-focused, efficient |
| `llama2:7b` | 3.8GB | 8GB | Good | Good | General purpose |
| `mistral:7b` | 4.1GB | 8GB | Fast | Good | Quick responses |
| `phi:2.7b` | 1.6GB | 4GB | Very Fast | Fair | Lightweight, simple commands |

### Model Comparison

**For Code Completion**:
1. `codellama:7b` - Best balance of quality and performance
2. `deepseek-coder:6.7b` - Excellent for code, very efficient
3. `codellama:13b` - Highest quality (if you have 16GB+ RAM)

**For General Use**:
1. `llama2:7b` - Good all-around model
2. `mistral:7b` - Fast and capable
3. `phi:2.7b` - Lightweight option

**For Limited Resources**:
1. `phi:2.7b` - Only 1.6GB, runs on 4GB RAM
2. `tinyllama:1.1b` - Ultra-lightweight
3. `orca-mini:3b` - Small but capable

## Configuration

### Basic Configuration

```toml
[providers.ollama]
base_url = "http://localhost:11434"    # Ollama server URL
model = "codellama:7b"                 # Model to use
is_local = true                        # Local vs remote
timeout = 30                           # Request timeout (seconds)
```

### Advanced Configuration

```toml
[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30
temperature = 0.3                      # Randomness (0.0-1.0)
top_p = 0.9                           # Nucleus sampling
top_k = 40                            # Top-k sampling
repeat_penalty = 1.1                  # Reduce repetition
```

### Environment Variables

Override configuration with environment variables:

```bash
# Server configuration
export OLLAMA_BASE_URL="http://localhost:11434"
export OLLAMA_MODEL="codellama:7b"
export OLLAMA_TIMEOUT="30"

# Model parameters
export OLLAMA_TEMPERATURE="0.3"
export OLLAMA_TOP_P="0.9"
```

## Usage Examples

### Basic Usage

Once configured, Ollama provides local AI suggestions:

```bash
$ git che<TAB>
# AI suggests: git checkout main

$ docker run -it<TAB>
# AI suggests: docker run -it ubuntu:latest /bin/bash

$ find . -name<TAB>
# AI suggests: find . -name "*.py" -type f
```

### Testing Commands

```bash
# Test Ollama provider
zsh_ai_test_provider ollama

# Check available models
ollama list

# Test model directly
ollama run codellama:7b "git checkout"

# Check provider status
zsh_ai_check_provider ollama
```

## Performance Tuning

### Hardware Optimization

**For 8GB RAM**:
```toml
[providers.ollama]
model = "codellama:7b"     # Good balance
timeout = 30
```

**For 16GB+ RAM**:
```toml
[providers.ollama]
model = "codellama:13b"    # Higher quality
timeout = 45
```

**For 4GB RAM**:
```toml
[providers.ollama]
model = "phi:2.7b"         # Lightweight
timeout = 20
```

### Response Time Optimization

```toml
[providers.ollama]
model = "phi:2.7b"         # Fastest model
temperature = 0.1          # More deterministic
timeout = 15               # Shorter timeout
```

### Quality Optimization

```toml
[providers.ollama]
model = "codellama:13b"    # Best quality (if RAM allows)
temperature = 0.3          # Balanced creativity
timeout = 60               # Allow more time
```

## Troubleshooting

### Common Issues

**1. Ollama Not Running**
```bash
# Check if Ollama is running
ps aux | grep ollama
systemctl status ollama  # If using systemd

# Start Ollama
ollama serve &
# Or
systemctl start ollama
```

**2. Model Not Found**
```bash
# List available models
ollama list

# Pull missing model
ollama pull codellama:7b

# Check model status
ollama show codellama:7b
```

**3. Out of Memory**
```bash
# Check memory usage
free -h
htop

# Use smaller model
ollama pull phi:2.7b

# Or add more RAM/swap
```

**4. Slow Responses**
```bash
# Use faster model
ollama pull phi:2.7b

# Check CPU usage
htop

# Close other applications
```

**5. Connection Issues**
```bash
# Test local connection
curl http://localhost:11434/api/tags

# Check if port is open
netstat -tlnp | grep 11434

# Test remote connection
telnet your-server 11434
```

### Performance Issues

**High Memory Usage**:
- Use smaller models (`phi:2.7b` instead of `codellama:13b`)
- Close other applications
- Add more RAM or swap space

**Slow Generation**:
- Use faster models (`mistral:7b`, `phi:2.7b`)
- Reduce context size
- Check CPU usage and cooling

**Model Loading Slow**:
- Models are loaded on first use
- Keep Ollama running to avoid reloading
- Use SSD storage for better I/O

### Debug Mode

Enable detailed logging:

```bash
# Enable debug mode
zsh_ai_debug

# Try commands to see Ollama requests
git <TAB>
docker <TAB>

# Test specific model
ollama run codellama:7b "complete this: git checkout"

# Disable debug mode
zsh_ai_debug_off
```

## Advanced Setup

### Custom Models

**Import Custom Model**:
```bash
# Create Modelfile
cat > Modelfile << EOF
FROM codellama:7b
PARAMETER temperature 0.2
PARAMETER top_p 0.9
SYSTEM "You are a helpful shell command assistant."
EOF

# Create custom model
ollama create my-shell-assistant -f Modelfile

# Use in configuration
[providers.ollama]
model = "my-shell-assistant"
```

### GPU Acceleration

**NVIDIA GPU**:
```bash
# Install NVIDIA drivers and CUDA
# Ollama will automatically use GPU if available

# Check GPU usage
nvidia-smi

# Force CPU-only mode
OLLAMA_NUM_GPU=0 ollama serve
```

**AMD GPU** (ROCm):
```bash
# Install ROCm drivers
# Set environment variable
export HSA_OVERRIDE_GFX_VERSION=10.3.0
```

### Docker Setup

**Run Ollama in Docker**:
```bash
# Pull Ollama Docker image
docker pull ollama/ollama

# Run with GPU support
docker run -d --gpus=all -v ollama:/root/.ollama -p 11434:11434 --name ollama ollama/ollama

# Pull model
docker exec -it ollama ollama pull codellama:7b
```

### Remote Server Setup

**Server Configuration**:
```bash
# Allow external connections
OLLAMA_HOST=0.0.0.0:11434 ollama serve

# Or set in systemd service
sudo systemctl edit ollama
# Add:
# [Service]
# Environment="OLLAMA_HOST=0.0.0.0:11434"
```

**Client Configuration**:
```toml
[providers.ollama]
base_url = "http://your-server:11434"
model = "codellama:7b"
is_local = false
timeout = 60
```

## Best Practices

### Model Management

1. **Keep models updated**: `ollama pull model:latest`
2. **Remove unused models**: `ollama rm old-model`
3. **Monitor disk usage**: Models can be large
4. **Use appropriate models for your hardware**

### Performance

1. **Keep Ollama running** to avoid model loading delays
2. **Use SSD storage** for better I/O performance
3. **Monitor system resources** (RAM, CPU, GPU)
4. **Close unnecessary applications** when using large models

### Security

1. **Firewall configuration** for remote access
2. **Use authentication** if exposing publicly
3. **Monitor access logs**
4. **Keep Ollama updated**

## Integration Examples

### Multi-Provider Setup

Use Ollama as primary with cloud fallback:

```toml
[providers]
primary = "ollama"
fallback = ["openai"]
local_only = false

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true

[providers.openai]
api_key = "sk-your-key"
model = "gpt-3.5-turbo"
```

### Local-Only Setup

Complete privacy with no external calls:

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

### Development vs Production

**Development** (fast responses):
```toml
[providers.ollama]
model = "phi:2.7b"
timeout = 15
temperature = 0.1
```

**Production** (high quality):
```toml
[providers.ollama]
model = "codellama:13b"
timeout = 60
temperature = 0.3
```

## Support

### Getting Help

1. **Check Ollama status**: `ollama list`
2. **Test provider**: `zsh_ai_test_provider ollama`
3. **Check logs**: `journalctl -u ollama -f`
4. **Enable debug**: `zsh_ai_debug`

### Useful Commands

```bash
# Ollama management
ollama list                    # List models
ollama pull model:tag         # Download model
ollama rm model:tag           # Remove model
ollama show model:tag         # Show model info

# Provider management
zsh_ai_test_provider ollama   # Test provider
zsh_ai_check_provider ollama  # Check health
zsh_ai_switch_provider ollama # Switch to Ollama

# System diagnostics
zsh_ai_status                 # System status
zsh_ai_diagnostics           # Detailed diagnostics
```

### Resources

- [Ollama Documentation](https://ollama.ai/docs)
- [Ollama GitHub](https://github.com/ollama/ollama)
- [Model Library](https://ollama.ai/library)
- [Community Discord](https://discord.gg/ollama)
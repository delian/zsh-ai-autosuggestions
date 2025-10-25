# AI Strategy Module for zsh-autosuggestions

[![Build Status](https://img.shields.io/badge/build-passing-brightgreen)](https://github.com/your-repo/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Rust Version](https://img.shields.io/badge/rust-1.70+-blue.svg)](https://www.rust-lang.org)
[![ZSH Version](https://img.shields.io/badge/zsh-5.0+-blue.svg)](https://www.zsh.org)

An AI-powered extension for the popular [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) plugin that provides intelligent command completion using multiple AI providers including **OpenAI GPT**, **Ollama** (local/remote), **Anthropic Claude**, and **Google Gemini**. This project implements a high-performance Rust daemon with comprehensive error recovery, intelligent caching, provider failover, and seamless integration with existing shell workflows.

## Table of Contents

- [Features](#features)
- [AI Providers](#ai-providers)
- [Quick Start](#quick-start)
- [Installation](#installation)
- [Configuration](#configuration)
- [Multi-Provider Setup](#multi-provider-setup)
- [Usage](#usage)
- [Testing](#testing)
- [Development](#development)
- [Architecture](#architecture)
- [Documentation](#documentation)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

## Features

### Core Functionality
- **Multi-Provider AI Support**: Choose from OpenAI GPT, Ollama (local/remote), Anthropic Claude, and Google Gemini
- **Intelligent Provider Failover**: Automatic switching between providers with health monitoring and recovery
- **Local AI Support**: Use Ollama for completely private, offline AI suggestions without external API calls
- **Seamless Integration**: Works alongside existing zsh-autosuggestions strategies without breaking existing functionality
- **Intelligent Context Collection**: Analyzes command history, working directory, git status, and environment variables
- **Real-time Streaming**: Progressive suggestion display as tokens arrive from supported providers

### Performance & Reliability
- **High-Performance Rust Daemon**: Asynchronous processing with connection pooling and request batching
- **Smart Caching System**: LRU cache with TTL, context-aware invalidation, and intelligent cache warming
- **Comprehensive Error Recovery**: Circuit breaker pattern, automatic fallback, and graceful degradation
- **Shell-Based Daemon Management**: No systemd dependency - pure shell-based lifecycle management
- **Health Monitoring**: Periodic health checks with automatic recovery from failures
- **Resource Management**: Memory monitoring, garbage collection, and configurable resource limits
- **User-Space Installation**: No root privileges required - installs entirely in user directories

### Advanced Features
- **Multi-Source Coordination**: Intelligent merging of suggestions from AI, history, completion, and other sources
- **Configurable Strategy Priority**: Flexible positioning of AI strategy relative to existing strategies
- **Privacy Controls**: Configurable context sharing, command sanitization, and sensitive data filtering
- **Administrative Tools**: Built-in commands for diagnostics, recovery, and system monitoring
- **Debug Mode**: Comprehensive debugging and performance monitoring capabilities
- **Session-Based Lifecycle**: Automatic daemon sharing across multiple shell sessions
- **Intelligent Recovery**: Multi-strategy automated recovery without external services
- **Zero-Configuration Setup**: Works out-of-the-box with sensible defaults

## AI Providers

The AI Strategy Module supports multiple AI providers, allowing you to choose the best option for your needs, privacy requirements, and cost considerations.

### Supported Providers

| Provider | Type | Privacy | Cost | Performance | Models |
|----------|------|---------|------|-------------|--------|
| **OpenAI** | Cloud API | External | Pay-per-use | Excellent | GPT-3.5-turbo, GPT-4, GPT-4-turbo |
| **Ollama** | Local/Remote | Private | Free | Good | Llama2, CodeLlama, Mistral, Phi, etc. |
| **Anthropic** | Cloud API | External | Pay-per-use | Excellent | Claude-3-haiku, Claude-3-sonnet, Claude-3-opus |
| **Google Gemini** | Cloud API | External | Pay-per-use | Excellent | Gemini-pro, Gemini-pro-vision |

### Provider Comparison

#### OpenAI (Recommended for Cloud)
- ✅ **Excellent code completion quality**
- ✅ **Fast response times**
- ✅ **Streaming support**
- ✅ **Multiple model options**
- ❌ **Requires API key and billing**
- ❌ **Data sent to external service**

#### Ollama (Recommended for Privacy)
- ✅ **Completely private and offline**
- ✅ **No API costs**
- ✅ **Local and remote instances supported**
- ✅ **Multiple open-source models**
- ❌ **Requires local setup or remote server**
- ❌ **Generally slower than cloud APIs**

#### Anthropic Claude
- ✅ **High-quality responses**
- ✅ **Good at understanding context**
- ✅ **Streaming support**
- ❌ **Requires API key and billing**
- ❌ **Data sent to external service**

#### Google Gemini
- ✅ **Fast and accurate**
- ✅ **Competitive pricing**
- ✅ **Good code understanding**
- ❌ **Requires API key and billing**
- ❌ **Data sent to external service**

### Provider Selection Guide

**Choose OpenAI if:**
- You want the best overall performance
- You're comfortable with cloud APIs
- You need reliable streaming responses
- Cost is not a primary concern

**Choose Ollama if:**
- Privacy is your top priority
- You want to avoid API costs
- You have local compute resources
- You prefer open-source models

**Choose Anthropic if:**
- You want high-quality contextual understanding
- You prefer Claude's response style
- You're already using Anthropic services

**Choose Gemini if:**
- You want competitive performance at lower cost
- You're already in the Google ecosystem
- You need fast response times

### Multi-Provider Configuration

You can configure multiple providers simultaneously with automatic failover:

```toml
[providers]
primary = "openai"           # Primary provider
fallback = ["ollama", "anthropic"]  # Fallback order
local_only = false          # Set to true to only use local providers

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

[providers.gemini]
api_key = "AIza..."
model = "gemini-pro"
```

## Architecture

The system uses a modular architecture with two main components working together:

### 1. Rust Daemon (`zsh-ai-daemon`)
High-performance backend service that handles:
- **Multi-Provider API Communication**: Support for OpenAI, Ollama, Anthropic, and Gemini with streaming responses
- **Provider Management**: Automatic failover, health monitoring, and load balancing across providers
- **Intelligent Caching**: LRU cache with TTL, context-aware invalidation, and provider-specific caching
- **IPC Server**: Unix socket communication with connection limits and timeout handling
- **Configuration Management**: Runtime updates, validation, and migration support for multi-provider configs
- **Error Handling**: Circuit breaker pattern, retry logic, and provider-specific failure classification
- **Performance Monitoring**: Resource usage tracking and per-provider performance metrics
- **Security**: Multi-provider API key management, request validation, and privacy controls

### 2. Shell Integration (`zsh-ai-strategy.zsh`)
ZSH plugin that provides:
- **Strategy Integration**: Seamless integration with zsh-autosuggestions framework
- **Context Collection**: Command history, working directory, git status, and environment analysis
- **IPC Client**: Robust communication with daemon including retry logic and error recovery
- **Shell-Based Daemon Management**: Automatic daemon lifecycle without systemd dependency
- **Session Management**: Multi-session daemon sharing with proper cleanup
- **User-Space Installation**: Automatic setup in user directories with PATH management
- **Fallback System**: Automatic fallback to traditional suggestion strategies on failures
- **Multi-Source Coordination**: Intelligent merging of suggestions from multiple sources
- **Health Monitoring**: Comprehensive health checks and intelligent recovery
- **Administrative Interface**: Commands for diagnostics, recovery, and system control
- **Configuration Management**: Runtime configuration updates and validation

### Data Flow
```
User Input → Context Collection → Cache Check → Provider Selection → API Request → Response Processing → Suggestion Display
     ↓              ↓                ↓              ↓                ↓              ↓                ↓
Shell Plugin → Context Builder → Daemon Cache → Provider Manager → AI Provider → Response Parser → zsh-autosuggestions
                                                        ↓
                                            (OpenAI/Ollama/Anthropic/Gemini)
```

## Quick Start

### Prerequisites

- **Operating System**: Linux or macOS
- **Shell**: Zsh 5.0+ (zsh-autosuggestions will be installed automatically if needed)
- **Dependencies**: `jq` (JSON processor), `nc` (netcat)
- **Build Tools**: Rust toolchain 1.70+ (optional - for building from source)
- **API Access**: At least one of:
  - OpenAI API key with billing enabled
  - Local Ollama installation or remote Ollama server
  - Anthropic API key with billing enabled  
  - Google Gemini API key with billing enabled
- **Privileges**: No root access required - installs entirely in user space

### Installation

#### Option 1: Quick Testing (No Installation Required)

**Try before you install:**

```bash
# Clone and test immediately
git clone <repository-url>
cd ai-zsh-autosuggestions
source test-ai-strategy.zsh
ai_test_menu
```

This allows you to test all features without making any permanent changes to your system.

#### Option 2: Shell-Only Installation (Recommended)

**Zero-configuration setup with automatic daemon management:**

```bash
# Clone repository
git clone <repository-url>
cd ai-zsh-autosuggestions

# Run shell-only installer (no root required)
./scripts/install-shell-only.sh
```

**Features of shell-only installation:**
- ✅ No root privileges required
- ✅ Automatic zsh-autosuggestions detection and installation
- ✅ User-space daemon installation and management
- ✅ Automatic PATH configuration
- ✅ Shell-based daemon lifecycle (no systemd)
- ✅ Multi-session daemon sharing
- ✅ Automatic cleanup and recovery

#### Option 3: Manual Installation

1. **Clone and build**:
   ```bash
   git clone <repository-url>
   cd ai-zsh-autosuggestions
   cargo build --release
   ```

2. **Install daemon (user-space)**:
   ```bash
   mkdir -p ~/.local/bin
   cp target/release/zsh-ai-daemon ~/.local/bin/
   export PATH="$HOME/.local/bin:$PATH"
   ```

3. **Install shell integration**:
   ```bash
   # Add to your ~/.zshrc
   source /path/to/zsh-ai-strategy.zsh
   
   # Enable shell-based daemon management
   export ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START=true
   export ZSH_AUTOSUGGEST_AI_AUTO_INSTALL=true
   ```

#### Option 4: Traditional Installation (with systemd)

```bash
# Use traditional installer with systemd service
./scripts/install.sh
```

### Configuration

1. **Set API Keys** (choose one or more providers):
   ```bash
   # Add to ~/.zshrc or ~/.zshenv
   
   # OpenAI (recommended for cloud)
   export OPENAI_API_KEY="sk-your-api-key-here"
   
   # Anthropic Claude
   export ANTHROPIC_API_KEY="sk-ant-your-api-key-here"
   
   # Google Gemini
   export GEMINI_API_KEY="AIza-your-api-key-here"
   
   # Ollama (local - no API key needed)
   # Just install Ollama: curl -fsSL https://ollama.ai/install.sh | sh
   ```

2. **Configure Strategy** (add to ~/.zshrc):
   ```bash
   # Enable AI suggestions
   export ZSH_AUTOSUGGEST_AI_ENABLED=true
   
   # Set strategy priority (AI first, then fallbacks)
   export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
   
   # Optional: Configure provider preferences
   export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="openai"
   export ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="ollama,anthropic"
   
   # Optional: Configure behavior
   export ZSH_AUTOSUGGEST_AI_TIMEOUT=2
   export ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
   ```

3. **Optional: Create Configuration File**:
   ```bash
   mkdir -p ~/.config/zsh-ai-daemon
   cp config.example.toml ~/.config/zsh-ai-daemon/config.toml
   # Edit configuration as needed - see Multi-Provider Setup section
   ```

4. **Restart Shell**:
   ```bash
   exec zsh
   ```

## Configuration Options

### Essential Settings

| Variable | Description | Default | Example |
|----------|-------------|---------|---------|
| `OPENAI_API_KEY` | OpenAI API key (required) | - | `sk-abc123...` |
| `ZSH_AUTOSUGGEST_AI_ENABLED` | Enable/disable AI suggestions | `true` | `false` |
| `ZSH_AUTOSUGGEST_STRATEGY` | Strategy priority order | `(ai history completion)` | `(history ai completion)` |

### Performance Tuning

| Variable | Description | Default | Range |
|----------|-------------|---------|-------|
| `ZSH_AUTOSUGGEST_AI_TIMEOUT` | Request timeout (seconds) | `2` | `1-10` |
| `ZSH_AI_CACHE_SIZE_MB` | Cache size in MB | `100` | `10-500` |
| `ZSH_AUTOSUGGEST_AI_CACHE_TTL` | Cache TTL (seconds) | `3600` | `300-86400` |
| `ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH` | Minimum prefix length | `2` | `1-5` |

### Privacy & Security

| Variable | Description | Default |
|----------|-------------|---------|
| `ZSH_AUTOSUGGEST_AI_SHARE_HISTORY` | Include command history | `true` |
| `ZSH_AUTOSUGGEST_AI_SHARE_ENV` | Include environment variables | `false` |
| `ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS` | Filter sensitive commands | `true` |
| `ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS` | Patterns to exclude | `("*password*" "*secret*" "*token*")` |

### Advanced Features

| Variable | Description | Default |
|----------|-------------|---------|
| `ZSH_AUTOSUGGEST_AI_MULTI_SOURCE` | Enable multi-source suggestions | `false` |
| `ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR` | Fallback on errors | `true` |
| `ZSH_AUTOSUGGEST_AI_DEBUG` | Enable debug mode | `false` |

### Multi-Provider Configuration

| Variable | Description | Default | Example |
|----------|-------------|---------|---------|
| `ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER` | Primary AI provider | `openai` | `ollama` |
| `ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS` | Fallback providers (comma-separated) | `history,completion` | `ollama,anthropic,gemini` |
| `ZSH_AUTOSUGGEST_AI_LOCAL_ONLY` | Only use local providers | `false` | `true` |
| `ZSH_AUTOSUGGEST_AI_PROVIDER_TIMEOUT` | Per-provider timeout | `2` | `5` |

## Multi-Provider Setup

### OpenAI Setup

**Prerequisites:**
- OpenAI account with billing enabled
- API key from https://platform.openai.com/api-keys

**Configuration:**
```bash
# Environment variable
export OPENAI_API_KEY="sk-your-openai-key-here"

# Or in config file (~/.config/zsh-ai-daemon/config.toml)
[providers.openai]
api_key = "sk-your-openai-key-here"
base_url = "https://api.openai.com/v1"  # Default
model = "gpt-3.5-turbo"                 # Recommended for speed/cost
# model = "gpt-4"                       # Better quality, higher cost
max_tokens = 100
temperature = 0.3
```

**Models Available:**
- `gpt-3.5-turbo` - Fast, cost-effective (recommended)
- `gpt-4` - Higher quality, more expensive
- `gpt-4-turbo` - Latest GPT-4 with better performance

### Ollama Setup (Local AI)

**Prerequisites:**
- Ollama installed locally or access to remote Ollama server

**Local Installation:**
```bash
# Install Ollama
curl -fsSL https://ollama.ai/install.sh | sh

# Pull a code-focused model
ollama pull codellama:7b
# or
ollama pull llama2:7b
ollama pull mistral:7b
ollama pull phi:2.7b
```

**Configuration:**
```bash
# No API key needed for local Ollama
# Configure in config file (~/.config/zsh-ai-daemon/config.toml)
[providers.ollama]
base_url = "http://localhost:11434"  # Default local
model = "codellama:7b"               # Recommended for code
is_local = true
timeout = 30                         # Longer timeout for local processing

# For remote Ollama server:
# base_url = "http://your-server:11434"
# is_local = false
```

**Recommended Models for Shell Commands:**
- `codellama:7b` - Best for code and shell commands
- `llama2:7b` - Good general purpose
- `mistral:7b` - Fast and efficient
- `phi:2.7b` - Lightweight, good for simple commands

### Anthropic Claude Setup

**Prerequisites:**
- Anthropic account with billing enabled
- API key from https://console.anthropic.com/

**Configuration:**
```bash
# Environment variable
export ANTHROPIC_API_KEY="sk-ant-your-anthropic-key-here"

# Or in config file (~/.config/zsh-ai-daemon/config.toml)
[providers.anthropic]
api_key = "sk-ant-your-anthropic-key-here"
model = "claude-3-haiku-20240307"    # Fast and cost-effective
# model = "claude-3-sonnet-20240229" # Balanced performance
# model = "claude-3-opus-20240229"   # Highest quality
max_tokens = 100
```

**Models Available:**
- `claude-3-haiku-20240307` - Fastest, most cost-effective
- `claude-3-sonnet-20240229` - Balanced performance and cost
- `claude-3-opus-20240229` - Highest quality, most expensive

### Google Gemini Setup

**Prerequisites:**
- Google Cloud account or Google AI Studio access
- API key from https://makersuite.google.com/app/apikey

**Configuration:**
```bash
# Environment variable
export GEMINI_API_KEY="AIza-your-gemini-key-here"

# Or in config file (~/.config/zsh-ai-daemon/config.toml)
[providers.gemini]
api_key = "AIza-your-gemini-key-here"
model = "gemini-pro"                 # Recommended
max_tokens = 100
```

**Models Available:**
- `gemini-pro` - High-quality text generation
- `gemini-pro-vision` - Multimodal (text + images)

### Multi-Provider Configuration Examples

#### Privacy-First Setup (Local Only)
```toml
[providers]
primary = "ollama"
fallback = []  # No fallbacks to external services
local_only = true

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
```

#### Balanced Setup (Cloud + Local Fallback)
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

#### Cost-Optimized Setup
```toml
[providers]
primary = "ollama"      # Free local processing
fallback = ["gemini"]   # Competitive cloud pricing
local_only = false

[providers.ollama]
base_url = "http://localhost:11434"
model = "phi:2.7b"      # Lightweight model
is_local = true

[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro"
```

#### High-Performance Setup
```toml
[providers]
primary = "openai"
fallback = ["anthropic", "gemini"]
local_only = false

[providers.openai]
api_key = "sk-..."
model = "gpt-4-turbo"   # Latest and fastest

[providers.anthropic]
api_key = "sk-ant-..."
model = "claude-3-sonnet-20240229"

[providers.gemini]
api_key = "AIza-..."
model = "gemini-pro"
```

### Provider Management Commands

```bash
# List available providers
zsh_ai_list_providers

# Check provider health
zsh_ai_check_provider openai
zsh_ai_check_provider ollama

# Switch primary provider
zsh_ai_switch_provider ollama

# Test specific provider
zsh_ai_test_provider anthropic

# Show provider status
zsh_ai_provider_status
```

### Troubleshooting Multi-Provider Setup

#### Provider Not Working
```bash
# Check provider configuration
zsh_ai_provider_status

# Test specific provider
zsh_ai_test_provider openai

# Check API key
echo $OPENAI_API_KEY | cut -c1-10

# Verify configuration file
cat ~/.config/zsh-ai-daemon/config.toml
```

#### Ollama Issues
```bash
# Check if Ollama is running
ollama list

# Start Ollama service
ollama serve

# Pull required model
ollama pull codellama:7b

# Test Ollama directly
curl http://localhost:11434/api/generate -d '{
  "model": "codellama:7b",
  "prompt": "git checkout",
  "stream": false
}'
```

#### API Key Issues
```bash
# Verify API keys are set
env | grep -E "(OPENAI|ANTHROPIC|GEMINI)_API_KEY"

# Test API connectivity
zsh_ai_test_provider openai
zsh_ai_test_provider anthropic
zsh_ai_test_provider gemini
```

#### Failover Not Working
```bash
# Check failover configuration
zsh_ai_status | grep -A 10 "Provider"

# Test failover manually
zsh_ai_test_failover

# Enable debug mode to see provider switching
zsh_ai_debug
```

## Usage

### Basic Usage

Once configured, AI suggestions work automatically as you type:

```bash
$ git che<TAB>
# AI suggests: git checkout main

$ docker run -it ubuntu:<TAB>
# AI suggests: docker run -it ubuntu:latest /bin/bash

$ kubectl get po<TAB>
# AI suggests: kubectl get pods --all-namespaces
```

### How It Works

1. **Context Collection**: Analyzes current directory, command history, git status
2. **Cache Check**: Looks for cached suggestions based on context
3. **AI Query**: Requests suggestion from OpenAI API if cache miss
4. **Streaming Display**: Shows suggestions progressively as they arrive
5. **Fallback**: Uses traditional strategies if AI fails

### Administrative Commands

| Command | Description |
|---------|-------------|
| `zsh_ai_status` | Show comprehensive system status including all providers |
| `zsh_ai_test` | Test AI functionality and connectivity for all providers |
| `zsh_ai_list_providers` | List all configured providers and their status |
| `zsh_ai_switch_provider <provider>` | Switch primary provider at runtime |
| `zsh_ai_test_provider <provider>` | Test specific provider connectivity |
| `zsh_ai_check_provider <provider>` | Check health of specific provider |
| `zsh_ai_provider_status` | Show detailed status of all providers |
| `zsh_ai_test_failover` | Test provider failover functionality |
| `zsh_ai_recover` | Manually trigger recovery process |
| `zsh_ai_recover_enhanced` | Enhanced recovery with intelligent strategies |
| `zsh_ai_health_check` | Comprehensive health check |
| `zsh_ai_diagnostics` | Generate detailed diagnostics report |
| `zsh_ai_reset` | Reset system to initial state |
| `zsh_ai_debug` | Enable debug mode |
| `zsh_ai_help` | Show help information |

### Example Workflow

```bash
# Quick testing without installation (recommended for first-time users)
$ source test-ai-strategy.zsh
$ ai_test_menu  # Interactive testing experience with provider selection

# Or for installed systems:
# Check system status (includes all providers)
$ zsh_ai_status

# List available providers
$ zsh_ai_list_providers

# Test all providers
$ zsh_ai_test

# Test specific provider
$ zsh_ai_test_provider ollama

# Switch to different provider
$ zsh_ai_switch_provider anthropic

# Check provider health
$ zsh_ai_provider_status

# Try some commands to see AI suggestions
$ git <TAB>      # Uses primary provider
$ docker <TAB>   # Falls back if primary fails
$ kubectl <TAB>  # Intelligent provider selection

# Test failover functionality
$ zsh_ai_test_failover

# Enhanced recovery if needed
$ zsh_ai_recover_enhanced
```

## On-Demand Testing

### Quick Testing Without Installation

Want to try the AI strategy without installing anything permanently? Use the on-demand testing script:

```bash
# Clone the repository
git clone <repository-url>
cd ai-zsh-autosuggestions

# Source the testing script (no installation required)
source test-ai-strategy.zsh

# Start interactive testing
ai_test_menu
```

**Features of the testing script:**
- ✅ **Zero Installation**: No permanent changes to your system
- ✅ **Automatic Setup**: Detects and installs dependencies temporarily
- ✅ **Interactive Menu**: Guided testing experience with multiple options
- ✅ **Session Isolation**: Doesn't affect your permanent shell configuration
- ✅ **Easy Cleanup**: Restores original settings when done
- ✅ **Comprehensive Testing**: Validation, benchmarking, and comparison tools

### Testing Features

The `test-ai-strategy.zsh` script provides comprehensive testing capabilities:

**Interactive Testing Menu (`ai_test_menu`):**
1. **Interactive Demo** - Guided testing with example commands
2. **Comparison Test** - AI vs traditional suggestions side-by-side
3. **Performance Benchmark** - Measure response times and efficiency
4. **Configuration Testing** - Test different AI settings and models
5. **System Status** - Check current system health and configuration
6. **Health Check** - Comprehensive diagnostics and validation
7. **Session Management** - View session status and rollback options

**Available Commands:**
```bash
ai_test_demo          # Guided demo with example commands
ai_test_compare       # Compare AI vs traditional suggestions
ai_test_benchmark     # Performance benchmarking
ai_test_models        # Test different AI configurations
ai_test_validate      # Run comprehensive validation tests
ai_test_report        # Generate detailed test report
ai_test_compatibility # Check system compatibility
ai_test_status        # Show test session status
ai_test_rollback      # Rollback to original configuration
ai_test_cleanup       # End testing session and restore settings
```

**Session Management:**
- **Isolated Environment**: Testing runs in isolation without affecting permanent settings
- **Visual Indicators**: Prompt shows `[AI-TEST]` when testing mode is active
- **Automatic Cleanup**: Restores original configuration on exit
- **Rollback Support**: Can restore settings at any time during testing

### Testing Workflow

```bash
# 1. Start testing session
source test-ai-strategy.zsh

# 2. Run interactive menu for guided experience
ai_test_menu

# 3. Or run specific tests
ai_test_validate      # Check if everything works
ai_test_demo          # Try example commands
ai_test_compare       # See AI vs traditional suggestions
ai_test_benchmark     # Measure performance

# 4. Generate report for troubleshooting
ai_test_report

# 5. Clean up when done
ai_test_cleanup
```

## Shell-Based Daemon Management

### No systemd Dependency

The AI Strategy Module now features comprehensive shell-based daemon management that works without systemd or any external service management:

**Key Features:**
- ✅ **Pure Shell Implementation**: No systemd, launchd, or other service managers required
- ✅ **User-Space Only**: No root privileges needed for installation or operation
- ✅ **Automatic Lifecycle**: Daemon starts/stops automatically with shell sessions
- ✅ **Multi-Session Sharing**: Single daemon shared across multiple shell instances
- ✅ **Intelligent Recovery**: Automatic restart and recovery without external monitoring
- ✅ **Clean Shutdown**: Proper cleanup when last shell session exits

### Daemon Lifecycle Management

```bash
# Daemon starts automatically when shell loads (if AI is enabled)
$ source ~/.zshrc
# → Daemon automatically starts in background

# Multiple shells share the same daemon
$ zsh  # New shell session
# → Connects to existing daemon

# Daemon monitors its own health
# → Automatic restart on failures
# → Background health checks every 30 seconds
# → Intelligent recovery strategies

# Clean shutdown when last session exits
$ exit
# → Daemon shuts down gracefully if no other sessions
```

### Session Management

The system intelligently manages daemon sessions:

- **Session Registration**: Each shell session registers with the daemon
- **Reference Counting**: Daemon tracks active sessions
- **Automatic Cleanup**: Daemon shuts down when last session exits
- **Orphan Detection**: Automatic cleanup of orphaned processes
- **Crash Recovery**: Automatic restart if daemon crashes

### Health Monitoring & Recovery

Comprehensive health monitoring without external services:

```bash
# Automatic health monitoring (every 5 minutes)
# - Process health checks
# - Socket connectivity tests
# - API responsiveness verification
# - Configuration validation
# - Resource usage monitoring

# Intelligent recovery strategies (automatic):
# 1. File cleanup (stale sockets, locks, PIDs)
# 2. Connection reset
# 3. Daemon restart
# 4. Configuration rebuild
# 5. Full system reset

# Manual health operations:
$ zsh_ai_health_check      # Comprehensive health check
$ zsh_ai_recover_enhanced  # Intelligent recovery
$ zsh_ai_diagnostics       # Detailed system report
```

### User-Space Installation

Complete user-space installation with automatic setup:

```bash
# Installation directories (no root required):
~/.local/bin/zsh-ai-daemon           # Daemon binary
~/.config/zsh-ai-daemon/config.toml  # Configuration
~/.cache/zsh-ai-daemon/              # Cache and logs

# Automatic PATH management:
# - Adds ~/.local/bin to PATH
# - Updates shell configuration files
# - Works across shell restarts

# Automatic dependency detection:
# - Detects existing zsh-autosuggestions
# - Installs if missing (with permission)
# - Configures integration automatically
```

### Configuration for Shell-Based Management

```bash
# Enable automatic daemon management (default)
export ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START=true

# Enable background monitoring (default)
export ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_ENABLED=true

# Configure monitoring interval (seconds)
export ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_INTERVAL=30

# Enable automatic installation features
export ZSH_AUTOSUGGEST_AI_AUTO_INSTALL=true
export ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT=true

# User-space directories
export ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR="$HOME/.local/bin"
export ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
```

### Uninstallation

Clean removal with dedicated uninstaller:

```bash
# Run uninstaller
./scripts/uninstall-shell-only.sh

# What gets removed:
# - Daemon binary and processes
# - Configuration and cache directories  
# - Shell integration from ~/.zshrc
# - PATH modifications
# - Temporary files and sockets

# Automatic cleanup:
# - Stops running daemon processes
# - Removes all installed files
# - Restores shell configuration
# - Creates backup files for safety
```

## Privacy and Security

### Data Protection

- **Local Caching Only**: Suggestions cached locally, never in the cloud
- **Configurable Context Sharing**: Choose exactly what information to share
- **Command Sanitization**: Automatic filtering of sensitive command patterns
- **Pattern Exclusion**: Configurable patterns to exclude from context
- **Size Limits**: Request and context size limits prevent data leakage
- **Secure API Key Handling**: Keys stored securely with proper validation

### Privacy Controls

```bash
# Disable history sharing
export ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=false

# Disable environment variable sharing
export ZSH_AUTOSUGGEST_AI_SHARE_ENV=false

# Enable command sanitization (default)
export ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true

# Add custom exclude patterns
export ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=(
    "*password*" "*secret*" "*token*" "*key*" 
    "*ssh*" "*gpg*" "*mycompany*"
)

# Limit context size
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=500
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5
```

### What Gets Shared

**By Default**:
- Current command prefix
- Current working directory
- Recent command history (sanitized)
- Git repository status (branch, changes)

**Never Shared**:
- Environment variables (unless explicitly enabled)
- Full file contents
- Sensitive command arguments (passwords, tokens, keys)
- Commands matching exclude patterns

**Configurable**:
- History depth and content
- Environment variable inclusion
- Context size limits
- Exclude patterns

## Testing

### Running Tests

```bash
# Run Rust unit tests
cargo test

# Run integration tests
cargo test --test integration

# Run shell script tests
./tests/run_tests.sh

# Run end-to-end tests
./tests/e2e/test_complete_workflow.bats
```

### Test Coverage

The project includes comprehensive testing:

- **Unit Tests**: Core Rust daemon functionality
- **Integration Tests**: IPC communication and API interaction
- **Shell Tests**: zsh integration and strategy behavior
- **End-to-End Tests**: Complete workflow validation
- **Performance Tests**: Response time and resource usage benchmarks

### Manual Testing

```bash
# Test basic functionality
zsh_ai_test

# Test with debug output
zsh_ai_debug
git <TAB>  # Try some commands

# Test error recovery
pkill zsh-ai-daemon  # Kill daemon
git <TAB>  # Should fallback gracefully
zsh_ai_recover  # Should restore functionality
```

## Troubleshooting

### Quick Diagnostics

```bash
# Check system status (includes daemon health)
zsh_ai_status

# Comprehensive health check
zsh_ai_health_check

# Detailed diagnostics report
zsh_ai_diagnostics

# Test functionality
zsh_ai_test

# Enhanced recovery
zsh_ai_recover_enhanced

# Enable debug mode
zsh_ai_debug
```

### Common Issues

| Issue | Symptoms | Solution |
|-------|----------|----------|
| **No AI suggestions** | Only traditional suggestions appear | Check `zsh_ai_status`, verify API keys, test providers with `zsh_ai_test` |
| **Provider not working** | Specific provider fails | Use `zsh_ai_test_provider <name>`, check API key, verify configuration |
| **Slow responses** | Long delays before suggestions | Try different provider, increase cache size, reduce timeout |
| **Failover not working** | No fallback when primary fails | Check `zsh_ai_provider_status`, test with `zsh_ai_test_failover` |
| **Ollama not responding** | Local provider fails | Check `ollama list`, ensure service running, verify model pulled |
| **High memory usage** | System becomes slow | Reduce cache size, limit context size, restart daemon |
| **Daemon crashes** | Connection errors, no responses | Check logs, restart daemon, verify dependencies |

### Detailed Troubleshooting

#### AI Suggestions Not Working

1. **Check Configuration**:
   ```bash
   echo $ZSH_AUTOSUGGEST_AI_ENABLED  # Should be 'true'
   echo $ZSH_AUTOSUGGEST_STRATEGY    # Should include 'ai'
   
   # Check API keys
   echo $OPENAI_API_KEY | cut -c1-10      # Should show key prefix
   echo $ANTHROPIC_API_KEY | cut -c1-10   # Should show key prefix
   echo $GEMINI_API_KEY | cut -c1-10      # Should show key prefix
   ```

2. **Verify Daemon and Providers**:
   ```bash
   ps aux | grep zsh-ai-daemon  # Should show running process
   ls -la /tmp/zsh-ai-daemon.sock  # Should exist
   
   # Check provider status
   zsh_ai_provider_status
   zsh_ai_list_providers
   ```

3. **Test Connectivity**:
   ```bash
   zsh_ai_test  # Should pass all tests for all providers
   
   # Test specific providers
   zsh_ai_test_provider openai
   zsh_ai_test_provider ollama
   zsh_ai_test_provider anthropic
   zsh_ai_test_provider gemini
   ```

#### Performance Issues

1. **Check Cache Performance**:
   ```bash
   zsh_ai_status | grep -A 5 "Cache"
   # Look for hit ratio and response times
   ```

2. **Optimize Settings**:
   ```bash
   # Increase cache for better hit ratio
   export ZSH_AI_CACHE_SIZE_MB=200
   
   # Reduce timeout for faster fallback
   export ZSH_AUTOSUGGEST_AI_TIMEOUT=1
   
   # Limit context to reduce API call size
   export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5
   ```

#### Error Recovery

The system includes comprehensive automatic recovery mechanisms:

- **Health Monitoring**: Continuous health checks with intelligent recovery
- **Multi-Strategy Recovery**: File cleanup, connection reset, daemon restart, full reset
- **Circuit Breaker**: Disables API calls during outages
- **Graceful Fallback**: Falls back to traditional suggestions
- **Automatic Restart**: Restarts daemon on failures with cooldown protection
- **Session Management**: Proper cleanup of orphaned processes and sessions

#### Multi-Provider Troubleshooting

**Provider-Specific Issues:**

```bash
# Check which providers are configured
zsh_ai_list_providers

# Test each provider individually
zsh_ai_test_provider openai
zsh_ai_test_provider ollama
zsh_ai_test_provider anthropic
zsh_ai_test_provider gemini

# Check provider health
zsh_ai_check_provider openai

# View detailed provider status
zsh_ai_provider_status
```

**Ollama-Specific Issues:**

```bash
# Check if Ollama is running
ollama list
ps aux | grep ollama

# Start Ollama if not running
ollama serve &

# Check available models
ollama list

# Pull recommended model if missing
ollama pull codellama:7b

# Test Ollama directly
curl http://localhost:11434/api/generate -d '{
  "model": "codellama:7b",
  "prompt": "git checkout",
  "stream": false
}'
```

**API Key Issues:**

```bash
# Check if API keys are set
env | grep -E "(OPENAI|ANTHROPIC|GEMINI)_API_KEY"

# Verify API key format
echo $OPENAI_API_KEY | grep -E "^sk-[a-zA-Z0-9]{48}$"
echo $ANTHROPIC_API_KEY | grep -E "^sk-ant-[a-zA-Z0-9-]{95}$"
echo $GEMINI_API_KEY | grep -E "^AIza[a-zA-Z0-9_-]{35}$"

# Test API connectivity
curl -H "Authorization: Bearer $OPENAI_API_KEY" \
     https://api.openai.com/v1/models
```

**Failover Issues:**

```bash
# Test failover functionality
zsh_ai_test_failover

# Check failover configuration
grep -A 5 "fallback" ~/.config/zsh-ai-daemon/config.toml

# Manually trigger failover
zsh_ai_switch_provider ollama  # Switch to backup provider
```

#### Manual Recovery

```bash
# Enhanced intelligent recovery (recommended)
zsh_ai_recover_enhanced

# Traditional recovery
zsh_ai_recover

# Full system reset
zsh_ai_reset

# Check recovery status
zsh_ai_status

# Detailed diagnostics
zsh_ai_diagnostics
```

### Debug Mode

Enable comprehensive debugging:

```bash
# Enable debug output
zsh_ai_debug

# Try commands to see debug info
git <TAB>
docker <TAB>

# Disable when done
zsh_ai_debug_off
```

### Getting Help

1. **Check Documentation**: See [docs/](docs/) directory
2. **Run Diagnostics**: Use `zsh_ai_status` for system info
3. **Enable Debug**: Use `zsh_ai_debug` for detailed output
4. **Report Issues**: Include output from `zsh_ai_status`

## Development

### Project Structure

```
├── src/                          # Rust daemon source code
│   ├── main.rs                   # Daemon entry point and server loop
│   ├── lib.rs                    # Library exports and module declarations
│   ├── types.rs                  # Data structures and IPC message types
│   ├── config.rs                 # Configuration management and validation
│   ├── api.rs                    # OpenAI API client with streaming support
│   ├── cache.rs                  # LRU caching system with TTL
│   ├── ipc.rs                    # Unix socket IPC server
│   └── privacy.rs                # Privacy filtering and security
├── zsh-ai-strategy.zsh           # Shell integration and strategy implementation
├── zsh-ai-autosuggestions.zsh    # Main plugin entry point
├── config.example.toml           # Example configuration file
├── Cargo.toml                    # Rust dependencies and metadata
├── tests/                        # Test suites
│   ├── integration/              # Integration tests
│   ├── e2e/                      # End-to-end tests
│   └── run_tests.sh              # Test runner script
├── docs/                         # Comprehensive documentation
│   ├── INSTALLATION.md           # Detailed installation guide
│   ├── CONFIGURATION.md          # Complete configuration reference
│   ├── TROUBLESHOOTING.md        # Troubleshooting guide
│   ├── DEVELOPMENT.md            # Developer guide
│   └── FAQ.md                    # Frequently asked questions
├── scripts/                      # Installation and utility scripts
│   ├── install-shell-only.sh    # Shell-only installer (no systemd)
│   ├── uninstall-shell-only.sh  # Clean uninstaller for shell-only setup
│   └── install.sh                # Traditional installer (with systemd)
└── systemd/                      # Service files for daemon management (optional)
```

### Building and Development

```bash
# Development build with debug symbols
cargo build

# Optimized release build
cargo build --release

# Run all tests
cargo test

# Run with debug logging
RUST_LOG=debug cargo run -- --debug --socket /tmp/zsh-ai-daemon-dev.sock

# Watch for changes and rebuild
cargo install cargo-watch
cargo watch -x 'run -- --debug'

# Code formatting and linting
cargo fmt
cargo clippy

# Security audit
cargo audit
```

### Development Workflow

1. **Setup Development Environment**:
   ```bash
   # Install development dependencies
   cargo install cargo-watch cargo-audit cargo-tarpaulin
   
   # Install shell testing framework
   git clone https://github.com/bats-core/bats-core.git
   cd bats-core && sudo ./install.sh /usr/local
   ```

2. **Run Development Server**:
   ```bash
   # Start daemon with auto-reload
   cargo watch -x 'run -- --debug --socket /tmp/zsh-ai-daemon-dev.sock'
   
   # In another terminal, test shell integration
   export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/zsh-ai-daemon-dev.sock"
   source zsh-ai-strategy.zsh
   ```

3. **Testing**:
   ```bash
   # Run Rust tests
   cargo test
   
   # Run shell tests
   ./tests/run_tests.sh
   
   # Run specific test
   cargo test test_cache_operations
   ```

## Documentation

Comprehensive documentation is available in the `docs/` directory:

| Document | Description |
|----------|-------------|
| **[Installation Guide](docs/INSTALLATION.md)** | Detailed installation instructions, prerequisites, and setup |
| **[Configuration Guide](docs/CONFIGURATION.md)** | Complete configuration reference and tuning guide |
| **[Troubleshooting Guide](docs/TROUBLESHOOTING.md)** | Common issues, solutions, and debugging techniques |
| **[Developer Guide](docs/DEVELOPMENT.md)** | Development setup, architecture, and contribution guidelines |
| **[FAQ](docs/FAQ.md)** | Frequently asked questions and answers |

### Quick Reference

- **Installation**: See [Quick Start](#quick-start) section above
- **Configuration**: Check [Configuration Options](#configuration-options)
- **Troubleshooting**: Use `zsh_ai_status` and `zsh_ai_test` commands
- **API Reference**: Administrative commands listed in [Usage](#usage) section

## Performance

### Benchmarks

| Metric | Performance | Notes |
|--------|-------------|-------|
| **Cache Hit Response** | < 5ms | Nearly instant for cached suggestions |
| **API Response** | 200-2000ms | Depends on network and API load |
| **Fallback Response** | < 10ms | Fast fallback to traditional strategies |
| **Memory Usage** | 20-100MB | Configurable cache size |
| **Cache Hit Ratio** | 60-90% | After warm-up period |
| **Startup Time** | < 1s | Daemon initialization (automatic with shell-based management) |

### Cost Estimation

API usage costs by provider (approximate monthly costs):

| Provider | Light (<100 req/day) | Moderate (100-500 req/day) | Heavy (500+ req/day) |
|----------|---------------------|---------------------------|---------------------|
| **OpenAI GPT-3.5** | $1-3 | $3-10 | $10-30 |
| **OpenAI GPT-4** | $3-10 | $10-30 | $30-100 |
| **Anthropic Claude-3-Haiku** | $1-2 | $2-8 | $8-25 |
| **Anthropic Claude-3-Sonnet** | $2-5 | $5-15 | $15-50 |
| **Google Gemini Pro** | $1-2 | $2-7 | $7-20 |
| **Ollama (Local)** | **FREE** | **FREE** | **FREE** |

**Cost Control Strategies**:
- **Use Ollama for free local processing** - No API costs
- **Intelligent caching** reduces API calls by 60-90%
- **Provider failover** - Use free/cheap providers as fallbacks
- **Automatic daemon management** prevents resource waste
- **Configurable request timeouts** prevent runaway costs
- **Context size limits** control request costs
- **Usage monitoring and alerts**
- **Fallback to free traditional suggestions**

**Cost Optimization Tips**:
```bash
# Use Ollama as primary for zero cost
export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="ollama"
export ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="openai"

# Use cheaper models
export ZSH_AUTOSUGGEST_AI_OPENAI_MODEL="gpt-3.5-turbo"
export ZSH_AUTOSUGGEST_AI_ANTHROPIC_MODEL="claude-3-haiku-20240307"

# Increase cache to reduce API calls
export ZSH_AI_CACHE_SIZE_MB=200
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200
```

### Optimization Tips

```bash
# Increase cache hit ratio
export ZSH_AI_CACHE_SIZE_MB=200
export ZSH_AUTOSUGGEST_AI_CACHE_TTL=7200

# Reduce API calls
export ZSH_AUTOSUGGEST_AI_TIMEOUT=1
export ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=3

# Limit context size
export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5
export ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=500
```

## Contributing

We welcome contributions! Please see our [Developer Guide](docs/DEVELOPMENT.md) for comprehensive information.

### Quick Start for Contributors

```bash
# Fork and clone
git clone https://github.com/your-username/ai-zsh-autosuggestions.git
cd ai-zsh-autosuggestions

# Setup development environment
cargo build
cargo test
./tests/run_tests.sh

# Create feature branch
git checkout -b feature/your-feature

# Make changes and test
# ... implement your feature ...
cargo test
./tests/run_tests.sh

# Submit pull request
git commit -m "feat: add your feature"
git push origin feature/your-feature
```

### Contribution Guidelines

- **Code Style**: Follow `rustfmt` and `clippy` recommendations
- **Testing**: Add tests for new features and bug fixes
- **Documentation**: Update relevant documentation
- **Commit Messages**: Use conventional commit format
- **Pull Requests**: Include clear description and test results

### Areas for Contribution

- **Performance Optimization**: Cache improvements, API efficiency
- **New Features**: Additional AI providers, enhanced context collection
- **Platform Support**: Windows support, additional shells
- **Documentation**: Examples, tutorials, translations
- **Testing**: Additional test coverage, performance benchmarks

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- **[zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions)** - The excellent plugin this extends
- **[OpenAI](https://openai.com)** - AI API provider
- **[Rust Community](https://www.rust-lang.org/community)** - Amazing tools and libraries
- **Contributors** - All developers who help improve this project
- **Users** - Community feedback and testing

## Support

| Resource | Description | Link |
|----------|-------------|------|
| 📖 **Documentation** | Comprehensive guides and references | [docs/](docs/) |
| 🐛 **Bug Reports** | Report issues and bugs | [GitHub Issues](https://github.com/your-repo/issues) |
| 💡 **Feature Requests** | Suggest new features | [GitHub Discussions](https://github.com/your-repo/discussions) |
| 💬 **Community** | Join discussions and get help | [Community Forum] |
| 📧 **Contact** | Direct contact with maintainers | [maintainer@example.com] |

### Getting Help

1. **Check Documentation**: Start with [docs/](docs/) directory
2. **Search Issues**: Look for existing solutions in GitHub issues
3. **Run Diagnostics**: Use `zsh_ai_status` for system information
4. **Enable Debug**: Use `zsh_ai_debug` for detailed troubleshooting
5. **Report Issues**: Include output from diagnostic commands

---

**Made with ❤️ by the AI ZSH Autosuggestions Team**

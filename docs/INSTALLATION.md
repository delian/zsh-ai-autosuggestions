# Installation Guide

This guide provides detailed instructions for installing and configuring the AI Strategy Module for zsh-autosuggestions.

## Prerequisites

### System Requirements

- **Operating System**: Linux or macOS
- **Shell**: Zsh (version 5.0 or later)
- **Rust**: Version 1.70 or later (for building from source)
- **Memory**: At least 100MB available RAM for the daemon
- **Network**: Internet connection for OpenAI API access

### Required Dependencies

1. **zsh-autosuggestions plugin**

   ```bash
   # Install via package manager (recommended)
   # Ubuntu/Debian:
   sudo apt install zsh-autosuggestions

   # macOS with Homebrew:
   brew install zsh-autosuggestions

   # Or install manually:
   git clone https://github.com/zsh-users/zsh-autosuggestions ~/.zsh/zsh-autosuggestions
   ```

2. **jq (JSON processor)**

   ```bash
   # Ubuntu/Debian:
   sudo apt install jq

   # macOS:
   brew install jq

   # CentOS/RHEL:
   sudo yum install jq
   ```

3. **netcat (nc)**

   ```bash
   # Usually pre-installed, but if needed:
   # Ubuntu/Debian:
   sudo apt install netcat-openbsd

   # macOS:
   brew install netcat
   ```

4. **Rust toolchain** (for building from source)
   ```bash
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   source ~/.cargo/env
   ```

### OpenAI API Access

1. **Create OpenAI Account**: Sign up at [OpenAI](https://openai.com)
2. **Generate API Key**: Go to API Keys section and create a new key
3. **Set Usage Limits**: Configure billing limits to control costs

## Installation Methods

### Method 1: Binary Installation (Recommended)

1. **Download Pre-built Binary** (if available):

   ```bash
   # Download from releases page
   wget https://github.com/your-repo/releases/latest/download/zsh-ai-daemon-linux-x64.tar.gz
   tar -xzf zsh-ai-daemon-linux-x64.tar.gz
   sudo mv zsh-ai-daemon /usr/local/bin/
   sudo chmod +x /usr/local/bin/zsh-ai-daemon
   ```

2. **Install Shell Integration**:
   ```bash
   # Download shell script
   wget https://raw.githubusercontent.com/your-repo/main/zsh-ai-strategy.zsh
   mkdir -p ~/.config/zsh-ai
   mv zsh-ai-strategy.zsh ~/.config/zsh-ai/
   ```

### Method 2: Build from Source

1. **Clone Repository**:

   ```bash
   git clone https://github.com/your-repo/ai-zsh-autosuggestions.git
   cd ai-zsh-autosuggestions
   ```

2. **Build Daemon**:

   ```bash
   # Debug build (for development)
   cargo build

   # Release build (recommended for production)
   cargo build --release
   ```

3. **Install Binary**:

   ```bash
   # Install to system location
   sudo cp target/release/zsh-ai-daemon /usr/local/bin/

   # Or install to user location
   mkdir -p ~/.local/bin
   cp target/release/zsh-ai-daemon ~/.local/bin/
   # Ensure ~/.local/bin is in your PATH
   ```

4. **Install Shell Integration**:
   ```bash
   mkdir -p ~/.config/zsh-ai
   cp zsh-ai-strategy.zsh ~/.config/zsh-ai/
   ```

### Method 3: Package Manager Installation

#### Using Homebrew (macOS/Linux)

```bash
# Add tap (if available)
brew tap your-username/zsh-ai-autosuggestions
brew install zsh-ai-autosuggestions
```

#### Using AUR (Arch Linux)

```bash
# Using yay
yay -S zsh-ai-autosuggestions

# Using paru
paru -S zsh-ai-autosuggestions
```

## Configuration

### 1. API Key Setup

**Option A: Environment Variable (Recommended)**

```bash
# Add to your ~/.zshrc or ~/.zshenv
export OPENAI_API_KEY="sk-your-api-key-here"
```

**Option B: Configuration File**

```bash
# Create config directory
mkdir -p ~/.config/zsh-ai-daemon

# Create configuration file
cat > ~/.config/zsh-ai-daemon/config.toml << 'EOF'
[openai]
api_key = "sk-your-api-key-here"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3
timeout_secs = 10

[cache]
max_size_mb = 100
default_ttl_secs = 3600

[privacy]
share_history = true
share_env = false
sanitize_commands = true
EOF
```

### 2. Shell Integration Setup

Add to your `~/.zshrc`:

```bash
# Load zsh-autosuggestions first
source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh  # Adjust path as needed

# Configure AI strategy
export ZSH_AUTOSUGGEST_AI_ENABLED=true
export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)

# Load AI strategy module
source ~/.config/zsh-ai/zsh-ai-strategy.zsh
```

### 3. Advanced Configuration

#### Performance Tuning

```bash
# Increase cache size for better performance
export ZSH_AI_CACHE_SIZE_MB=200

# Reduce timeout for faster fallback
export ZSH_AUTOSUGGEST_AI_TIMEOUT=1

# Enable multi-source suggestions
export ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
```

#### Privacy Settings

```bash
# Disable history sharing
export ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=false

# Enable environment variable sharing
export ZSH_AUTOSUGGEST_AI_SHARE_ENV=true

# Add custom exclude patterns
export ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*" "*secret*" "*token*" "*mypattern*")
```

#### Strategy Configuration

```bash
# Set AI as highest priority
export ZSH_AUTOSUGGEST_AI_PRIORITY=1

# Configure fallback strategies
export ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES="history completion match_prev_cmd"

# Enable fallback on errors
export ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
```

## Service Setup (Optional)

### Systemd Service (Linux)

1. **Create Service File**:

   ```bash
   sudo tee /etc/systemd/system/zsh-ai-daemon.service << 'EOF'
   [Unit]
   Description=ZSH AI Autosuggestions Daemon
   After=network.target

   [Service]
   Type=simple
   User=your-username
   Environment=OPENAI_API_KEY=sk-your-api-key-here
   ExecStart=/usr/local/bin/zsh-ai-daemon --socket /tmp/zsh-ai-daemon.sock
   Restart=always
   RestartSec=5

   [Install]
   WantedBy=multi-user.target
   EOF
   ```

2. **Enable and Start Service**:
   ```bash
   sudo systemctl daemon-reload
   sudo systemctl enable zsh-ai-daemon
   sudo systemctl start zsh-ai-daemon
   ```

### LaunchAgent (macOS)

1. **Create LaunchAgent**:

   ```bash
   mkdir -p ~/Library/LaunchAgents
   tee ~/Library/LaunchAgents/com.zsh-ai-daemon.plist << 'EOF'
   <?xml version="1.0" encoding="UTF-8"?>
   <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
   <plist version="1.0">
   <dict>
       <key>Label</key>
       <string>com.zsh-ai-daemon</string>
       <key>ProgramArguments</key>
       <array>
           <string>/usr/local/bin/zsh-ai-daemon</string>
           <string>--socket</string>
           <string>/tmp/zsh-ai-daemon.sock</string>
       </array>
       <key>EnvironmentVariables</key>
       <dict>
           <key>OPENAI_API_KEY</key>
           <string>sk-your-api-key-here</string>
       </dict>
       <key>RunAtLoad</key>
       <true/>
       <key>KeepAlive</key>
       <true/>
   </dict>
   </plist>
   EOF
   ```

2. **Load LaunchAgent**:
   ```bash
   launchctl load ~/Library/LaunchAgents/com.zsh-ai-daemon.plist
   ```

## Verification

### 1. Test Installation

```bash
# Check daemon binary
which zsh-ai-daemon
zsh-ai-daemon --help

# Check shell integration
zsh_ai_help
```

### 2. Test Functionality

```bash
# Check system status
zsh_ai_status

# Test AI functionality
zsh_ai_test

# Try typing a command and see suggestions
git <TAB>
```

### 3. Monitor Performance

```bash
# Enable debug mode
zsh_ai_debug

# Type some commands and observe debug output
ls <TAB>
git status <TAB>

# Disable debug mode
zsh_ai_debug_off
```

## Uninstallation

### Remove Binary

```bash
sudo rm /usr/local/bin/zsh-ai-daemon
# or
rm ~/.local/bin/zsh-ai-daemon
```

### Remove Configuration

```bash
rm -rf ~/.config/zsh-ai-daemon
rm ~/.config/zsh-ai/zsh-ai-strategy.zsh
```

### Remove from Shell

Remove or comment out these lines from `~/.zshrc`:

```bash
# export ZSH_AUTOSUGGEST_AI_ENABLED=true
# export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
# source ~/.config/zsh-ai/zsh-ai-strategy.zsh
```

### Remove Service (if installed)

```bash
# Systemd
sudo systemctl stop zsh-ai-daemon
sudo systemctl disable zsh-ai-daemon
sudo rm /etc/systemd/system/zsh-ai-daemon.service

# macOS LaunchAgent
launchctl unload ~/Library/LaunchAgents/com.zsh-ai-daemon.plist
rm ~/Library/LaunchAgents/com.zsh-ai-daemon.plist
```

## Next Steps

- Read the [Configuration Guide](CONFIGURATION.md) for detailed configuration options
- Check the [Troubleshooting Guide](TROUBLESHOOTING.md) if you encounter issues
- See the [Developer Guide](DEVELOPMENT.md) for extending the system

#!/bin/bash

# Simplified Shell-Only Installation Script for AI Strategy Module
# No systemd dependency - pure shell-based daemon management

set -e

# Configuration
USER_INSTALL_DIR="$HOME/.local/bin"
USER_CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
ZSH_CONFIG="$HOME/.zshrc"
DAEMON_BINARY="zsh-ai-daemon"
STRATEGY_SCRIPT="zsh-ai-strategy.zsh"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Print banner
print_banner() {
    echo "=============================================="
    echo "  AI Strategy Module - Shell-Only Installer"
    echo "=============================================="
    echo ""
    echo "This installer sets up AI-powered zsh autosuggestions"
    echo "with shell-based daemon management (no systemd required)."
    echo ""
}

# Check if running as root (not recommended)
check_root() {
    if [[ $EUID -eq 0 ]]; then
        log_warning "Running as root is not recommended for user installations"
        read -p "Continue anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
}

# Check basic system requirements
check_basic_prerequisites() {
    log_info "Checking basic prerequisites..."
    
    local missing_deps=()
    
    # Check for zsh
    if ! command -v zsh &> /dev/null; then
        missing_deps+=("zsh")
    fi
    
    # Check for jq
    if ! command -v jq &> /dev/null; then
        missing_deps+=("jq")
    fi
    
    # Check for nc (netcat)
    if ! command -v nc &> /dev/null; then
        missing_deps+=("netcat")
    fi
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        log_error "Missing required dependencies: ${missing_deps[*]}"
        echo ""
        echo "Installation commands:"
        echo "  Ubuntu/Debian: sudo apt install ${missing_deps[*]}"
        echo "  CentOS/RHEL: sudo yum install ${missing_deps[*]}"
        echo "  macOS: brew install ${missing_deps[*]}"
        echo ""
        read -p "Continue installation anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    else
        log_success "All basic prerequisites satisfied"
    fi
}

# Auto-detect zsh-autosuggestions installation
detect_zsh_autosuggestions() {
    log_info "Detecting zsh-autosuggestions installation..."
    
    local plugin_found=false
    local plugin_paths=(
        "$HOME/.oh-my-zsh/plugins/zsh-autosuggestions"
        "$HOME/.zsh/zsh-autosuggestions"
        "/usr/share/zsh-autosuggestions"
        "/usr/local/share/zsh-autosuggestions"
        "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"
    )
    
    # Check common installation paths
    for path in "${plugin_paths[@]}"; do
        if [[ -d "$path" ]]; then
            plugin_found=true
            log_success "Found zsh-autosuggestions at: $path"
            break
        fi
    done
    
    # Check if it's sourced in .zshrc
    if [[ -f "$ZSH_CONFIG" ]] && grep -q "zsh-autosuggestions" "$ZSH_CONFIG"; then
        plugin_found=true
        log_success "zsh-autosuggestions found in $ZSH_CONFIG"
    fi
    
    if [[ "$plugin_found" == "false" ]]; then
        log_warning "zsh-autosuggestions plugin not detected"
        echo ""
        echo "The AI strategy module requires zsh-autosuggestions to be installed."
        echo "Would you like to install it automatically?"
        echo ""
        read -p "Install zsh-autosuggestions? (Y/n): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Nn]$ ]]; then
            log_info "Continuing without installing zsh-autosuggestions"
            log_warning "You'll need to install it manually later"
        else
            install_zsh_autosuggestions
        fi
    fi
}

# Install zsh-autosuggestions automatically
install_zsh_autosuggestions() {
    log_info "Installing zsh-autosuggestions..."
    
    local install_dir="$HOME/.zsh/zsh-autosuggestions"
    
    # Create directory
    mkdir -p "$(dirname "$install_dir")"
    
    # Clone repository
    if command -v git &> /dev/null; then
        if git clone https://github.com/zsh-users/zsh-autosuggestions "$install_dir"; then
            log_success "zsh-autosuggestions cloned to $install_dir"
            
            # Add to .zshrc if not already present
            if [[ -f "$ZSH_CONFIG" ]] && ! grep -q "zsh-autosuggestions" "$ZSH_CONFIG"; then
                echo "" >> "$ZSH_CONFIG"
                echo "# zsh-autosuggestions plugin" >> "$ZSH_CONFIG"
                echo "source $install_dir/zsh-autosuggestions.zsh" >> "$ZSH_CONFIG"
                log_success "Added zsh-autosuggestions to $ZSH_CONFIG"
            fi
        else
            log_error "Failed to clone zsh-autosuggestions"
            return 1
        fi
    else
        log_error "git not found - cannot install zsh-autosuggestions automatically"
        return 1
    fi
}

# Create user directories
create_user_directories() {
    log_info "Creating user directories..."
    
    local dirs=(
        "$USER_INSTALL_DIR"
        "$USER_CONFIG_DIR"
        "$HOME/.local/share/zsh-ai-daemon"
        "$HOME/.cache/zsh-ai-daemon"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            if mkdir -p "$dir"; then
                log_success "Created directory: $dir"
            else
                log_error "Failed to create directory: $dir"
                return 1
            fi
        else
            log_info "Directory already exists: $dir"
        fi
    done
}

# Setup PATH for user installation
setup_user_path() {
    log_info "Setting up user PATH..."
    
    # Check if user install directory is in PATH
    if [[ ":$PATH:" != *":$USER_INSTALL_DIR:"* ]]; then
        # Add to PATH for current session
        export PATH="$USER_INSTALL_DIR:$PATH"
        
        # Add to shell configuration
        local path_export="export PATH=\"$USER_INSTALL_DIR:\$PATH\""
        local path_comment="# Added by zsh-ai-daemon installer for user-space installation"
        
        # Find appropriate config file
        local target_config=""
        local shell_configs=("$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.profile")
        
        for config in "${shell_configs[@]}"; do
            if [[ -f "$config" ]]; then
                target_config="$config"
                break
            fi
        done
        
        # Create .zshrc if no config file exists
        if [[ -z "$target_config" ]]; then
            target_config="$HOME/.zshrc"
            touch "$target_config"
        fi
        
        # Add PATH export if not already present
        if ! grep -q "$USER_INSTALL_DIR" "$target_config" 2>/dev/null; then
            echo "" >> "$target_config"
            echo "$path_comment" >> "$target_config"
            echo "$path_export" >> "$target_config"
            log_success "Added PATH export to $target_config"
        else
            log_info "PATH already configured in $target_config"
        fi
    else
        log_info "User install directory already in PATH"
    fi
}

# Build daemon binary if possible
build_daemon_binary() {
    log_info "Checking for daemon binary..."
    
    # Check if daemon is already available
    if command -v "$DAEMON_BINARY" &> /dev/null; then
        log_success "Daemon binary already available in PATH"
        return 0
    fi
    
    # Check if we can build from source
    if ! command -v cargo &> /dev/null; then
        log_warning "Rust/Cargo not found - cannot build daemon binary"
        echo ""
        echo "To build the daemon binary, please install Rust:"
        echo "  Visit: https://rustup.rs/"
        echo ""
        read -p "Continue without building daemon? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
        return 1
    fi
    
    # Look for Cargo.toml in current directory or parent directories
    local project_root="$PWD"
    while [[ "$project_root" != "/" ]]; do
        if [[ -f "$project_root/Cargo.toml" ]] && grep -q "zsh-ai-daemon" "$project_root/Cargo.toml" 2>/dev/null; then
            break
        fi
        project_root="$(dirname "$project_root")"
    done
    
    if [[ "$project_root" == "/" ]]; then
        log_warning "Could not find zsh-ai-daemon project root"
        return 1
    fi
    
    log_info "Building daemon binary from source..."
    
    # Build daemon
    if (cd "$project_root" && cargo build --release); then
        local binary_path="$project_root/target/release/$DAEMON_BINARY"
        if [[ -f "$binary_path" ]]; then
            # Install binary to user directory
            if cp "$binary_path" "$USER_INSTALL_DIR/"; then
                chmod +x "$USER_INSTALL_DIR/$DAEMON_BINARY"
                log_success "Built and installed daemon binary to $USER_INSTALL_DIR"
                return 0
            else
                log_error "Failed to copy daemon binary to $USER_INSTALL_DIR"
                return 1
            fi
        else
            log_error "Daemon binary not found after build"
            return 1
        fi
    else
        log_error "Failed to build daemon binary"
        return 1
    fi
}

# Prompt for provider selection
prompt_provider_selection() {
    log_info "Configuring AI providers..."
    echo ""
    echo "The AI Strategy Module supports multiple AI providers:"
    echo ""
    echo "1. OpenAI (GPT-3.5/GPT-4) - Cloud API, excellent quality"
    echo "2. Ollama - Local/remote, private, free"
    echo "3. Anthropic Claude - Cloud API, high quality"
    echo "4. Google Gemini - Cloud API, competitive pricing"
    echo ""
    echo "You can configure multiple providers with automatic failover."
    echo ""
    
    # Ask for primary provider
    echo "Select your primary provider:"
    echo "1) OpenAI (recommended for cloud)"
    echo "2) Ollama (recommended for privacy)"
    echo "3) Anthropic Claude"
    echo "4) Google Gemini"
    echo ""
    read -p "Enter choice (1-4): " -n 1 -r primary_choice
    echo
    
    case $primary_choice in
        1) PRIMARY_PROVIDER="openai" ;;
        2) PRIMARY_PROVIDER="ollama" ;;
        3) PRIMARY_PROVIDER="anthropic" ;;
        4) PRIMARY_PROVIDER="gemini" ;;
        *) 
            log_warning "Invalid choice, defaulting to OpenAI"
            PRIMARY_PROVIDER="openai"
            ;;
    esac
    
    log_info "Primary provider set to: $PRIMARY_PROVIDER"
    
    # Ask for fallback providers
    echo ""
    echo "Select fallback providers (comma-separated, or press Enter for none):"
    echo "Available: openai, ollama, anthropic, gemini"
    read -p "Fallback providers: " fallback_input
    
    if [[ -n "$fallback_input" ]]; then
        FALLBACK_PROVIDERS="$fallback_input"
        log_info "Fallback providers: $FALLBACK_PROVIDERS"
    else
        FALLBACK_PROVIDERS=""
        log_info "No fallback providers configured"
    fi
    
    # Ask about local-only mode
    echo ""
    read -p "Enable local-only mode (only use Ollama)? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        LOCAL_ONLY="true"
        PRIMARY_PROVIDER="ollama"
        FALLBACK_PROVIDERS=""
        log_info "Local-only mode enabled - using Ollama only"
    else
        LOCAL_ONLY="false"
    fi
}

# Validate provider credentials
validate_provider_credentials() {
    log_info "Checking provider credentials..."
    
    local missing_keys=()
    local setup_needed=()
    
    # Check for required API keys based on selected providers
    local all_providers="$PRIMARY_PROVIDER"
    if [[ -n "$FALLBACK_PROVIDERS" ]]; then
        all_providers="$all_providers,$FALLBACK_PROVIDERS"
    fi
    
    if [[ "$all_providers" =~ "openai" ]] && [[ -z "$OPENAI_API_KEY" ]]; then
        missing_keys+=("OPENAI_API_KEY")
        setup_needed+=("OpenAI: Get API key from https://platform.openai.com/api-keys")
    fi
    
    if [[ "$all_providers" =~ "anthropic" ]] && [[ -z "$ANTHROPIC_API_KEY" ]]; then
        missing_keys+=("ANTHROPIC_API_KEY")
        setup_needed+=("Anthropic: Get API key from https://console.anthropic.com/")
    fi
    
    if [[ "$all_providers" =~ "gemini" ]] && [[ -z "$GEMINI_API_KEY" ]]; then
        missing_keys+=("GEMINI_API_KEY")
        setup_needed+=("Gemini: Get API key from https://makersuite.google.com/app/apikey")
    fi
    
    if [[ "$all_providers" =~ "ollama" ]]; then
        # Check if Ollama is available
        if ! command -v ollama &> /dev/null; then
            if [[ "$PRIMARY_PROVIDER" == "ollama" ]]; then
                log_warning "Ollama not found in PATH"
                echo ""
                echo "To use Ollama, please install it first:"
                echo "  curl -fsSL https://ollama.ai/install.sh | sh"
                echo "  ollama pull codellama:7b"
                echo ""
                read -p "Continue without Ollama? (y/N): " -n 1 -r
                echo
                if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                    exit 1
                fi
            else
                setup_needed+=("Ollama: Install with 'curl -fsSL https://ollama.ai/install.sh | sh'")
            fi
        else
            # Check if a suitable model is available
            if ! ollama list | grep -q "codellama\|llama2\|mistral\|phi" 2>/dev/null; then
                setup_needed+=("Ollama: Pull a model with 'ollama pull codellama:7b'")
            fi
        fi
    fi
    
    if [[ ${#missing_keys[@]} -gt 0 ]] || [[ ${#setup_needed[@]} -gt 0 ]]; then
        if [[ ${#missing_keys[@]} -gt 0 ]]; then
            log_warning "Missing API keys for selected providers: ${missing_keys[*]}"
        fi
        
        if [[ ${#setup_needed[@]} -gt 0 ]]; then
            echo ""
            echo "Provider setup needed:"
            for setup in "${setup_needed[@]}"; do
                echo "  - $setup"
            done
        fi
        
        echo ""
        echo "You can set these environment variables now or configure them later:"
        for key in "${missing_keys[@]}"; do
            echo "  export $key=\"your-api-key-here\""
        done
        echo ""
        echo "Or add them to the configuration file after installation."
        echo ""
        read -p "Continue installation? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    else
        log_success "Provider credentials and setup validated"
    fi
}

# Create provider-specific configuration helpers
create_provider_helpers() {
    log_info "Creating provider setup helpers..."
    
    local helpers_dir="$USER_CONFIG_DIR/helpers"
    mkdir -p "$helpers_dir"
    
    # Create OpenAI setup helper
    cat > "$helpers_dir/setup-openai.sh" << 'EOF'
#!/bin/bash
# OpenAI Provider Setup Helper

echo "OpenAI Provider Setup"
echo "===================="
echo ""
echo "1. Visit: https://platform.openai.com/api-keys"
echo "2. Create a new API key"
echo "3. Copy the key and run:"
echo "   export OPENAI_API_KEY=\"sk-your-key-here\""
echo ""
echo "4. Test the setup:"
echo "   zsh_ai_test_provider openai"
echo ""
echo "Available models:"
echo "  - gpt-3.5-turbo (recommended, fast and cost-effective)"
echo "  - gpt-4 (higher quality, more expensive)"
echo "  - gpt-4-turbo (latest GPT-4 with better performance)"
EOF
    
    # Create Ollama setup helper
    cat > "$helpers_dir/setup-ollama.sh" << 'EOF'
#!/bin/bash
# Ollama Provider Setup Helper

echo "Ollama Provider Setup"
echo "===================="
echo ""
echo "1. Install Ollama:"
echo "   curl -fsSL https://ollama.ai/install.sh | sh"
echo ""
echo "2. Pull a recommended model:"
echo "   ollama pull codellama:7b    # Best for code"
echo "   ollama pull llama2:7b       # Good general purpose"
echo "   ollama pull mistral:7b      # Fast and efficient"
echo "   ollama pull phi:2.7b        # Lightweight"
echo ""
echo "3. Test the setup:"
echo "   zsh_ai_test_provider ollama"
echo ""
echo "For remote Ollama:"
echo "  Edit config.toml and change base_url to your server"
echo "  Set is_local = false"
EOF
    
    # Create Anthropic setup helper
    cat > "$helpers_dir/setup-anthropic.sh" << 'EOF'
#!/bin/bash
# Anthropic Provider Setup Helper

echo "Anthropic Provider Setup"
echo "======================="
echo ""
echo "1. Visit: https://console.anthropic.com/"
echo "2. Create an account and get billing set up"
echo "3. Generate an API key"
echo "4. Copy the key and run:"
echo "   export ANTHROPIC_API_KEY=\"sk-ant-your-key-here\""
echo ""
echo "5. Test the setup:"
echo "   zsh_ai_test_provider anthropic"
echo ""
echo "Available models:"
echo "  - claude-3-haiku-20240307 (fastest, most cost-effective)"
echo "  - claude-3-sonnet-20240229 (balanced performance and cost)"
echo "  - claude-3-opus-20240229 (highest quality, most expensive)"
EOF
    
    # Create Gemini setup helper
    cat > "$helpers_dir/setup-gemini.sh" << 'EOF'
#!/bin/bash
# Gemini Provider Setup Helper

echo "Gemini Provider Setup"
echo "==================="
echo ""
echo "1. Visit: https://makersuite.google.com/app/apikey"
echo "2. Create a new API key"
echo "3. Copy the key and run:"
echo "   export GEMINI_API_KEY=\"AIza-your-key-here\""
echo ""
echo "4. Test the setup:"
echo "   zsh_ai_test_provider gemini"
echo ""
echo "Available models:"
echo "  - gemini-pro (high-quality text generation)"
echo "  - gemini-pro-vision (multimodal - text + images)"
EOF
    
    # Make helpers executable
    chmod +x "$helpers_dir"/*.sh
    
    log_success "Provider setup helpers created in $helpers_dir"
}

# Create default configuration
create_default_configuration() {
    log_info "Setting up multi-provider configuration..."
    
    local config_file="$USER_CONFIG_DIR/config.toml"
    
    # Create default configuration if it doesn't exist
    if [[ ! -f "$config_file" ]]; then
        cat > "$config_file" << EOF
# AI Strategy Module Configuration
# Multi-provider support with shell-only installation

[providers]
primary = "$PRIMARY_PROVIDER"
fallback = [$(echo "$FALLBACK_PROVIDERS" | sed 's/,/", "/g' | sed 's/^/"/;s/$/"/')]
local_only = $LOCAL_ONLY

[providers.openai]
api_key = "${OPENAI_API_KEY:-}"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30

[providers.anthropic]
api_key = "${ANTHROPIC_API_KEY:-}"
model = "claude-3-haiku-20240307"
max_tokens = 100

[providers.gemini]
api_key = "${GEMINI_API_KEY:-}"
model = "gemini-pro"
max_tokens = 100

[cache]
# Maximum cache size in MB
max_size_mb = 50
# Default TTL for cache entries in seconds (1 hour)
default_ttl_secs = 3600
# Enable cache persistence
persist = true
# Cache directory (user-space)
cache_dir = "~/.cache/zsh-ai-daemon"

[ipc]
# Unix socket path for IPC communication (user-specific)
socket_path = "/tmp/zsh-ai-daemon-$USER.sock"

[privacy]
# Whether to include command history in context
share_history = true
# Whether to include environment variables
share_env = false
# Whether to sanitize commands before API calls
sanitize_commands = true
# Patterns to exclude from context
exclude_patterns = ["*password*", "*secret*", "*token*", "*key*"]

[logging]
# Log level (error, warn, info, debug)
level = "warn"
# Log file path (user-space)
file = "~/.cache/zsh-ai-daemon/daemon.log"
EOF
        
        # Set appropriate permissions
        chmod 600 "$config_file"
        log_success "Created multi-provider configuration at $config_file"
    else
        log_info "Configuration file already exists at $config_file"
    fi
}

# Install shell integration
install_shell_integration() {
    log_info "Installing shell integration..."
    
    # Check if strategy script exists
    if [[ ! -f "$STRATEGY_SCRIPT" ]]; then
        log_error "Strategy script $STRATEGY_SCRIPT not found"
        echo "Please run this installer from the project root directory."
        return 1
    fi
    
    # Make strategy script executable
    chmod +x "$STRATEGY_SCRIPT"
    
    # Get absolute path to strategy script
    local strategy_path="$(pwd)/$STRATEGY_SCRIPT"
    
    # Check if already integrated
    if [[ -f "$ZSH_CONFIG" ]] && grep -q "$STRATEGY_SCRIPT" "$ZSH_CONFIG"; then
        log_info "Shell integration already present in $ZSH_CONFIG"
        return 0
    fi
    
    # Create backup of .zshrc
    if [[ -f "$ZSH_CONFIG" ]]; then
        cp "$ZSH_CONFIG" "$ZSH_CONFIG.backup.$(date +%Y%m%d_%H%M%S)"
        log_info "Backup created: $ZSH_CONFIG.backup.$(date +%Y%m%d_%H%M%S)"
    fi
    
    # Add integration to .zshrc
    log_info "Adding shell integration to $ZSH_CONFIG"
    
    cat >> "$ZSH_CONFIG" << EOF

# AI Strategy Module for zsh-autosuggestions
# Shell-only installation with automatic daemon management
# Added by zsh-ai-daemon installer on $(date)
source "$strategy_path"

# Configure AI strategy (you can modify these settings)
export ZSH_AUTOSUGGEST_AI_ENABLED=true
export ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START=true
export ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_ENABLED=true
export ZSH_AUTOSUGGEST_AI_AUTO_INSTALL=true
export ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT=true

# Multi-provider configuration
export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="$PRIMARY_PROVIDER"
export ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="$FALLBACK_PROVIDERS"
export ZSH_AUTOSUGGEST_AI_LOCAL_ONLY=$LOCAL_ONLY

# User-space installation directories
export ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR="$USER_INSTALL_DIR"
export ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR="$USER_CONFIG_DIR"

# Add AI strategy to suggestion strategies
# Note: Modify this line to change strategy priority
export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
EOF
    
    log_success "Shell integration added to $ZSH_CONFIG"
}

# Verify installation
verify_installation() {
    log_info "Verifying installation..."
    
    local issues=()
    
    # Check directories
    local dirs=(
        "$USER_INSTALL_DIR"
        "$USER_CONFIG_DIR"
        "$HOME/.cache/zsh-ai-daemon"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            issues+=("Directory missing: $dir")
        fi
    done
    
    # Check configuration
    if [[ ! -f "$USER_CONFIG_DIR/config.toml" ]]; then
        issues+=("Configuration file missing")
    fi
    
    # Check shell integration
    if [[ ! -f "$ZSH_CONFIG" ]] || ! grep -q "$STRATEGY_SCRIPT" "$ZSH_CONFIG"; then
        issues+=("Shell integration not found in $ZSH_CONFIG")
    fi
    
    # Check strategy script
    if [[ ! -f "$STRATEGY_SCRIPT" ]] || [[ ! -x "$STRATEGY_SCRIPT" ]]; then
        issues+=("Strategy script not found or not executable")
    fi
    
    # Check PATH
    if [[ ":$PATH:" != *":$USER_INSTALL_DIR:"* ]]; then
        issues+=("User install directory not in PATH")
    fi
    
    if [[ ${#issues[@]} -gt 0 ]]; then
        log_error "Installation verification found issues:"
        for issue in "${issues[@]}"; do
            echo "  - $issue"
        done
        return 1
    fi
    
    log_success "Installation verification passed"
    return 0
}

# Print post-installation instructions
print_post_install_instructions() {
    echo ""
    echo "🎉 Shell-only installation completed successfully!"
    echo ""
    echo "Next steps:"
    echo ""
    echo "1. Configure your AI provider credentials (if not already set):"
    echo "   Edit: $USER_CONFIG_DIR/config.toml"
    echo "   Add your API keys for the providers you selected"
    echo ""
    echo "   Primary provider: $PRIMARY_PROVIDER"
    if [[ -n "$FALLBACK_PROVIDERS" ]]; then
        echo "   Fallback providers: $FALLBACK_PROVIDERS"
    fi
    if [[ "$LOCAL_ONLY" == "true" ]]; then
        echo "   Local-only mode: enabled (using Ollama only)"
    fi
    echo ""
    echo "2. Restart your shell or run:"
    echo "   source ~/.zshrc"
    echo ""
    echo "3. The daemon will start automatically when you begin typing"
    echo "   No manual daemon management required!"
    echo ""
    echo "4. Test the installation:"
    echo "   Type a command prefix and see AI suggestions appear!"
    echo ""
    echo "Configuration files:"
    echo "  - Daemon config: $USER_CONFIG_DIR/config.toml"
    echo "  - Shell config: $ZSH_CONFIG"
    echo "  - Daemon binary: $USER_INSTALL_DIR/$DAEMON_BINARY"
    echo ""
    echo "Features enabled:"
    echo "  ✓ Multi-provider AI support ($PRIMARY_PROVIDER primary)"
    echo "  ✓ Automatic provider failover"
    echo "  ✓ Automatic daemon startup/shutdown"
    echo "  ✓ Background daemon monitoring"
    echo "  ✓ Multi-session daemon sharing"
    echo "  ✓ Orphaned process cleanup"
    echo "  ✓ User-space installation (no root required)"
    echo ""
    echo "Provider-specific setup:"
    if [[ "$PRIMARY_PROVIDER" == "ollama" ]] || [[ "$FALLBACK_PROVIDERS" =~ "ollama" ]]; then
        echo "  - Install Ollama: curl -fsSL https://ollama.ai/install.sh | sh"
        echo "  - Pull model: ollama pull codellama:7b"
    fi
    if [[ "$PRIMARY_PROVIDER" == "openai" ]] || [[ "$FALLBACK_PROVIDERS" =~ "openai" ]]; then
        echo "  - Get OpenAI API key: https://platform.openai.com/api-keys"
    fi
    if [[ "$PRIMARY_PROVIDER" == "anthropic" ]] || [[ "$FALLBACK_PROVIDERS" =~ "anthropic" ]]; then
        echo "  - Get Anthropic API key: https://console.anthropic.com/"
    fi
    if [[ "$PRIMARY_PROVIDER" == "gemini" ]] || [[ "$FALLBACK_PROVIDERS" =~ "gemini" ]]; then
        echo "  - Get Gemini API key: https://makersuite.google.com/app/apikey"
    fi
    echo ""
    echo "For troubleshooting:"
    echo "  - Check system status: zsh_ai_status"
    echo "  - List providers: zsh_ai_list_providers"
    echo "  - Test providers: zsh_ai_test_provider <name>"
    echo "  - Switch provider: zsh_ai_switch_provider <name>"
    echo "  - Enable debug mode: export ZSH_AUTOSUGGEST_AI_DEBUG=true"
    echo "  - Manual recovery: zsh_ai_recover"
    echo "  - View logs: tail -f ~/.cache/zsh-ai-daemon/daemon.log"
}

# Print uninstallation instructions
print_uninstall_instructions() {
    echo ""
    echo "To uninstall the AI Strategy Module:"
    echo ""
    echo "1. Remove shell integration from $ZSH_CONFIG"
    echo "   (Remove the section added by this installer)"
    echo ""
    echo "2. Remove installed files:"
    echo "   rm -rf $USER_INSTALL_DIR/$DAEMON_BINARY"
    echo "   rm -rf $USER_CONFIG_DIR"
    echo "   rm -rf ~/.cache/zsh-ai-daemon"
    echo "   rm -rf ~/.local/share/zsh-ai-daemon"
    echo ""
    echo "3. Remove PATH modification from shell config files"
    echo ""
    echo "4. Restart your shell"
}

# Main installation function
main() {
    print_banner
    
    # Parse command line arguments
    local skip_build=false
    local show_uninstall=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --skip-build)
                skip_build=true
                shift
                ;;
            --uninstall-help)
                show_uninstall=true
                shift
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Shell-only installer for AI Strategy Module"
                echo "No systemd dependency - uses shell-based daemon management"
                echo ""
                echo "Options:"
                echo "  --skip-build       Skip building the daemon binary"
                echo "  --uninstall-help   Show uninstallation instructions"
                echo "  --help, -h         Show this help message"
                echo ""
                echo "This installer:"
                echo "  ✓ Detects and installs zsh-autosuggestions if needed"
                echo "  ✓ Sets up user-space daemon installation"
                echo "  ✓ Configures automatic daemon lifecycle management"
                echo "  ✓ Requires no root privileges or systemd"
                echo "  ✓ Works with multiple shell sessions"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                echo "Use --help for usage information"
                exit 1
                ;;
        esac
    done
    
    if [[ "$show_uninstall" == "true" ]]; then
        print_uninstall_instructions
        exit 0
    fi
    
    # Run installation steps
    check_root
    check_basic_prerequisites
    detect_zsh_autosuggestions
    create_user_directories
    setup_user_path
    
    # Provider configuration
    prompt_provider_selection
    validate_provider_credentials
    
    if [[ "$skip_build" == "false" ]]; then
        build_daemon_binary
    fi
    
    create_default_configuration
    create_provider_helpers
    install_shell_integration
    
    if verify_installation; then
        print_post_install_instructions
        echo ""
        echo "Installation completed successfully! 🚀"
    else
        log_error "Installation completed with issues. Please review the errors above."
        exit 1
    fi
}

# Run main function with all arguments
main "$@"
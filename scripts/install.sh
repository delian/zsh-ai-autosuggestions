#!/bin/bash

# Enhanced Installation script for AI Strategy Module
# Provides comprehensive installation with dependency checking and configuration

set -e

# Configuration
INSTALL_DIR="/usr/local/bin"
CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
ZSH_CONFIG="$HOME/.zshrc"
SYSTEMD_USER_DIR="$HOME/.config/systemd/user"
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

# Check system requirements
check_prerequisites() {
    log_info "Checking system prerequisites..."
    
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
    
    # Check for systemctl (for service management)
    if ! command -v systemctl &> /dev/null; then
        log_warning "systemctl not found - daemon service management will be limited"
    fi
    
    # Check for Rust/Cargo for building
    if ! command -v cargo &> /dev/null; then
        log_error "Rust/Cargo not found. Please install Rust first:"
        echo "  Visit: https://rustup.rs/"
        exit 1
    fi
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        log_error "Missing required dependencies: ${missing_deps[*]}"
        echo ""
        echo "Installation commands:"
        echo "  Ubuntu/Debian: sudo apt install ${missing_deps[*]}"
        echo "  CentOS/RHEL: sudo yum install ${missing_deps[*]}"
        echo "  macOS: brew install ${missing_deps[*]}"
        exit 1
    fi
    
    log_success "All prerequisites satisfied"
}

# Check if zsh-autosuggestions is installed
check_zsh_autosuggestions() {
    log_info "Checking for zsh-autosuggestions plugin..."
    
    local plugin_found=false
    local plugin_paths=(
        "$HOME/.oh-my-zsh/plugins/zsh-autosuggestions"
        "$HOME/.zsh/zsh-autosuggestions"
        "/usr/share/zsh-autosuggestions"
        "/usr/local/share/zsh-autosuggestions"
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
        log_warning "zsh-autosuggestions plugin not found"
        echo ""
        echo "Please install zsh-autosuggestions first:"
        echo "  git clone https://github.com/zsh-users/zsh-autosuggestions ~/.zsh/zsh-autosuggestions"
        echo "  echo 'source ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh' >> ~/.zshrc"
        echo ""
        read -p "Continue installation anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
}

# Build the daemon binary
build_daemon() {
    log_info "Building zsh-ai-daemon..."
    
    # Check if we're in the project directory
    if [[ ! -f "Cargo.toml" ]]; then
        log_error "Cargo.toml not found. Please run this script from the project root directory."
        exit 1
    fi
    
    # Build the daemon
    if ! cargo build --release; then
        log_error "Failed to build daemon binary"
        exit 1
    fi
    
    # Verify binary was created
    if [[ ! -f "target/release/$DAEMON_BINARY" ]]; then
        log_error "Daemon binary not found after build"
        exit 1
    fi
    
    log_success "Daemon built successfully"
}

# Install daemon binary
install_daemon_binary() {
    log_info "Installing daemon binary..."
    
    # Create install directory if it doesn't exist
    if [[ ! -d "$INSTALL_DIR" ]]; then
        log_info "Creating install directory: $INSTALL_DIR"
        sudo mkdir -p "$INSTALL_DIR"
    fi
    
    # Copy binary
    if ! sudo cp "target/release/$DAEMON_BINARY" "$INSTALL_DIR/"; then
        log_error "Failed to copy daemon binary to $INSTALL_DIR"
        exit 1
    fi
    
    # Make executable
    sudo chmod +x "$INSTALL_DIR/$DAEMON_BINARY"
    
    # Verify installation
    if command -v "$DAEMON_BINARY" &> /dev/null; then
        log_success "Daemon binary installed to $INSTALL_DIR/$DAEMON_BINARY"
    else
        log_error "Daemon binary installation verification failed"
        exit 1
    fi
}

# Create configuration directory and files
setup_configuration() {
    log_info "Setting up configuration..."
    
    # Create config directory
    mkdir -p "$CONFIG_DIR"
    
    # Copy example config if it doesn't exist
    local config_file="$CONFIG_DIR/config.toml"
    if [[ ! -f "$config_file" ]]; then
        if [[ -f "config.example.toml" ]]; then
            cp "config.example.toml" "$config_file"
            log_success "Configuration template copied to $config_file"
        else
            log_warning "config.example.toml not found, creating minimal configuration"
            create_minimal_config "$config_file"
        fi
        
        log_info "Please edit $config_file and add your OpenAI API key"
    else
        log_info "Configuration file already exists at $config_file"
    fi
    
    # Set appropriate permissions
    chmod 600 "$config_file"
    log_success "Configuration permissions set (600)"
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

# Create minimal configuration file
create_minimal_config() {
    local config_file="$1"
    
    cat > "$config_file" << EOF
# AI Strategy Module Configuration
# Multi-provider support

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
max_size_mb = 100
# Default TTL for cache entries in seconds (1 hour)
default_ttl_secs = 3600
# Enable cache persistence
persist = false

[ipc]
# Unix socket path for IPC communication
socket_path = "/tmp/zsh-ai-daemon.sock"

[privacy]
# Whether to include command history in context
share_history = true
# Whether to include environment variables
share_env = false
# Whether to sanitize commands before API calls
sanitize_commands = true
# Patterns to exclude from context
exclude_patterns = ["*password*", "*secret*", "*token*", "*key*"]
EOF
}

# Install shell integration
install_shell_integration() {
    log_info "Installing shell integration..."
    
    # Check if strategy script exists
    if [[ ! -f "$STRATEGY_SCRIPT" ]]; then
        log_error "Strategy script $STRATEGY_SCRIPT not found"
        exit 1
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
    
    # Add integration to .zshrc
    log_info "Adding shell integration to $ZSH_CONFIG"
    
    # Create backup of .zshrc
    if [[ -f "$ZSH_CONFIG" ]]; then
        cp "$ZSH_CONFIG" "$ZSH_CONFIG.backup.$(date +%Y%m%d_%H%M%S)"
        log_info "Backup created: $ZSH_CONFIG.backup.$(date +%Y%m%d_%H%M%S)"
    fi
    
    # Add integration
    cat >> "$ZSH_CONFIG" << EOF

# AI Strategy Module for zsh-autosuggestions
# Added by zsh-ai-daemon installer on $(date)
source "$strategy_path"

# Configure AI strategy (you can modify these settings)
export ZSH_AUTOSUGGEST_AI_ENABLED=true
export ZSH_AUTOSUGGEST_AI_PRIORITY=1
export ZSH_AUTOSUGGEST_AI_TIMEOUT=2

# Multi-provider configuration
export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="$PRIMARY_PROVIDER"
export ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="$FALLBACK_PROVIDERS"
export ZSH_AUTOSUGGEST_AI_LOCAL_ONLY=$LOCAL_ONLY

# Add AI strategy to suggestion strategies
# Note: Modify this line to change strategy priority
export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
EOF
    
    log_success "Shell integration added to $ZSH_CONFIG"
}

# Setup systemd service (optional)
setup_systemd_service() {
    if ! command -v systemctl &> /dev/null; then
        log_warning "systemctl not available, skipping service setup"
        return 0
    fi
    
    log_info "Setting up systemd user service..."
    
    # Create systemd user directory
    mkdir -p "$SYSTEMD_USER_DIR"
    
    # Create service file
    local service_file="$SYSTEMD_USER_DIR/zsh-ai-daemon.service"
    
    cat > "$service_file" << EOF
[Unit]
Description=ZSH AI Daemon for autosuggestions
After=network.target

[Service]
Type=simple
ExecStart=$INSTALL_DIR/$DAEMON_BINARY --config $CONFIG_DIR/config.toml
Restart=always
RestartSec=5
Environment=HOME=%h
Environment=XDG_CONFIG_HOME=%h/.config

# Security settings
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=read-only
ReadWritePaths=%h/.config/zsh-ai-daemon %t

[Install]
WantedBy=default.target
EOF
    
    log_success "Systemd service file created: $service_file"
    
    # Reload systemd and enable service
    if systemctl --user daemon-reload; then
        log_success "Systemd daemon reloaded"
        
        # Ask user if they want to enable auto-start
        echo ""
        read -p "Enable daemon auto-start on login? (y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            if systemctl --user enable zsh-ai-daemon.service; then
                log_success "Daemon auto-start enabled"
            else
                log_warning "Failed to enable daemon auto-start"
            fi
        fi
    else
        log_warning "Failed to reload systemd daemon"
    fi
}

# Verify installation
verify_installation() {
    log_info "Verifying installation..."
    
    local issues=()
    
    # Check daemon binary
    if ! command -v "$DAEMON_BINARY" &> /dev/null; then
        issues+=("Daemon binary not found in PATH")
    fi
    
    # Check configuration
    if [[ ! -f "$CONFIG_DIR/config.toml" ]]; then
        issues+=("Configuration file not found")
    fi
    
    # Check shell integration
    if [[ ! -f "$ZSH_CONFIG" ]] || ! grep -q "$STRATEGY_SCRIPT" "$ZSH_CONFIG"; then
        issues+=("Shell integration not found in $ZSH_CONFIG")
    fi
    
    # Check strategy script
    if [[ ! -f "$STRATEGY_SCRIPT" ]] || [[ ! -x "$STRATEGY_SCRIPT" ]]; then
        issues+=("Strategy script not found or not executable")
    fi
    
    if [[ ${#issues[@]} -gt 0 ]]; then
        log_error "Installation verification failed:"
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
    echo "🎉 Installation completed successfully!"
    echo ""
    echo "Next steps:"
    echo ""
    echo "1. Configure your AI provider credentials:"
    echo "   Edit: $CONFIG_DIR/config.toml"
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
    echo "3. (Optional) Start the daemon service:"
    if command -v systemctl &> /dev/null; then
        echo "   systemctl --user start zsh-ai-daemon"
        echo "   systemctl --user status zsh-ai-daemon"
    else
        echo "   $DAEMON_BINARY --config $CONFIG_DIR/config.toml &"
    fi
    echo ""
    echo "4. Test the installation:"
    echo "   Type a command prefix and see AI suggestions appear!"
    echo ""
    echo "Configuration files:"
    echo "  - Daemon config: $CONFIG_DIR/config.toml"
    echo "  - Shell config: $ZSH_CONFIG"
    if command -v systemctl &> /dev/null; then
        echo "  - Service file: $SYSTEMD_USER_DIR/zsh-ai-daemon.service"
    fi
    echo ""
    echo "For troubleshooting, check the logs:"
    if command -v systemctl &> /dev/null; then
        echo "  journalctl --user -u zsh-ai-daemon -f"
    else
        echo "  Check daemon output when running manually"
    fi
}

# Main installation function
main() {
    echo "AI Strategy Module Installer"
    echo "==========================="
    echo ""
    
    # Parse command line arguments
    local skip_build=false
    local skip_service=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --skip-build)
                skip_build=true
                shift
                ;;
            --skip-service)
                skip_service=true
                shift
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  --skip-build    Skip building the daemon binary"
                echo "  --skip-service  Skip systemd service setup"
                echo "  --help, -h      Show this help message"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                echo "Use --help for usage information"
                exit 1
                ;;
        esac
    done
    
    # Run installation steps
    check_root
    check_prerequisites
    check_zsh_autosuggestions
    
    # Provider configuration
    prompt_provider_selection
    
    if [[ "$skip_build" == "false" ]]; then
        build_daemon
    fi
    
    install_daemon_binary
    setup_configuration
    install_shell_integration
    
    if [[ "$skip_service" == "false" ]]; then
        setup_systemd_service
    fi
    
    if verify_installation; then
        print_post_install_instructions
    else
        log_error "Installation completed with issues. Please review the errors above."
        exit 1
    fi
}

# Run main function with all arguments
main "$@"
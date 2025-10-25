#!/bin/bash

# Uninstallation script for AI Strategy Module
# Safely removes all components while preserving user data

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

# Stop and disable systemd service
stop_systemd_service() {
    if ! command -v systemctl &> /dev/null; then
        return 0
    fi
    
    log_info "Stopping systemd service..."
    
    # Stop service if running
    if systemctl --user is-active --quiet zsh-ai-daemon.service 2>/dev/null; then
        if systemctl --user stop zsh-ai-daemon.service; then
            log_success "Service stopped"
        else
            log_warning "Failed to stop service"
        fi
    fi
    
    # Disable service if enabled
    if systemctl --user is-enabled --quiet zsh-ai-daemon.service 2>/dev/null; then
        if systemctl --user disable zsh-ai-daemon.service; then
            log_success "Service disabled"
        else
            log_warning "Failed to disable service"
        fi
    fi
    
    # Remove service file
    local service_file="$SYSTEMD_USER_DIR/zsh-ai-daemon.service"
    if [[ -f "$service_file" ]]; then
        rm -f "$service_file"
        log_success "Service file removed"
        
        # Reload systemd
        systemctl --user daemon-reload
    fi
}

# Remove daemon binary
remove_daemon_binary() {
    log_info "Removing daemon binary..."
    
    local binary_path="$INSTALL_DIR/$DAEMON_BINARY"
    if [[ -f "$binary_path" ]]; then
        if sudo rm -f "$binary_path"; then
            log_success "Daemon binary removed from $binary_path"
        else
            log_error "Failed to remove daemon binary"
            return 1
        fi
    else
        log_info "Daemon binary not found at $binary_path"
    fi
}

# Remove shell integration
remove_shell_integration() {
    log_info "Removing shell integration..."
    
    if [[ ! -f "$ZSH_CONFIG" ]]; then
        log_info "No .zshrc file found"
        return 0
    fi
    
    # Create backup
    local backup_file="$ZSH_CONFIG.backup.uninstall.$(date +%Y%m%d_%H%M%S)"
    cp "$ZSH_CONFIG" "$backup_file"
    log_info "Backup created: $backup_file"
    
    # Remove AI strategy integration
    local temp_file=$(mktemp)
    local in_ai_section=false
    local removed_lines=0
    
    while IFS= read -r line; do
        # Check for start of AI section
        if [[ "$line" =~ "AI Strategy Module" ]]; then
            in_ai_section=true
            ((removed_lines++))
            continue
        fi
        
        # Skip lines in AI section
        if [[ "$in_ai_section" == "true" ]]; then
            if [[ "$line" =~ ^(source.*zsh-ai-strategy|export.*ZSH_AUTOSUGGEST_AI|export.*ZSH_AUTOSUGGEST_STRATEGY) ]]; then
                ((removed_lines++))
                continue
            elif [[ -n "$line" && ! "$line" =~ ^[[:space:]]*# ]]; then
                # End of AI section when we hit a non-comment, non-empty line
                in_ai_section=false
            else
                # Skip comments and empty lines in AI section
                ((removed_lines++))
                continue
            fi
        fi
        
        echo "$line" >> "$temp_file"
    done < "$ZSH_CONFIG"
    
    # Replace original file
    mv "$temp_file" "$ZSH_CONFIG"
    
    if [[ $removed_lines -gt 0 ]]; then
        log_success "Removed $removed_lines lines from $ZSH_CONFIG"
    else
        log_info "No AI strategy integration found in $ZSH_CONFIG"
    fi
}

# Handle configuration removal
handle_configuration() {
    if [[ ! -d "$CONFIG_DIR" ]]; then
        log_info "No configuration directory found"
        return 0
    fi
    
    echo ""
    log_warning "Configuration directory found: $CONFIG_DIR"
    echo "This contains your API keys and settings."
    echo ""
    read -p "Remove configuration directory? (y/N): " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        if rm -rf "$CONFIG_DIR"; then
            log_success "Configuration directory removed"
        else
            log_error "Failed to remove configuration directory"
        fi
    else
        log_info "Configuration directory preserved"
        echo "You can manually remove it later with: rm -rf $CONFIG_DIR"
    fi
}

# Kill any running daemon processes
kill_daemon_processes() {
    log_info "Checking for running daemon processes..."
    
    local pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || true)
    
    if [[ -n "$pids" ]]; then
        log_info "Found running daemon processes: $pids"
        
        # Try graceful shutdown first
        for pid in $pids; do
            if kill -TERM "$pid" 2>/dev/null; then
                log_info "Sent SIGTERM to process $pid"
            fi
        done
        
        # Wait a moment for graceful shutdown
        sleep 2
        
        # Force kill if still running
        pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || true)
        if [[ -n "$pids" ]]; then
            for pid in $pids; do
                if kill -KILL "$pid" 2>/dev/null; then
                    log_warning "Force killed process $pid"
                fi
            done
        fi
        
        log_success "Daemon processes stopped"
    else
        log_info "No running daemon processes found"
    fi
}

# Clean up temporary files
cleanup_temp_files() {
    log_info "Cleaning up temporary files..."
    
    # Remove socket files
    local socket_patterns=(
        "/tmp/zsh-ai-daemon*.sock"
        "/tmp/.zsh-ai-*"
    )
    
    for pattern in "${socket_patterns[@]}"; do
        for file in $pattern; do
            if [[ -e "$file" ]]; then
                rm -f "$file"
                log_info "Removed: $file"
            fi
        done
    done
}

# Verify uninstallation
verify_uninstallation() {
    log_info "Verifying uninstallation..."
    
    local remaining_items=()
    
    # Check daemon binary
    if command -v "$DAEMON_BINARY" &> /dev/null; then
        remaining_items+=("Daemon binary still in PATH")
    fi
    
    # Check for running processes
    if pgrep -f "$DAEMON_BINARY" &> /dev/null; then
        remaining_items+=("Daemon processes still running")
    fi
    
    # Check systemd service
    if command -v systemctl &> /dev/null && systemctl --user list-unit-files | grep -q zsh-ai-daemon; then
        remaining_items+=("Systemd service files still present")
    fi
    
    # Check shell integration
    if [[ -f "$ZSH_CONFIG" ]] && grep -q "zsh-ai-strategy\|ZSH_AUTOSUGGEST_AI" "$ZSH_CONFIG"; then
        remaining_items+=("Shell integration still present in $ZSH_CONFIG")
    fi
    
    if [[ ${#remaining_items[@]} -gt 0 ]]; then
        log_warning "Uninstallation incomplete - remaining items:"
        for item in "${remaining_items[@]}"; do
            echo "  - $item"
        done
        return 1
    fi
    
    log_success "Uninstallation verification passed"
    return 0
}

# Print post-uninstall information
print_post_uninstall_info() {
    echo ""
    echo "🗑️  Uninstallation completed!"
    echo ""
    echo "What was removed:"
    echo "  - Daemon binary from $INSTALL_DIR"
    echo "  - Shell integration from $ZSH_CONFIG"
    echo "  - Systemd service files"
    echo "  - Running daemon processes"
    echo "  - Temporary files and sockets"
    echo ""
    
    if [[ -d "$CONFIG_DIR" ]]; then
        echo "What was preserved:"
        echo "  - Configuration directory: $CONFIG_DIR"
        echo "    (contains your API keys and settings)"
        echo ""
    fi
    
    echo "To complete the removal:"
    echo "  1. Restart your shell or run: source ~/.zshrc"
    echo "  2. (Optional) Remove configuration: rm -rf $CONFIG_DIR"
    echo ""
    echo "Thank you for using the AI Strategy Module!"
}

# Main uninstallation function
main() {
    echo "AI Strategy Module Uninstaller"
    echo "=============================="
    echo ""
    
    # Parse command line arguments
    local force=false
    local keep_config=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --force)
                force=true
                shift
                ;;
            --keep-config)
                keep_config=true
                shift
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  --force         Skip confirmation prompts"
                echo "  --keep-config   Preserve configuration directory"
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
    
    # Confirmation prompt
    if [[ "$force" == "false" ]]; then
        echo "This will remove the AI Strategy Module and all its components."
        echo ""
        read -p "Are you sure you want to continue? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            echo "Uninstallation cancelled."
            exit 0
        fi
        echo ""
    fi
    
    # Run uninstallation steps
    kill_daemon_processes
    stop_systemd_service
    remove_daemon_binary
    remove_shell_integration
    cleanup_temp_files
    
    if [[ "$keep_config" == "false" ]]; then
        handle_configuration
    else
        log_info "Configuration directory preserved (--keep-config)"
    fi
    
    if verify_uninstallation; then
        print_post_uninstall_info
    else
        log_warning "Uninstallation completed with some remaining items. Please review the warnings above."
    fi
}

# Run main function with all arguments
main "$@"
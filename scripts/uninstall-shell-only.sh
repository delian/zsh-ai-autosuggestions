#!/bin/bash

# Uninstallation Script for AI Strategy Module (Shell-Only)
# Cleanly removes all components installed by the shell-only installer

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
    echo "================================================"
    echo "  AI Strategy Module - Shell-Only Uninstaller"
    echo "================================================"
    echo ""
    echo "This will remove all components installed by the"
    echo "shell-only installer for AI-powered zsh autosuggestions."
    echo ""
}

# Confirm uninstallation
confirm_uninstall() {
    echo "This will remove:"
    echo "  - Daemon binary: $USER_INSTALL_DIR/$DAEMON_BINARY"
    echo "  - Multi-provider configuration: $USER_CONFIG_DIR"
    echo "  - Provider setup helpers: $USER_CONFIG_DIR/helpers"
    echo "  - Cache data: ~/.cache/zsh-ai-daemon"
    echo "  - Shell integration from $ZSH_CONFIG"
    echo "  - PATH modifications"
    echo ""
    read -p "Are you sure you want to uninstall? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Uninstallation cancelled."
        exit 0
    fi
}

# Stop running daemon
stop_daemon() {
    log_info "Stopping running daemon..."
    
    # Try to find and stop daemon processes
    local daemon_pids
    daemon_pids=$(pgrep -f "zsh-ai-daemon" 2>/dev/null || true)
    
    if [[ -n "$daemon_pids" ]]; then
        log_info "Found running daemon processes: $daemon_pids"
        
        # Try graceful shutdown first
        for pid in $daemon_pids; do
            if kill -TERM "$pid" 2>/dev/null; then
                log_info "Sent TERM signal to daemon PID $pid"
            fi
        done
        
        # Wait a moment for graceful shutdown
        sleep 2
        
        # Force kill if still running
        daemon_pids=$(pgrep -f "zsh-ai-daemon" 2>/dev/null || true)
        if [[ -n "$daemon_pids" ]]; then
            for pid in $daemon_pids; do
                if kill -KILL "$pid" 2>/dev/null; then
                    log_info "Force killed daemon PID $pid"
                fi
            done
        fi
        
        log_success "Daemon processes stopped"
    else
        log_info "No running daemon processes found"
    fi
    
    # Clean up daemon files
    local daemon_files=(
        "/tmp/zsh-ai-daemon-$USER.sock"
        "/tmp/zsh-ai-daemon-$USER.lock"
        "/tmp/zsh-ai-daemon-$USER.pid"
        "/tmp/zsh-ai-daemon.sock"
        "/tmp/zsh-ai-daemon.lock"
        "/tmp/zsh-ai-daemon.pid"
    )
    
    for file in "${daemon_files[@]}"; do
        if [[ -f "$file" ]] || [[ -S "$file" ]]; then
            rm -f "$file" 2>/dev/null && log_info "Removed: $file"
        fi
    done
}

# Remove daemon binary
remove_daemon_binary() {
    log_info "Removing daemon binary..."
    
    local binary_path="$USER_INSTALL_DIR/$DAEMON_BINARY"
    if [[ -f "$binary_path" ]]; then
        if rm -f "$binary_path"; then
            log_success "Removed daemon binary: $binary_path"
        else
            log_error "Failed to remove daemon binary: $binary_path"
        fi
    else
        log_info "Daemon binary not found at: $binary_path"
    fi
}

# Remove configuration and data directories
remove_directories() {
    log_info "Removing configuration and data directories..."
    
    local dirs=(
        "$USER_CONFIG_DIR"
        "$HOME/.cache/zsh-ai-daemon"
        "$HOME/.local/share/zsh-ai-daemon"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            if rm -rf "$dir"; then
                log_success "Removed directory: $dir"
            else
                log_error "Failed to remove directory: $dir"
            fi
        else
            log_info "Directory not found: $dir"
        fi
    done
}

# Remove shell integration
remove_shell_integration() {
    log_info "Removing shell integration..."
    
    if [[ ! -f "$ZSH_CONFIG" ]]; then
        log_info "Shell configuration file not found: $ZSH_CONFIG"
        return 0
    fi
    
    # Create backup
    local backup_file="$ZSH_CONFIG.backup-uninstall.$(date +%Y%m%d_%H%M%S)"
    if cp "$ZSH_CONFIG" "$backup_file"; then
        log_info "Created backup: $backup_file"
    else
        log_warning "Failed to create backup of $ZSH_CONFIG"
    fi
    
    # Remove AI strategy integration
    local temp_file=$(mktemp)
    local in_ai_section=false
    local removed_lines=0
    
    while IFS= read -r line; do
        # Check for start of AI section
        if [[ "$line" =~ "AI Strategy Module" ]] || [[ "$line" =~ "zsh-ai-daemon installer" ]]; then
            in_ai_section=true
            ((removed_lines++))
            continue
        fi
        
        # Check for end of AI section (empty line after exports)
        if [[ "$in_ai_section" == "true" ]]; then
            if [[ "$line" =~ ^export\ ZSH_AUTOSUGGEST_STRATEGY ]] || \
               [[ "$line" =~ ^export\ ZSH_AUTOSUGGEST_AI_ ]] || \
               [[ "$line" =~ ^source.*zsh-ai-strategy ]] || \
               [[ "$line" =~ "Added by zsh-ai-daemon installer" ]] || \
               [[ -z "$line" && $removed_lines -gt 0 ]]; then
                ((removed_lines++))
                continue
            else
                in_ai_section=false
            fi
        fi
        
        # Keep line if not in AI section
        if [[ "$in_ai_section" == "false" ]]; then
            echo "$line" >> "$temp_file"
        else
            ((removed_lines++))
        fi
    done < "$ZSH_CONFIG"
    
    # Replace original file
    if mv "$temp_file" "$ZSH_CONFIG"; then
        log_success "Removed shell integration from $ZSH_CONFIG ($removed_lines lines removed)"
    else
        log_error "Failed to update $ZSH_CONFIG"
        rm -f "$temp_file"
    fi
}

# Remove PATH modifications
remove_path_modifications() {
    log_info "Removing PATH modifications..."
    
    local shell_configs=(
        "$HOME/.zshrc"
        "$HOME/.zprofile"
        "$HOME/.profile"
    )
    
    for config in "${shell_configs[@]}"; do
        if [[ -f "$config" ]]; then
            # Check if file contains our PATH modification
            if grep -q "$USER_INSTALL_DIR" "$config" 2>/dev/null; then
                log_info "Found PATH modification in $config"
                
                # Create backup
                local backup_file="$config.backup-path-uninstall.$(date +%Y%m%d_%H%M%S)"
                cp "$config" "$backup_file" 2>/dev/null && log_info "Created backup: $backup_file"
                
                # Remove PATH lines
                local temp_file=$(mktemp)
                local removed_lines=0
                
                while IFS= read -r line; do
                    if [[ "$line" =~ "Added by zsh-ai-daemon installer" ]] || \
                       [[ "$line" =~ "$USER_INSTALL_DIR" ]]; then
                        ((removed_lines++))
                        continue
                    fi
                    echo "$line" >> "$temp_file"
                done < "$config"
                
                # Replace original file
                if mv "$temp_file" "$config"; then
                    log_success "Removed PATH modifications from $config ($removed_lines lines removed)"
                else
                    log_error "Failed to update $config"
                    rm -f "$temp_file"
                fi
            fi
        fi
    done
}

# Clean up temporary files
cleanup_temp_files() {
    log_info "Cleaning up temporary files..."
    
    # Remove session-specific files
    local temp_patterns=(
        "/tmp/zsh-ai-session-*"
        "/tmp/zsh-ai-daemon-*.log"
    )
    
    for pattern in "${temp_patterns[@]}"; do
        local files
        files=$(ls $pattern 2>/dev/null || true)
        if [[ -n "$files" ]]; then
            rm -rf $files 2>/dev/null && log_info "Removed temporary files: $pattern"
        fi
    done
}

# Verify uninstallation
verify_uninstall() {
    log_info "Verifying uninstallation..."
    
    local remaining_items=()
    
    # Check daemon binary
    if [[ -f "$USER_INSTALL_DIR/$DAEMON_BINARY" ]]; then
        remaining_items+=("Daemon binary: $USER_INSTALL_DIR/$DAEMON_BINARY")
    fi
    
    # Check directories
    local dirs=(
        "$USER_CONFIG_DIR"
        "$HOME/.cache/zsh-ai-daemon"
        "$HOME/.local/share/zsh-ai-daemon"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            remaining_items+=("Directory: $dir")
        fi
    done
    
    # Check shell integration
    if [[ -f "$ZSH_CONFIG" ]] && grep -q "zsh-ai-strategy" "$ZSH_CONFIG" 2>/dev/null; then
        remaining_items+=("Shell integration in $ZSH_CONFIG")
    fi
    
    # Check running processes
    local daemon_pids
    daemon_pids=$(pgrep -f "zsh-ai-daemon" 2>/dev/null || true)
    if [[ -n "$daemon_pids" ]]; then
        remaining_items+=("Running daemon processes: $daemon_pids")
    fi
    
    if [[ ${#remaining_items[@]} -gt 0 ]]; then
        log_warning "Uninstallation verification found remaining items:"
        for item in "${remaining_items[@]}"; do
            echo "  - $item"
        done
        echo ""
        echo "You may need to manually remove these items."
        return 1
    fi
    
    log_success "Uninstallation verification passed - all components removed"
    return 0
}

# Print post-uninstall instructions
print_post_uninstall_instructions() {
    echo ""
    echo "🗑️  Uninstallation completed!"
    echo ""
    echo "Final steps:"
    echo ""
    echo "1. Restart your shell or run:"
    echo "   source ~/.zshrc"
    echo ""
    echo "2. If you want to remove zsh-autosuggestions as well:"
    echo "   (This was not installed by our installer)"
    echo "   Remove it manually from your shell configuration"
    echo ""
    echo "3. Check for any remaining configuration in:"
    echo "   ~/.zshrc, ~/.zprofile, ~/.profile"
    echo ""
    echo "Backup files created during uninstallation:"
    local backups
    backups=$(ls "$HOME"/.zshrc.backup*uninstall* 2>/dev/null || true)
    if [[ -n "$backups" ]]; then
        echo "$backups" | while read -r backup; do
            echo "  - $backup"
        done
    else
        echo "  (No backup files created)"
    fi
    echo ""
    echo "Thank you for using the AI Strategy Module!"
}

# Main uninstallation function
main() {
    print_banner
    
    # Parse command line arguments
    local force=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --force)
                force=true
                shift
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Uninstaller for AI Strategy Module (shell-only installation)"
                echo ""
                echo "Options:"
                echo "  --force    Skip confirmation prompt"
                echo "  --help, -h Show this help message"
                echo ""
                echo "This uninstaller removes:"
                echo "  ✓ Daemon binary and processes"
                echo "  ✓ Configuration and cache directories"
                echo "  ✓ Shell integration"
                echo "  ✓ PATH modifications"
                echo "  ✓ Temporary files"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                echo "Use --help for usage information"
                exit 1
                ;;
        esac
    done
    
    # Confirm uninstallation unless forced
    if [[ "$force" != "true" ]]; then
        confirm_uninstall
    fi
    
    # Run uninstallation steps
    stop_daemon
    remove_daemon_binary
    remove_directories
    remove_shell_integration
    remove_path_modifications
    cleanup_temp_files
    
    if verify_uninstall; then
        print_post_uninstall_instructions
        echo ""
        echo "Uninstallation completed successfully! 👋"
    else
        log_warning "Uninstallation completed with some remaining items."
        echo "Please check the verification output above."
    fi
}

# Run main function with all arguments
main "$@"
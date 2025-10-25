#!/bin/bash

# Configuration Management Utility for AI Strategy Module
# Provides tools for managing daemon configuration

set -e

# Configuration
CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
CONFIG_FILE="$CONFIG_DIR/config.toml"
DAEMON_SOCKET="/tmp/zsh-ai-daemon.sock"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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

# Check if daemon is running
check_daemon() {
    if [[ -S "$DAEMON_SOCKET" ]]; then
        if echo '{"type":"Ping","id":"config_check"}' | nc -U "$DAEMON_SOCKET" >/dev/null 2>&1; then
            return 0
        fi
    fi
    return 1
}

# Send IPC command to daemon
send_ipc_command() {
    local command="$1"
    local timeout="${2:-5}"
    
    if ! check_daemon; then
        log_error "Daemon is not running or not accessible"
        return 1
    fi
    
    echo "$command" | timeout "$timeout" nc -U "$DAEMON_SOCKET" 2>/dev/null
}

# Get current configuration from daemon
get_config() {
    log_info "Retrieving current configuration from daemon..."
    
    local response
    response=$(send_ipc_command '{"type":"GetConfig","id":"get_config"}')
    
    if [[ -n "$response" ]]; then
        echo "$response" | jq -r '.config // empty' 2>/dev/null
    else
        log_error "Failed to retrieve configuration from daemon"
        return 1
    fi
}

# Display configuration in human-readable format
show_config() {
    log_info "Current daemon configuration:"
    echo ""
    
    local config
    if config=$(get_config); then
        echo "$config" | jq -r '
            "Version: " + .version,
            "OpenAI Model: " + .openai_model,
            "Cache Size: " + (.cache_size_mb | tostring) + " MB",
            "Cache TTL: " + (.cache_ttl_secs | tostring) + " seconds",
            "Socket Path: " + .socket_path,
            "Enabled: " + (.enabled | tostring),
            "Log Level: " + .log_level,
            "Share History: " + (.privacy_share_history | tostring),
            "Share Environment: " + (.privacy_share_env | tostring)
        '
    else
        log_error "Failed to retrieve configuration"
        return 1
    fi
}

# Update runtime configuration
update_config() {
    local key="$1"
    local value="$2"
    
    if [[ -z "$key" || -z "$value" ]]; then
        log_error "Usage: update_config <key> <value>"
        return 1
    fi
    
    log_info "Updating configuration: $key = $value"
    
    local update_json
    case "$key" in
        "enabled")
            update_json="{\"type\":\"UpdateConfig\",\"id\":\"update_config\",\"updates\":{\"enabled\":$value}}"
            ;;
        "log_level")
            update_json="{\"type\":\"UpdateConfig\",\"id\":\"update_config\",\"updates\":{\"log_level\":\"$value\"}}"
            ;;
        "debug")
            update_json="{\"type\":\"UpdateConfig\",\"id\":\"update_config\",\"updates\":{\"debug\":$value}}"
            ;;
        "monitor_performance")
            update_json="{\"type\":\"UpdateConfig\",\"id\":\"update_config\",\"updates\":{\"monitor_performance\":$value}}"
            ;;
        *)
            # Custom setting
            update_json="{\"type\":\"UpdateConfig\",\"id\":\"update_config\",\"updates\":{\"custom_settings\":{\"$key\":\"$value\"}}}"
            ;;
    esac
    
    local response
    response=$(send_ipc_command "$update_json")
    
    if echo "$response" | jq -e '.type == "ConfigUpdated"' >/dev/null 2>&1; then
        local message
        message=$(echo "$response" | jq -r '.message')
        log_success "$message"
    else
        local error_msg
        error_msg=$(echo "$response" | jq -r '.message // "Unknown error"')
        log_error "Failed to update configuration: $error_msg"
        return 1
    fi
}

# Reload configuration from file
reload_config() {
    log_info "Reloading configuration from file..."
    
    local response
    response=$(send_ipc_command '{"type":"ReloadConfig","id":"reload_config"}')
    
    if echo "$response" | jq -e '.type == "ConfigReloaded"' >/dev/null 2>&1; then
        local message
        message=$(echo "$response" | jq -r '.message')
        log_success "$message"
    else
        local error_msg
        error_msg=$(echo "$response" | jq -r '.message // "Unknown error"')
        log_error "Failed to reload configuration: $error_msg"
        return 1
    fi
}

# Validate configuration file
validate_config() {
    log_info "Validating configuration file..."
    
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "Configuration file not found: $CONFIG_FILE"
        return 1
    fi
    
    # Check TOML syntax
    if ! command -v toml >/dev/null 2>&1; then
        log_warning "toml command not found, skipping syntax validation"
    else
        if toml get "$CONFIG_FILE" . >/dev/null 2>&1; then
            log_success "Configuration file syntax is valid"
        else
            log_error "Configuration file has syntax errors"
            return 1
        fi
    fi
    
    # Check required fields
    local required_fields=("openai.api_key" "openai.model" "cache.max_size_mb" "ipc.socket_path")
    local missing_fields=()
    
    for field in "${required_fields[@]}"; do
        if ! grep -q "$(echo "$field" | cut -d. -f2)" "$CONFIG_FILE"; then
            missing_fields+=("$field")
        fi
    done
    
    if [[ ${#missing_fields[@]} -gt 0 ]]; then
        log_error "Missing required configuration fields:"
        for field in "${missing_fields[@]}"; do
            echo "  - $field"
        done
        return 1
    fi
    
    log_success "Configuration validation passed"
}

# Create configuration backup
backup_config() {
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "Configuration file not found: $CONFIG_FILE"
        return 1
    fi
    
    local backup_file="$CONFIG_FILE.backup.$(date +%Y%m%d_%H%M%S)"
    
    if cp "$CONFIG_FILE" "$backup_file"; then
        log_success "Configuration backed up to: $backup_file"
    else
        log_error "Failed to create configuration backup"
        return 1
    fi
}

# Restore configuration from backup
restore_config() {
    local backup_file="$1"
    
    if [[ -z "$backup_file" ]]; then
        log_info "Available backups:"
        ls -la "$CONFIG_DIR"/*.backup.* 2>/dev/null || {
            log_info "No backups found"
            return 1
        }
        echo ""
        read -p "Enter backup file path: " backup_file
    fi
    
    if [[ ! -f "$backup_file" ]]; then
        log_error "Backup file not found: $backup_file"
        return 1
    fi
    
    # Create current backup before restore
    backup_config
    
    if cp "$backup_file" "$CONFIG_FILE"; then
        log_success "Configuration restored from: $backup_file"
        
        # Reload if daemon is running
        if check_daemon; then
            reload_config
        fi
    else
        log_error "Failed to restore configuration"
        return 1
    fi
}

# Reset configuration to defaults
reset_config() {
    echo "This will reset the configuration to default values."
    echo "Current configuration will be backed up."
    echo ""
    read -p "Are you sure? (y/N): " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Reset cancelled"
        return 0
    fi
    
    # Create backup
    backup_config
    
    # Create default configuration
    cat > "$CONFIG_FILE" << 'EOF'
# AI Strategy Module Configuration - Reset to Defaults

version = "1.0"

[openai]
api_key = ""
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3
timeout_secs = 10
max_concurrent_requests = 5

[cache]
max_size_mb = 100
default_ttl_secs = 3600
cache_file = ""
persist = false

[ipc]
socket_path = "/tmp/zsh-ai-daemon.sock"
max_connections = 10
connection_timeout_secs = 30

[privacy]
share_history = true
share_env = false
sanitize_commands = true
exclude_patterns = ["*password*", "*secret*", "*token*", "*key*"]
max_history_size = 10

[runtime]
enabled = true
log_level = "info"
debug = false
monitor_performance = false
custom_settings = {}
EOF
    
    log_success "Configuration reset to defaults"
    
    # Reload if daemon is running
    if check_daemon; then
        reload_config
    fi
    
    log_warning "Don't forget to set your OpenAI API key!"
}

# Interactive configuration editor
edit_config() {
    local editor="${EDITOR:-nano}"
    
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "Configuration file not found: $CONFIG_FILE"
        return 1
    fi
    
    # Create backup before editing
    backup_config
    
    log_info "Opening configuration file in $editor..."
    
    if "$editor" "$CONFIG_FILE"; then
        log_success "Configuration file saved"
        
        # Validate after editing
        if validate_config; then
            # Reload if daemon is running
            if check_daemon; then
                reload_config
            fi
        else
            log_error "Configuration validation failed after editing"
            echo "Please fix the errors or restore from backup"
        fi
    else
        log_error "Editor exited with error"
        return 1
    fi
}

# Show daemon statistics
show_stats() {
    log_info "Retrieving daemon statistics..."
    
    local response
    response=$(send_ipc_command '{"type":"GetStats","id":"get_stats"}')
    
    if echo "$response" | jq -e '.type == "Stats"' >/dev/null 2>&1; then
        echo ""
        echo "$response" | jq -r '
            "Cache Size: " + (.cache_size | tostring) + " entries",
            "Cache Hits: " + (.cache_hits | tostring),
            "Cache Misses: " + (.cache_misses | tostring),
            "API Requests: " + (.api_requests | tostring),
            "Uptime: " + (.uptime_secs | tostring) + " seconds",
            "Memory Usage: " + (.memory_usage_mb | tostring) + " MB"
        '
    else
        local error_msg
        error_msg=$(echo "$response" | jq -r '.message // "Unknown error"')
        log_error "Failed to retrieve statistics: $error_msg"
        return 1
    fi
}

# Display help
show_help() {
    cat << 'EOF'
Configuration Manager for AI Strategy Module

Usage: config-manager.sh <command> [arguments]

Commands:
  show              Display current configuration
  update <key> <val> Update runtime configuration setting
  reload            Reload configuration from file
  validate          Validate configuration file syntax
  backup            Create configuration backup
  restore [file]    Restore configuration from backup
  reset             Reset configuration to defaults
  edit              Edit configuration file interactively
  stats             Show daemon statistics
  help              Show this help message

Runtime Configuration Keys:
  enabled           Enable/disable AI suggestions (true/false)
  log_level         Set logging level (error/warn/info/debug/trace)
  debug             Enable debug mode (true/false)
  monitor_performance Enable performance monitoring (true/false)
  <custom_key>      Set custom configuration value

Examples:
  config-manager.sh show
  config-manager.sh update enabled false
  config-manager.sh update log_level debug
  config-manager.sh reload
  config-manager.sh backup
  config-manager.sh edit

Configuration File: ~/.config/zsh-ai-daemon/config.toml
EOF
}

# Main function
main() {
    local command="${1:-help}"
    
    case "$command" in
        "show")
            show_config
            ;;
        "update")
            update_config "$2" "$3"
            ;;
        "reload")
            reload_config
            ;;
        "validate")
            validate_config
            ;;
        "backup")
            backup_config
            ;;
        "restore")
            restore_config "$2"
            ;;
        "reset")
            reset_config
            ;;
        "edit")
            edit_config
            ;;
        "stats")
            show_stats
            ;;
        "help"|"--help"|"-h")
            show_help
            ;;
        *)
            log_error "Unknown command: $command"
            echo ""
            show_help
            exit 1
            ;;
    esac
}

# Check dependencies
check_dependencies() {
    local missing_deps=()
    
    if ! command -v jq >/dev/null 2>&1; then
        missing_deps+=("jq")
    fi
    
    if ! command -v nc >/dev/null 2>&1; then
        missing_deps+=("nc")
    fi
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        log_error "Missing required dependencies: ${missing_deps[*]}"
        echo "Please install them and try again."
        exit 1
    fi
}

# Run main function
check_dependencies
main "$@"
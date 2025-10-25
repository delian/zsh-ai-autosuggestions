#!/bin/bash

# Daemon Service Management Utility for AI Strategy Module
# Provides comprehensive daemon lifecycle management

set -e

# Configuration
DAEMON_BINARY="zsh-ai-daemon"
CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
CONFIG_FILE="$CONFIG_DIR/config.toml"
SYSTEMD_USER_DIR="$HOME/.config/systemd/user"
SERVICE_NAME="zsh-ai-daemon.service"
LOG_DIR="$HOME/.local/share/zsh-ai-daemon/logs"
PID_FILE="/tmp/zsh-ai-daemon.pid"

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

# Check if systemd is available
has_systemd() {
    command -v systemctl >/dev/null 2>&1
}

# Check if daemon binary exists
check_daemon_binary() {
    if ! command -v "$DAEMON_BINARY" >/dev/null 2>&1; then
        log_error "Daemon binary '$DAEMON_BINARY' not found in PATH"
        log_info "Please install the daemon first using the installation script"
        return 1
    fi
    return 0
}

# Check if configuration exists
check_configuration() {
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "Configuration file not found: $CONFIG_FILE"
        log_info "Please create a configuration file or run the installation script"
        return 1
    fi
    return 0
}

# Get daemon status
get_daemon_status() {
    if has_systemd && systemctl --user list-unit-files | grep -q "$SERVICE_NAME"; then
        # Using systemd
        if systemctl --user is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
            echo "running (systemd)"
        elif systemctl --user is-enabled --quiet "$SERVICE_NAME" 2>/dev/null; then
            echo "stopped (systemd, enabled)"
        else
            echo "stopped (systemd, disabled)"
        fi
    else
        # Manual process management
        if [[ -f "$PID_FILE" ]]; then
            local pid
            pid=$(cat "$PID_FILE" 2>/dev/null)
            if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                echo "running (manual, PID: $pid)"
            else
                echo "stopped (stale PID file)"
            fi
        else
            # Check for running processes
            local pids
            pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || true)
            if [[ -n "$pids" ]]; then
                echo "running (manual, PIDs: $pids)"
            else
                echo "stopped"
            fi
        fi
    fi
}

# Start daemon
start_daemon() {
    log_info "Starting ZSH AI daemon..."
    
    # Check prerequisites
    check_daemon_binary || return 1
    check_configuration || return 1
    
    local status
    status=$(get_daemon_status)
    
    if [[ "$status" == *"running"* ]]; then
        log_warning "Daemon is already running: $status"
        return 0
    fi
    
    if has_systemd && [[ -f "$SYSTEMD_USER_DIR/$SERVICE_NAME" ]]; then
        # Start with systemd
        log_info "Starting daemon with systemd..."
        
        if systemctl --user start "$SERVICE_NAME"; then
            log_success "Daemon started successfully"
            
            # Wait for startup
            sleep 2
            
            # Verify it's running
            if systemctl --user is-active --quiet "$SERVICE_NAME"; then
                log_success "Daemon is running and healthy"
            else
                log_error "Daemon failed to start properly"
                show_logs
                return 1
            fi
        else
            log_error "Failed to start daemon with systemd"
            return 1
        fi
    else
        # Start manually
        log_info "Starting daemon manually..."
        
        # Create log directory
        mkdir -p "$LOG_DIR"
        
        # Start daemon in background
        local log_file="$LOG_DIR/daemon.log"
        
        if nohup "$DAEMON_BINARY" --config "$CONFIG_FILE" >"$log_file" 2>&1 &; then
            local pid=$!
            echo "$pid" > "$PID_FILE"
            
            log_success "Daemon started with PID: $pid"
            log_info "Logs: $log_file"
            
            # Wait for startup
            sleep 2
            
            # Verify it's running
            if kill -0 "$pid" 2>/dev/null; then
                log_success "Daemon is running and healthy"
            else
                log_error "Daemon failed to start properly"
                show_logs
                return 1
            fi
        else
            log_error "Failed to start daemon manually"
            return 1
        fi
    fi
}

# Stop daemon
stop_daemon() {
    log_info "Stopping ZSH AI daemon..."
    
    local status
    status=$(get_daemon_status)
    
    if [[ "$status" == *"stopped"* ]]; then
        log_warning "Daemon is already stopped"
        return 0
    fi
    
    if has_systemd && systemctl --user list-unit-files | grep -q "$SERVICE_NAME"; then
        # Stop with systemd
        log_info "Stopping daemon with systemd..."
        
        if systemctl --user stop "$SERVICE_NAME"; then
            log_success "Daemon stopped successfully"
        else
            log_error "Failed to stop daemon with systemd"
            return 1
        fi
    else
        # Stop manually
        log_info "Stopping daemon manually..."
        
        local stopped=false
        
        # Try PID file first
        if [[ -f "$PID_FILE" ]]; then
            local pid
            pid=$(cat "$PID_FILE" 2>/dev/null)
            if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                if kill -TERM "$pid" 2>/dev/null; then
                    log_info "Sent SIGTERM to PID: $pid"
                    
                    # Wait for graceful shutdown
                    local count=0
                    while [[ $count -lt 10 ]] && kill -0 "$pid" 2>/dev/null; do
                        sleep 1
                        ((count++))
                    done
                    
                    if kill -0 "$pid" 2>/dev/null; then
                        log_warning "Graceful shutdown failed, force killing..."
                        kill -KILL "$pid" 2>/dev/null
                    fi
                    
                    stopped=true
                fi
            fi
            rm -f "$PID_FILE"
        fi
        
        # Kill any remaining processes
        local pids
        pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || true)
        if [[ -n "$pids" ]]; then
            log_info "Killing remaining daemon processes: $pids"
            echo "$pids" | xargs -r kill -TERM 2>/dev/null || true
            sleep 2
            echo "$pids" | xargs -r kill -KILL 2>/dev/null || true
            stopped=true
        fi
        
        if [[ "$stopped" == "true" ]]; then
            log_success "Daemon stopped successfully"
        else
            log_warning "No daemon processes found to stop"
        fi
    fi
}

# Restart daemon
restart_daemon() {
    log_info "Restarting ZSH AI daemon..."
    
    stop_daemon
    sleep 2
    start_daemon
}

# Reload daemon configuration
reload_daemon() {
    log_info "Reloading daemon configuration..."
    
    local status
    status=$(get_daemon_status)
    
    if [[ "$status" == *"stopped"* ]]; then
        log_error "Daemon is not running, cannot reload configuration"
        return 1
    fi
    
    if has_systemd && systemctl --user list-unit-files | grep -q "$SERVICE_NAME"; then
        # Reload with systemd
        if systemctl --user reload "$SERVICE_NAME"; then
            log_success "Configuration reloaded successfully"
        else
            log_warning "Systemd reload failed, trying restart..."
            restart_daemon
        fi
    else
        # Send HUP signal for manual processes
        if [[ -f "$PID_FILE" ]]; then
            local pid
            pid=$(cat "$PID_FILE" 2>/dev/null)
            if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                if kill -HUP "$pid" 2>/dev/null; then
                    log_success "Configuration reload signal sent to PID: $pid"
                else
                    log_error "Failed to send reload signal"
                    return 1
                fi
            else
                log_error "Invalid PID in PID file"
                return 1
            fi
        else
            log_warning "No PID file found, trying restart..."
            restart_daemon
        fi
    fi
}

# Enable daemon auto-start
enable_daemon() {
    if ! has_systemd; then
        log_error "Systemd not available, cannot enable auto-start"
        log_info "Consider adding the daemon to your shell startup scripts"
        return 1
    fi
    
    log_info "Enabling daemon auto-start..."
    
    # Check if service file exists
    if [[ ! -f "$SYSTEMD_USER_DIR/$SERVICE_NAME" ]]; then
        log_error "Systemd service file not found: $SYSTEMD_USER_DIR/$SERVICE_NAME"
        log_info "Please run the installation script to set up the service"
        return 1
    fi
    
    if systemctl --user enable "$SERVICE_NAME"; then
        log_success "Daemon auto-start enabled"
        
        # Also start if not running
        if ! systemctl --user is-active --quiet "$SERVICE_NAME"; then
            start_daemon
        fi
    else
        log_error "Failed to enable daemon auto-start"
        return 1
    fi
}

# Disable daemon auto-start
disable_daemon() {
    if ! has_systemd; then
        log_warning "Systemd not available, no auto-start to disable"
        return 0
    fi
    
    log_info "Disabling daemon auto-start..."
    
    if systemctl --user disable "$SERVICE_NAME" 2>/dev/null; then
        log_success "Daemon auto-start disabled"
    else
        log_info "Daemon auto-start was not enabled"
    fi
}

# Show daemon status
show_status() {
    log_info "ZSH AI Daemon Status"
    echo ""
    
    # Basic status
    local status
    status=$(get_daemon_status)
    echo "Status: $status"
    
    # Configuration
    if [[ -f "$CONFIG_FILE" ]]; then
        echo "Config: $CONFIG_FILE (exists)"
    else
        echo "Config: $CONFIG_FILE (missing)"
    fi
    
    # Binary
    if command -v "$DAEMON_BINARY" >/dev/null 2>&1; then
        local binary_path
        binary_path=$(command -v "$DAEMON_BINARY")
        echo "Binary: $binary_path"
    else
        echo "Binary: not found in PATH"
    fi
    
    # Systemd service
    if has_systemd; then
        if [[ -f "$SYSTEMD_USER_DIR/$SERVICE_NAME" ]]; then
            local enabled
            if systemctl --user is-enabled --quiet "$SERVICE_NAME" 2>/dev/null; then
                enabled="enabled"
            else
                enabled="disabled"
            fi
            echo "Service: $SYSTEMD_USER_DIR/$SERVICE_NAME ($enabled)"
        else
            echo "Service: not installed"
        fi
    else
        echo "Service: systemd not available"
    fi
    
    # Socket
    local socket_path
    if [[ -f "$CONFIG_FILE" ]]; then
        socket_path=$(grep -E '^socket_path\s*=' "$CONFIG_FILE" 2>/dev/null | cut -d'"' -f2 || echo "/tmp/zsh-ai-daemon.sock")
    else
        socket_path="/tmp/zsh-ai-daemon.sock"
    fi
    
    if [[ -S "$socket_path" ]]; then
        echo "Socket: $socket_path (exists)"
    else
        echo "Socket: $socket_path (missing)"
    fi
    
    # Resource usage (if running)
    if [[ "$status" == *"running"* ]]; then
        echo ""
        log_info "Resource Usage:"
        
        local pids
        pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || true)
        
        if [[ -n "$pids" ]]; then
            for pid in $pids; do
                if [[ -d "/proc/$pid" ]]; then
                    local mem_kb
                    mem_kb=$(awk '/VmRSS:/ {print $2}' "/proc/$pid/status" 2>/dev/null || echo "0")
                    local mem_mb=$((mem_kb / 1024))
                    
                    local cpu_time
                    cpu_time=$(ps -o time= -p "$pid" 2>/dev/null | tr -d ' ' || echo "00:00:00")
                    
                    echo "  PID $pid: ${mem_mb}MB RAM, ${cpu_time} CPU time"
                fi
            done
        fi
    fi
}

# Show daemon logs
show_logs() {
    local lines="${1:-50}"
    
    log_info "Showing last $lines lines of daemon logs..."
    echo ""
    
    if has_systemd && systemctl --user list-unit-files | grep -q "$SERVICE_NAME"; then
        # Show systemd logs
        if journalctl --user -u "$SERVICE_NAME" -n "$lines" --no-pager; then
            return 0
        else
            log_warning "Failed to retrieve systemd logs"
        fi
    fi
    
    # Show manual logs
    local log_file="$LOG_DIR/daemon.log"
    if [[ -f "$log_file" ]]; then
        tail -n "$lines" "$log_file"
    else
        log_warning "No log file found at: $log_file"
    fi
}

# Follow daemon logs
follow_logs() {
    log_info "Following daemon logs (Ctrl+C to stop)..."
    echo ""
    
    if has_systemd && systemctl --user list-unit-files | grep -q "$SERVICE_NAME"; then
        # Follow systemd logs
        journalctl --user -u "$SERVICE_NAME" -f --no-pager
    else
        # Follow manual logs
        local log_file="$LOG_DIR/daemon.log"
        if [[ -f "$log_file" ]]; then
            tail -f "$log_file"
        else
            log_error "No log file found at: $log_file"
            return 1
        fi
    fi
}

# Health check
health_check() {
    log_info "Performing daemon health check..."
    
    local issues=()
    
    # Check if daemon is running
    local status
    status=$(get_daemon_status)
    if [[ "$status" == *"stopped"* ]]; then
        issues+=("Daemon is not running")
    fi
    
    # Check configuration
    if [[ ! -f "$CONFIG_FILE" ]]; then
        issues+=("Configuration file missing")
    fi
    
    # Check binary
    if ! command -v "$DAEMON_BINARY" >/dev/null 2>&1; then
        issues+=("Daemon binary not found")
    fi
    
    # Check socket connectivity
    local socket_path="/tmp/zsh-ai-daemon.sock"
    if [[ -f "$CONFIG_FILE" ]]; then
        socket_path=$(grep -E '^socket_path\s*=' "$CONFIG_FILE" 2>/dev/null | cut -d'"' -f2 || echo "/tmp/zsh-ai-daemon.sock")
    fi
    
    if [[ -S "$socket_path" ]]; then
        if ! echo '{"type":"Ping","id":"health_check"}' | nc -U "$socket_path" >/dev/null 2>&1; then
            issues+=("Socket not responding")
        fi
    else
        issues+=("Socket file missing")
    fi
    
    # Report results
    if [[ ${#issues[@]} -eq 0 ]]; then
        log_success "Health check passed - daemon is healthy"
        return 0
    else
        log_error "Health check failed - found ${#issues[@]} issue(s):"
        for issue in "${issues[@]}"; do
            echo "  - $issue"
        done
        return 1
    fi
}

# Display help
show_help() {
    cat << 'EOF'
Daemon Manager for AI Strategy Module

Usage: daemon-manager.sh <command> [arguments]

Commands:
  start             Start the daemon
  stop              Stop the daemon
  restart           Restart the daemon
  reload            Reload daemon configuration
  enable            Enable daemon auto-start (systemd)
  disable           Disable daemon auto-start (systemd)
  status            Show daemon status and information
  logs [lines]      Show daemon logs (default: 50 lines)
  follow            Follow daemon logs in real-time
  health            Perform daemon health check
  help              Show this help message

Examples:
  daemon-manager.sh start
  daemon-manager.sh status
  daemon-manager.sh logs 100
  daemon-manager.sh health

The daemon can be managed either through systemd (if available) or manually.
Systemd provides better process management, logging, and auto-start capabilities.

Configuration: ~/.config/zsh-ai-daemon/config.toml
Service File: ~/.config/systemd/user/zsh-ai-daemon.service
EOF
}

# Main function
main() {
    local command="${1:-help}"
    
    case "$command" in
        "start")
            start_daemon
            ;;
        "stop")
            stop_daemon
            ;;
        "restart")
            restart_daemon
            ;;
        "reload")
            reload_daemon
            ;;
        "enable")
            enable_daemon
            ;;
        "disable")
            disable_daemon
            ;;
        "status")
            show_status
            ;;
        "logs")
            show_logs "$2"
            ;;
        "follow")
            follow_logs
            ;;
        "health")
            health_check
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

# Run main function
main "$@"
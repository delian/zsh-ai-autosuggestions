#!/bin/bash

# Monitoring and Logging Integration for AI Strategy Module
# Provides comprehensive monitoring, alerting, and log analysis

set -e

# Configuration
DAEMON_BINARY="zsh-ai-daemon"
CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
LOG_DIR="$HOME/.local/share/zsh-ai-daemon/logs"
METRICS_DIR="$HOME/.local/share/zsh-ai-daemon/metrics"
SOCKET_PATH="/tmp/zsh-ai-daemon.sock"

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

# Create directories
setup_directories() {
    mkdir -p "$LOG_DIR" "$METRICS_DIR"
}

# Get daemon statistics via IPC
get_daemon_stats() {
    if [[ -S "$SOCKET_PATH" ]]; then
        echo '{"type":"GetStats","id":"monitoring"}' | nc -U "$SOCKET_PATH" 2>/dev/null
    else
        echo '{"error":"Socket not available"}'
    fi
}

# Collect system metrics
collect_system_metrics() {
    local timestamp=$(date +%s)
    local metrics_file="$METRICS_DIR/system_$(date +%Y%m%d).json"
    
    # Get daemon process info
    local daemon_pids
    daemon_pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || echo "")
    
    local cpu_usage=0
    local memory_usage=0
    local process_count=0
    
    if [[ -n "$daemon_pids" ]]; then
        for pid in $daemon_pids; do
            if [[ -d "/proc/$pid" ]]; then
                # CPU usage (percentage)
                local cpu_percent
                cpu_percent=$(ps -o %cpu= -p "$pid" 2>/dev/null | tr -d ' ' || echo "0")
                cpu_usage=$(echo "$cpu_usage + $cpu_percent" | bc -l 2>/dev/null || echo "$cpu_usage")
                
                # Memory usage (KB)
                local mem_kb
                mem_kb=$(awk '/VmRSS:/ {print $2}' "/proc/$pid/status" 2>/dev/null || echo "0")
                memory_usage=$((memory_usage + mem_kb))
                
                ((process_count++))
            fi
        done
    fi
    
    # Convert memory to MB
    local memory_mb=$((memory_usage / 1024))
    
    # Get daemon-specific stats
    local daemon_stats
    daemon_stats=$(get_daemon_stats)
    
    # Create metrics entry
    local metrics_entry
    metrics_entry=$(cat << EOF
{
    "timestamp": $timestamp,
    "datetime": "$(date -Iseconds)",
    "system": {
        "cpu_usage_percent": $cpu_usage,
        "memory_usage_mb": $memory_mb,
        "process_count": $process_count,
        "daemon_pids": "$daemon_pids"
    },
    "daemon_stats": $daemon_stats
}
EOF
)
    
    # Append to metrics file
    echo "$metrics_entry" >> "$metrics_file"
}

# Analyze performance trends
analyze_performance() {
    local days="${1:-7}"
    
    log_info "Analyzing performance trends for the last $days days..."
    
    local start_date
    start_date=$(date -d "$days days ago" +%Y%m%d)
    
    local total_requests=0
    local total_cache_hits=0
    local total_cache_misses=0
    local avg_memory=0
    local max_memory=0
    local sample_count=0
    
    # Process metrics files
    for metrics_file in "$METRICS_DIR"/system_*.json; do
        if [[ -f "$metrics_file" ]]; then
            local file_date
            file_date=$(basename "$metrics_file" .json | cut -d_ -f2)
            
            if [[ "$file_date" -ge "$start_date" ]]; then
                while IFS= read -r line; do
                    if [[ -n "$line" ]]; then
                        # Extract metrics using jq if available
                        if command -v jq >/dev/null 2>&1; then
                            local memory
                            memory=$(echo "$line" | jq -r '.system.memory_usage_mb // 0' 2>/dev/null)
                            
                            local cache_hits
                            cache_hits=$(echo "$line" | jq -r '.daemon_stats.cache_hits // 0' 2>/dev/null)
                            
                            local cache_misses
                            cache_misses=$(echo "$line" | jq -r '.daemon_stats.cache_misses // 0' 2>/dev/null)
                            
                            local api_requests
                            api_requests=$(echo "$line" | jq -r '.daemon_stats.api_requests // 0' 2>/dev/null)
                            
                            # Accumulate totals
                            total_requests=$((total_requests + api_requests))
                            total_cache_hits=$((total_cache_hits + cache_hits))
                            total_cache_misses=$((total_cache_misses + cache_misses))
                            avg_memory=$((avg_memory + memory))
                            
                            if [[ $memory -gt $max_memory ]]; then
                                max_memory=$memory
                            fi
                            
                            ((sample_count++))
                        fi
                    fi
                done < "$metrics_file"
            fi
        fi
    done
    
    # Calculate averages
    if [[ $sample_count -gt 0 ]]; then
        avg_memory=$((avg_memory / sample_count))
        
        local cache_hit_rate=0
        if [[ $((total_cache_hits + total_cache_misses)) -gt 0 ]]; then
            cache_hit_rate=$(echo "scale=2; $total_cache_hits * 100 / ($total_cache_hits + $total_cache_misses)" | bc -l 2>/dev/null || echo "0")
        fi
        
        echo ""
        echo "Performance Analysis ($days days):"
        echo "=================================="
        echo "Total API Requests: $total_requests"
        echo "Cache Hit Rate: ${cache_hit_rate}%"
        echo "Average Memory Usage: ${avg_memory}MB"
        echo "Peak Memory Usage: ${max_memory}MB"
        echo "Data Points: $sample_count"
        
        # Performance recommendations
        echo ""
        echo "Recommendations:"
        if [[ $(echo "$cache_hit_rate < 70" | bc -l 2>/dev/null || echo "0") -eq 1 ]]; then
            echo "- Consider increasing cache TTL or size (low hit rate)"
        fi
        
        if [[ $max_memory -gt 200 ]]; then
            echo "- Monitor memory usage (peak: ${max_memory}MB)"
        fi
        
        if [[ $total_requests -gt 1000 ]]; then
            echo "- High API usage detected, ensure rate limiting is configured"
        fi
    else
        log_warning "No performance data found for the specified period"
    fi
}

# Check for performance issues
check_performance_issues() {
    log_info "Checking for performance issues..."
    
    local issues=()
    
    # Get current daemon stats
    local stats
    stats=$(get_daemon_stats)
    
    if echo "$stats" | jq -e '.error' >/dev/null 2>&1; then
        issues+=("Daemon not responding to IPC requests")
    else
        # Check memory usage
        local memory_usage
        memory_usage=$(echo "$stats" | jq -r '.memory_usage_mb // 0' 2>/dev/null)
        
        if [[ $(echo "$memory_usage > 200" | bc -l 2>/dev/null || echo "0") -eq 1 ]]; then
            issues+=("High memory usage: ${memory_usage}MB")
        fi
        
        # Check cache hit rate
        local cache_hits
        cache_hits=$(echo "$stats" | jq -r '.cache_hits // 0' 2>/dev/null)
        
        local cache_misses
        cache_misses=$(echo "$stats" | jq -r '.cache_misses // 0' 2>/dev/null)
        
        if [[ $((cache_hits + cache_misses)) -gt 10 ]]; then
            local hit_rate
            hit_rate=$(echo "scale=2; $cache_hits * 100 / ($cache_hits + $cache_misses)" | bc -l 2>/dev/null || echo "0")
            
            if [[ $(echo "$hit_rate < 50" | bc -l 2>/dev/null || echo "0") -eq 1 ]]; then
                issues+=("Low cache hit rate: ${hit_rate}%")
            fi
        fi
        
        # Check uptime
        local uptime
        uptime=$(echo "$stats" | jq -r '.uptime_secs // 0' 2>/dev/null)
        
        if [[ $uptime -lt 300 ]]; then
            issues+=("Daemon recently restarted (uptime: ${uptime}s)")
        fi
    fi
    
    # Check system resources
    local daemon_pids
    daemon_pids=$(pgrep -f "$DAEMON_BINARY" 2>/dev/null || echo "")
    
    if [[ -z "$daemon_pids" ]]; then
        issues+=("No daemon processes found")
    else
        # Check for multiple processes
        local process_count
        process_count=$(echo "$daemon_pids" | wc -w)
        
        if [[ $process_count -gt 1 ]]; then
            issues+=("Multiple daemon processes detected: $daemon_pids")
        fi
    fi
    
    # Check socket
    if [[ ! -S "$SOCKET_PATH" ]]; then
        issues+=("IPC socket missing: $SOCKET_PATH")
    fi
    
    # Report results
    if [[ ${#issues[@]} -eq 0 ]]; then
        log_success "No performance issues detected"
        return 0
    else
        log_warning "Found ${#issues[@]} performance issue(s):"
        for issue in "${issues[@]}"; do
            echo "  - $issue"
        done
        return 1
    fi
}

# Generate performance report
generate_report() {
    local output_file="${1:-$HOME/zsh-ai-daemon-report.txt}"
    
    log_info "Generating performance report..."
    
    {
        echo "ZSH AI Daemon Performance Report"
        echo "Generated: $(date)"
        echo "========================================"
        echo ""
        
        # Current status
        echo "Current Status:"
        echo "---------------"
        
        local status
        if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet zsh-ai-daemon.service 2>/dev/null; then
            status="Running (systemd)"
        elif [[ -n "$(pgrep -f "$DAEMON_BINARY" 2>/dev/null)" ]]; then
            status="Running (manual)"
        else
            status="Stopped"
        fi
        
        echo "Daemon Status: $status"
        
        # Current stats
        local stats
        stats=$(get_daemon_stats)
        
        if ! echo "$stats" | jq -e '.error' >/dev/null 2>&1; then
            echo "Cache Size: $(echo "$stats" | jq -r '.cache_size // "N/A"') entries"
            echo "Cache Hits: $(echo "$stats" | jq -r '.cache_hits // "N/A"')"
            echo "Cache Misses: $(echo "$stats" | jq -r '.cache_misses // "N/A"')"
            echo "API Requests: $(echo "$stats" | jq -r '.api_requests // "N/A"')"
            echo "Uptime: $(echo "$stats" | jq -r '.uptime_secs // "N/A"') seconds"
            echo "Memory Usage: $(echo "$stats" | jq -r '.memory_usage_mb // "N/A"') MB"
        fi
        
        echo ""
        
        # Performance analysis
        echo "Performance Analysis (7 days):"
        echo "------------------------------"
        analyze_performance 7
        
        echo ""
        
        # Performance issues
        echo "Performance Issues:"
        echo "------------------"
        if check_performance_issues; then
            echo "No issues detected"
        fi
        
        echo ""
        
        # Log analysis
        echo "Recent Log Entries:"
        echo "------------------"
        
        if command -v systemctl >/dev/null 2>&1 && systemctl --user list-unit-files | grep -q zsh-ai-daemon.service; then
            journalctl --user -u zsh-ai-daemon.service -n 10 --no-pager 2>/dev/null || echo "No systemd logs available"
        elif [[ -f "$LOG_DIR/daemon.log" ]]; then
            tail -n 10 "$LOG_DIR/daemon.log"
        else
            echo "No log files found"
        fi
        
    } > "$output_file"
    
    log_success "Report generated: $output_file"
}

# Start continuous monitoring
start_monitoring() {
    local interval="${1:-60}"
    
    log_info "Starting continuous monitoring (interval: ${interval}s)"
    log_info "Press Ctrl+C to stop"
    
    setup_directories
    
    while true; do
        collect_system_metrics
        
        # Check for issues every 5 minutes
        if [[ $(($(date +%s) % 300)) -eq 0 ]]; then
            if ! check_performance_issues >/dev/null 2>&1; then
                log_warning "Performance issues detected - check logs"
            fi
        fi
        
        sleep "$interval"
    done
}

# Clean old metrics
cleanup_metrics() {
    local days="${1:-30}"
    
    log_info "Cleaning metrics older than $days days..."
    
    local cutoff_date
    cutoff_date=$(date -d "$days days ago" +%Y%m%d)
    
    local cleaned=0
    
    for metrics_file in "$METRICS_DIR"/system_*.json; do
        if [[ -f "$metrics_file" ]]; then
            local file_date
            file_date=$(basename "$metrics_file" .json | cut -d_ -f2)
            
            if [[ "$file_date" -lt "$cutoff_date" ]]; then
                rm -f "$metrics_file"
                ((cleaned++))
            fi
        fi
    done
    
    log_success "Cleaned $cleaned old metrics files"
}

# Display help
show_help() {
    cat << 'EOF'
Monitoring and Logging Integration for AI Strategy Module

Usage: monitoring.sh <command> [arguments]

Commands:
  collect           Collect current system metrics
  analyze [days]    Analyze performance trends (default: 7 days)
  check             Check for performance issues
  report [file]     Generate performance report
  monitor [interval] Start continuous monitoring (default: 60s)
  cleanup [days]    Clean old metrics (default: 30 days)
  help              Show this help message

Examples:
  monitoring.sh collect
  monitoring.sh analyze 14
  monitoring.sh check
  monitoring.sh report ~/daemon-report.txt
  monitoring.sh monitor 30
  monitoring.sh cleanup 7

Metrics are stored in: ~/.local/share/zsh-ai-daemon/metrics/
Logs are stored in: ~/.local/share/zsh-ai-daemon/logs/
EOF
}

# Main function
main() {
    local command="${1:-help}"
    
    case "$command" in
        "collect")
            setup_directories
            collect_system_metrics
            log_success "Metrics collected"
            ;;
        "analyze")
            analyze_performance "$2"
            ;;
        "check")
            check_performance_issues
            ;;
        "report")
            generate_report "$2"
            ;;
        "monitor")
            start_monitoring "$2"
            ;;
        "cleanup")
            cleanup_metrics "$2"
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
    
    if ! command -v bc >/dev/null 2>&1; then
        missing_deps+=("bc")
    fi
    
    if ! command -v nc >/dev/null 2>&1; then
        missing_deps+=("nc")
    fi
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        log_error "Missing required dependencies: ${missing_deps[*]}"
        echo "Please install them and try again."
        exit 1
    fi
    
    if ! command -v jq >/dev/null 2>&1; then
        log_warning "jq not found - some features will be limited"
    fi
}

# Run main function
check_dependencies
main "$@"
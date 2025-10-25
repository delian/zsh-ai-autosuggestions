#!/usr/bin/env zsh

# AI Strategy Module for zsh-autosuggestions
# Provides OpenAI-powered command predictions
# 
# This module integrates with the existing zsh-autosuggestions plugin
# to provide AI-powered command completion using OpenAI's GPT models.

# Configuration variables with defaults
ZSH_AUTOSUGGEST_AI_ENABLED=${ZSH_AUTOSUGGEST_AI_ENABLED:-true}
ZSH_AUTOSUGGEST_AI_PRIORITY=${ZSH_AUTOSUGGEST_AI_PRIORITY:-1}
ZSH_AUTOSUGGEST_AI_CACHE_TTL=${ZSH_AUTOSUGGEST_AI_CACHE_TTL:-3600}
ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET=${ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET:-"/tmp/zsh-ai-daemon.sock"}
ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=${ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE:-10}
ZSH_AUTOSUGGEST_AI_TIMEOUT=${ZSH_AUTOSUGGEST_AI_TIMEOUT:-2}
ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=${ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH:-2}
ZSH_AUTOSUGGEST_AI_MAX_RETRIES=${ZSH_AUTOSUGGEST_AI_MAX_RETRIES:-2}

# User-space daemon installation configuration
ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR=${ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR:-"$HOME/.local/bin"}
ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR=${ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR:-"$HOME/.config/zsh-ai-daemon"}
ZSH_AUTOSUGGEST_AI_AUTO_INSTALL=${ZSH_AUTOSUGGEST_AI_AUTO_INSTALL:-true}
ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT=${ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT:-true}

# Strategy priority and fallback configuration
ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES=${ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES:-"history completion match_prev_cmd"}
ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION=${ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION:-"first"}  # first, last, before:<strategy>, after:<strategy>
ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=${ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR:-true}
ZSH_AUTOSUGGEST_AI_FALLBACK_TIMEOUT=${ZSH_AUTOSUGGEST_AI_FALLBACK_TIMEOUT:-1}
ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES=${ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES:-true}

# Multi-source suggestion coordination configuration
ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=${ZSH_AUTOSUGGEST_AI_MULTI_SOURCE:-false}
ZSH_AUTOSUGGEST_AI_MERGE_SUGGESTIONS=${ZSH_AUTOSUGGEST_AI_MERGE_SUGGESTIONS:-true}
ZSH_AUTOSUGGEST_AI_DEDUPLICATE=${ZSH_AUTOSUGGEST_AI_DEDUPLICATE:-true}
ZSH_AUTOSUGGEST_AI_SOURCE_WEIGHTS=${ZSH_AUTOSUGGEST_AI_SOURCE_WEIGHTS:-"ai:1.0 history:0.8 completion:0.6 match_prev_cmd:0.4"}
ZSH_AUTOSUGGEST_AI_MIN_CONFIDENCE=${ZSH_AUTOSUGGEST_AI_MIN_CONFIDENCE:-0.3}
ZSH_AUTOSUGGEST_AI_MAX_SUGGESTIONS=${ZSH_AUTOSUGGEST_AI_MAX_SUGGESTIONS:-3}
ZSH_AUTOSUGGEST_AI_INTELLIGENT_SELECTION=${ZSH_AUTOSUGGEST_AI_INTELLIGENT_SELECTION:-true}

# Privacy and security settings
ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=${ZSH_AUTOSUGGEST_AI_SHARE_HISTORY:-true}
ZSH_AUTOSUGGEST_AI_SHARE_ENV=${ZSH_AUTOSUGGEST_AI_SHARE_ENV:-false}
ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=${ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS:-true}
ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=${ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS:-("*password*" "*secret*" "*token*" "*key*" "*auth*" "*ssh*" "*gpg*")}
ZSH_AUTOSUGGEST_AI_FILTER_SENSITIVE_PATHS=${ZSH_AUTOSUGGEST_AI_FILTER_SENSITIVE_PATHS:-true}
ZSH_AUTOSUGGEST_AI_REDACT_CREDENTIALS=${ZSH_AUTOSUGGEST_AI_REDACT_CREDENTIALS:-true}
ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=${ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE:-1000}

# Multi-provider configuration
ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER=${ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER:-"openai"}
ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS=${ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS:-"ollama anthropic gemini"}
ZSH_AUTOSUGGEST_AI_LOCAL_ONLY=${ZSH_AUTOSUGGEST_AI_LOCAL_ONLY:-false}
ZSH_AUTOSUGGEST_AI_PROVIDER_TIMEOUT=${ZSH_AUTOSUGGEST_AI_PROVIDER_TIMEOUT:-5}
ZSH_AUTOSUGGEST_AI_PROVIDER_HEALTH_CHECK_INTERVAL=${ZSH_AUTOSUGGEST_AI_PROVIDER_HEALTH_CHECK_INTERVAL:-300}
ZSH_AUTOSUGGEST_AI_AUTO_PROVIDER_SWITCHING=${ZSH_AUTOSUGGEST_AI_AUTO_PROVIDER_SWITCHING:-true}

# Internal variables
_ZSH_AI_DAEMON_PID=""
_ZSH_AI_LAST_REQUEST_TIME=0
_ZSH_AI_REQUEST_COUNTER=0
_ZSH_AI_INITIALIZATION_DONE=false
_ZSH_AI_FALLBACK_MODE=false
_ZSH_AI_LAST_CONTEXT_HASH=""
_ZSH_AI_ORIGINAL_STRATEGY=""
_ZSH_AI_STRATEGY_REGISTERED=false
_ZSH_AI_FALLBACK_ACTIVE=false
_ZSH_AI_ERROR_COUNT=0
_ZSH_AI_MAX_CONSECUTIVE_ERRORS=3
_ZSH_AI_LAST_RECOVERY_CHECK=0
_ZSH_AI_SUGGESTION_CACHE=()
_ZSH_AI_SOURCE_PERFORMANCE=()
_ZSH_AI_LAST_MULTI_SOURCE_TIME=0

# Shell-based daemon management variables
_ZSH_AI_DAEMON_AUTO_START=${ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START:-true}
_ZSH_AI_DAEMON_MONITOR_ENABLED=${ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_ENABLED:-true}
_ZSH_AI_DAEMON_MONITOR_INTERVAL=${ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_INTERVAL:-30}
_ZSH_AI_DAEMON_LAST_MONITOR_CHECK=0
_ZSH_AI_DAEMON_RESTART_ATTEMPTS=0
_ZSH_AI_DAEMON_MAX_RESTART_ATTEMPTS=${ZSH_AUTOSUGGEST_AI_DAEMON_MAX_RESTART_ATTEMPTS:-5}
_ZSH_AI_DAEMON_RESTART_COOLDOWN=${ZSH_AUTOSUGGEST_AI_DAEMON_RESTART_COOLDOWN:-60}
_ZSH_AI_DAEMON_LAST_RESTART_TIME=0
_ZSH_AI_DAEMON_PROCESS_MONITOR_PID=""
_ZSH_AI_DAEMON_SHARED_SESSIONS=()
_ZSH_AI_DAEMON_SESSION_ID="$$"
_ZSH_AI_DAEMON_LOCK_FILE="/tmp/zsh-ai-daemon.lock"
_ZSH_AI_DAEMON_PID_FILE="/tmp/zsh-ai-daemon.pid"
_ZSH_AI_DAEMON_SESSION_START_TIME=0
_ZSH_AI_LAST_ORPHAN_CHECK=0
_ZSH_AI_LAST_COMPREHENSIVE_CHECK=0

# Enhanced error recovery variables
_ZSH_AI_RECOVERY_MODE=false
_ZSH_AI_LAST_ERROR_TYPE=""
_ZSH_AI_ERROR_HISTORY=()
_ZSH_AI_NOTIFICATION_SHOWN=false
_ZSH_AI_HEALTH_CHECK_INTERVAL=60
_ZSH_AI_LAST_HEALTH_CHECK=0
_ZSH_AI_DAEMON_RESTART_COUNT=0
_ZSH_AI_MAX_DAEMON_RESTARTS=5
_ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=false
_ZSH_AI_USER_NOTIFIED_ISSUES=()
_ZSH_AI_RECOVERY_STRATEGIES=("restart_daemon" "reset_connection" "fallback_mode" "disable_ai")
_ZSH_AI_CURRENT_RECOVERY_STRATEGY=0

# Multi-provider internal variables
_ZSH_AI_CURRENT_PROVIDER=""
_ZSH_AI_PROVIDER_HEALTH_STATUS=()
_ZSH_AI_LAST_PROVIDER_HEALTH_CHECK=0
_ZSH_AI_PROVIDER_FAILOVER_COUNT=0
_ZSH_AI_AVAILABLE_PROVIDERS=()
_ZSH_AI_PROVIDER_SWITCH_HISTORY=()
_ZSH_AI_PROVIDER_PERFORMANCE_METRICS=()

#
# Main AI strategy function
# This is called by zsh-autosuggestions to get AI-powered suggestions
# Follows the zsh-autosuggestions strategy interface convention with enhanced fallback
#
_zsh_autosuggest_strategy_ai() {
    # Validate configuration and initialization
    _zsh_ai_validate_config || return 1
    
    # Check if AI strategy is enabled
    [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" != "true" ]] && return 1
    
    # Check if we're in permanent fallback mode (too many consecutive errors)
    if [[ "$_ZSH_AI_FALLBACK_MODE" == "true" ]]; then
        _zsh_ai_try_fallback_strategies "$1"
        return $?
    fi
    
    # Use multi-source coordination if enabled
    if [[ "$ZSH_AUTOSUGGEST_AI_MULTI_SOURCE" == "true" ]]; then
        _zsh_autosuggest_strategy_ai_multi_source "$1"
        return $?
    fi
    
    local prefix="$1"
    
    # Temporarily disable debug output to prevent interference with autosuggestions
    local old_debug_state="$ZSH_AUTOSUGGEST_AI_DEBUG"
    ZSH_AUTOSUGGEST_AI_DEBUG=false
    
    # Validate input - skip empty or very short prefixes
    if [[ ${#prefix} -lt "$ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH" ]]; then
        ZSH_AUTOSUGGEST_AI_DEBUG="$old_debug_state"
        return 1
    fi
    
    # Ensure daemon is available with enhanced fallback handling (suppress output)
    if ! _zsh_ai_ensure_daemon 2>/dev/null; then
        _zsh_ai_handle_ai_failure "daemon_unavailable" 2>/dev/null
        _zsh_ai_try_fallback_strategies "$prefix" 2>/dev/null
        ZSH_AUTOSUGGEST_AI_DEBUG="$old_debug_state"
        return $?
    fi
    
    # Get AI suggestion with comprehensive error handling
    local suggestion
    local ai_success=false
    
    # Try to get AI suggestion with timeout (suppress debug output)
    {
        if suggestion=$(_zsh_ai_get_suggestion_with_timeout "$prefix" 2>/dev/null); then
            ai_success=true
            _ZSH_AI_ERROR_COUNT=0  # Reset error count on success
        else
            _zsh_ai_handle_ai_failure "suggestion_failed" 2>/dev/null
            
            # Try IPC recovery if suggestion failed
            if [[ "$ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR" == "true" ]]; then
                if _zsh_ai_recover_ipc_connection 2>/dev/null; then
                    if suggestion=$(_zsh_ai_get_suggestion_with_timeout "$prefix" 2>/dev/null); then
                        ai_success=true
                        _ZSH_AI_ERROR_COUNT=0
                    fi
                fi
            fi
        fi
    } 2>/dev/null
    
    # Return AI suggestion if successful and valid
    if [[ "$ai_success" == "true" && -n "$suggestion" && "$suggestion" != "$prefix" ]]; then
        # Ensure suggestion starts with the prefix (zsh-autosuggestions requirement)
        if [[ "$suggestion" == "$prefix"* ]]; then
            ZSH_AUTOSUGGEST_AI_DEBUG="$old_debug_state"
            echo "$suggestion"
            return 0
        fi
    fi
    
    # AI failed, try fallback strategies if enabled
    if [[ "$ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR" == "true" ]]; then
        _zsh_ai_try_fallback_strategies "$prefix" 2>/dev/null
        ZSH_AUTOSUGGEST_AI_DEBUG="$old_debug_state"
        return $?
    fi
    
    ZSH_AUTOSUGGEST_AI_DEBUG="$old_debug_state"
    return 1
}

#
# Validate AI strategy configuration
# Ensures all required settings are properly configured
#
_zsh_ai_validate_config() {
    # Skip validation if already done
    [[ "$_ZSH_AI_INITIALIZATION_DONE" == "true" ]] && return 0
    
    # Validate numeric configuration values
    if ! [[ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" =~ ^[0-9]+$ ]] || [[ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" -lt 1 ]]; then
        echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_TIMEOUT value. Using default: 2" >&2
        ZSH_AUTOSUGGEST_AI_TIMEOUT=2
    fi
    
    if ! [[ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" =~ ^[0-9]+$ ]] || [[ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" -lt 0 ]]; then
        echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE value. Using default: 10" >&2
        ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=10
    fi
    
    if ! [[ "$ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH" =~ ^[0-9]+$ ]] || [[ "$ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH" -lt 1 ]]; then
        echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH value. Using default: 2" >&2
        ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2
    fi
    
    # Validate boolean configuration values
    case "$ZSH_AUTOSUGGEST_AI_ENABLED" in
        true|false) ;;
        *) 
            echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_ENABLED value. Using default: true" >&2
            ZSH_AUTOSUGGEST_AI_ENABLED=true
            ;;
    esac
    
    case "$ZSH_AUTOSUGGEST_AI_SHARE_HISTORY" in
        true|false) ;;
        *) 
            echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_SHARE_HISTORY value. Using default: true" >&2
            ZSH_AUTOSUGGEST_AI_SHARE_HISTORY=true
            ;;
    esac
    
    case "$ZSH_AUTOSUGGEST_AI_SHARE_ENV" in
        true|false) ;;
        *) 
            echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_SHARE_ENV value. Using default: false" >&2
            ZSH_AUTOSUGGEST_AI_SHARE_ENV=false
            ;;
    esac
    
    case "$ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS" in
        true|false) ;;
        *) 
            echo "Warning: Invalid ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS value. Using default: true" >&2
            ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true
            ;;
    esac
    
    # Validate socket path
    if [[ -z "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        echo "Warning: Empty ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET. Using default: /tmp/zsh-ai-daemon.sock" >&2
        ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/zsh-ai-daemon.sock"
    fi
    
    _ZSH_AI_INITIALIZATION_DONE=true
    return 0
}

#
# Initialize AI strategy and daemon connection
# Sets up integration hooks with zsh-autosuggestions framework
#
_zsh_autosuggest_ai_setup() {
    # Validate configuration first
    _zsh_ai_validate_config
    
    # Check if AI strategy is enabled
    [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" != "true" ]] && return 0
    
    # Setup user-space daemon installation
    _zsh_ai_update_daemon_socket_path
    
    if ! _zsh_ai_setup_user_daemon_installation; then
        echo "Warning: Failed to setup user-space daemon installation" >&2
        ZSH_AUTOSUGGEST_AI_ENABLED=false
        _ZSH_AI_FALLBACK_MODE=true
        return 1
    fi
    
    # Check if daemon binary exists after setup
    if ! _zsh_ai_check_daemon_binary; then
        echo "Warning: zsh-ai-daemon binary not found after installation setup. AI suggestions disabled." >&2
        ZSH_AUTOSUGGEST_AI_ENABLED=false
        _ZSH_AI_FALLBACK_MODE=true
        return 1
    fi
    
    # Check for required dependencies
    if ! command -v jq >/dev/null 2>&1; then
        echo "Warning: jq not found. Required for AI strategy. AI suggestions disabled." >&2
        ZSH_AUTOSUGGEST_AI_ENABLED=false
        _ZSH_AI_FALLBACK_MODE=true
        return 1
    fi
    
    if ! command -v nc >/dev/null 2>&1; then
        echo "Warning: nc (netcat) not found. Required for daemon communication. AI suggestions disabled." >&2
        ZSH_AUTOSUGGEST_AI_ENABLED=false
        _ZSH_AI_FALLBACK_MODE=true
        return 1
    fi
    
    # Initialize session-based daemon lifecycle
    _zsh_ai_init_session_daemon
    
    # Try to handle daemon persistence from previous sessions
    if ! _zsh_ai_handle_daemon_persistence; then
        # Start daemon if not running
        _zsh_ai_start_daemon
    fi
    
    # Add cleanup hook for shell exit (this will be registered in session init)
    # The session hooks will handle both cleanup and periodic checks
    
    # Register AI strategy with enhanced integration
    _zsh_ai_register_strategy
}

#
# Register AI strategy with zsh-autosuggestions
# Enhanced integration with existing plugin framework and configurable priority
#
_zsh_ai_register_strategy() {
    # Check if zsh-autosuggestions is loaded
    if ! typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
        echo "Warning: zsh-autosuggestions not loaded. AI strategy registration skipped." >&2
        return 1
    fi
    
    # Skip if already registered
    [[ "$_ZSH_AI_STRATEGY_REGISTERED" == "true" ]] && return 0
    
    # Store original strategy configuration for restoration if needed
    _ZSH_AI_ORIGINAL_STRATEGY="$ZSH_AUTOSUGGEST_STRATEGY"
    
    # Build new strategy list with AI integration
    local new_strategy_list
    new_strategy_list=$(_zsh_ai_build_strategy_list)
    
    # Update the strategy configuration
    ZSH_AUTOSUGGEST_STRATEGY="$new_strategy_list"
    _ZSH_AI_STRATEGY_REGISTERED=true
    
    # Validate the final strategy configuration
    _zsh_ai_validate_strategy_configuration
    
    return 0
}

#
# Build strategy list with configurable AI positioning
# Supports various positioning options for maximum flexibility
#
_zsh_ai_build_strategy_list() {
    local existing_strategies=()
    local new_strategy_list=""
    
    # Parse existing strategies into array
    if [[ -n "$ZSH_AUTOSUGGEST_STRATEGY" ]]; then
        # Handle both array and string formats
        if [[ "${ZSH_AUTOSUGGEST_STRATEGY[1]}" != "$ZSH_AUTOSUGGEST_STRATEGY" ]]; then
            # Array format
            existing_strategies=("${ZSH_AUTOSUGGEST_STRATEGY[@]}")
        else
            # String format - split on spaces
            existing_strategies=(${=ZSH_AUTOSUGGEST_STRATEGY})
        fi
    fi
    
    # Remove 'ai' if already present to avoid duplicates
    existing_strategies=(${existing_strategies[@]:#ai})
    
    # Add fallback strategies if none exist and preservation is disabled
    if [[ ${#existing_strategies[@]} -eq 0 && "$ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES" != "true" ]]; then
        existing_strategies=(${=ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES})
    fi
    
    # Build new strategy list based on position configuration
    case "$ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION" in
        "first")
            new_strategy_list="ai ${existing_strategies[*]}"
            ;;
        "last")
            new_strategy_list="${existing_strategies[*]} ai"
            ;;
        before:*)
            local target_strategy="${ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION#before:}"
            new_strategy_list=$(_zsh_ai_insert_strategy_before "ai" "$target_strategy" "${existing_strategies[@]}")
            ;;
        after:*)
            local target_strategy="${ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION#after:}"
            new_strategy_list=$(_zsh_ai_insert_strategy_after "ai" "$target_strategy" "${existing_strategies[@]}")
            ;;
        *)
            # Default to priority-based positioning for backward compatibility
            if [[ "$ZSH_AUTOSUGGEST_AI_PRIORITY" -eq 1 ]]; then
                new_strategy_list="ai ${existing_strategies[*]}"
            else
                new_strategy_list="${existing_strategies[*]} ai"
            fi
            ;;
    esac
    
    # Clean up extra spaces
    echo "${new_strategy_list}" | tr -s ' ' | sed 's/^ *//;s/ *$//'
}

#
# Insert strategy before a target strategy
#
_zsh_ai_insert_strategy_before() {
    local new_strategy="$1"
    local target_strategy="$2"
    shift 2
    local strategies=("$@")
    local result=()
    local inserted=false
    
    for strategy in "${strategies[@]}"; do
        if [[ "$strategy" == "$target_strategy" && "$inserted" == "false" ]]; then
            result+=("$new_strategy")
            inserted=true
        fi
        result+=("$strategy")
    done
    
    # If target not found, add at the end
    if [[ "$inserted" == "false" ]]; then
        result+=("$new_strategy")
    fi
    
    echo "${result[*]}"
}

#
# Insert strategy after a target strategy
#
_zsh_ai_insert_strategy_after() {
    local new_strategy="$1"
    local target_strategy="$2"
    shift 2
    local strategies=("$@")
    local result=()
    local inserted=false
    
    for strategy in "${strategies[@]}"; do
        result+=("$strategy")
        if [[ "$strategy" == "$target_strategy" && "$inserted" == "false" ]]; then
            result+=("$new_strategy")
            inserted=true
        fi
    done
    
    # If target not found, add at the end
    if [[ "$inserted" == "false" ]]; then
        result+=("$new_strategy")
    fi
    
    echo "${result[*]}"
}

#
# Validate strategy configuration
# Ensures the final strategy list is valid and functional
#
_zsh_ai_validate_strategy_configuration() {
    local strategies=(${=ZSH_AUTOSUGGEST_STRATEGY})
    local valid_strategies=()
    
    # Check each strategy function exists
    for strategy in "${strategies[@]}"; do
        if typeset -f "_zsh_autosuggest_strategy_$strategy" >/dev/null 2>&1; then
            valid_strategies+=("$strategy")
        else
            echo "Warning: Strategy function '_zsh_autosuggest_strategy_$strategy' not found" >&2
        fi
    done
    
    # Ensure at least one valid strategy exists
    if [[ ${#valid_strategies[@]} -eq 0 ]]; then
        echo "Warning: No valid strategies found. Adding 'history' as fallback." >&2
        valid_strategies=("history")
    fi
    
    # Update strategy list with only valid strategies
    ZSH_AUTOSUGGEST_STRATEGY="${valid_strategies[*]}"
}

#
# Cleanup resources on shell exit
# Enhanced cleanup with strategy restoration and shell-based daemon management
#
_zsh_autosuggest_ai_cleanup() {
    # Unregister this session from daemon users
    _zsh_ai_unregister_daemon_session
    
    # Stop background monitor if running
    if [[ -n "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null
    fi
    
    # Check if we should shut down the daemon
    local should_shutdown_daemon=false
    
    # If no other sessions are using the daemon, shut it down
    if [[ ${#_ZSH_AI_DAEMON_SHARED_SESSIONS[@]} -eq 0 ]]; then
        should_shutdown_daemon=true
    fi
    
    # Send shutdown signal to daemon if we should shut it down
    if [[ "$should_shutdown_daemon" == "true" && -n "$_ZSH_AI_DAEMON_PID" ]]; then
        _zsh_ai_send_request '{"type":"Shutdown","id":"cleanup"}' >/dev/null 2>&1
        
        # Wait a moment for graceful shutdown
        sleep 0.5
        
        # Force kill if still running
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            _zsh_ai_stop_daemon_force
        fi
        
        # Clean up daemon files
        _zsh_ai_cleanup_daemon_files
        
        # Release daemon lock
        _zsh_ai_release_daemon_lock
    fi
    
    # Restore original strategy configuration if requested
    if [[ "$ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES" == "true" && -n "$_ZSH_AI_ORIGINAL_STRATEGY" ]]; then
        ZSH_AUTOSUGGEST_STRATEGY="$_ZSH_AI_ORIGINAL_STRATEGY"
    fi
    
    # Reset internal state
    _ZSH_AI_DAEMON_PID=""
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_STRATEGY_REGISTERED=false
    _ZSH_AI_FALLBACK_ACTIVE=false
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_ORIGINAL_STRATEGY=""
    _ZSH_AI_DAEMON_PROCESS_MONITOR_PID=""
    _ZSH_AI_DAEMON_SHARED_SESSIONS=()
}

#
# Ensure daemon is running and accessible
# Implements retry logic and graceful fallback
#
_zsh_ai_ensure_daemon() {
    local retries=0
    local max_retries="$ZSH_AUTOSUGGEST_AI_MAX_RETRIES"
    
    while [[ $retries -lt $max_retries ]]; do
        # Check if socket exists and is accessible
        if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
            # Test socket connectivity with a simple ping
            if _zsh_ai_ping_daemon; then
                return 0
            fi
        fi
        
        # Try to start daemon
        if _zsh_ai_start_daemon; then
            return 0
        fi
        
        ((retries++))
        [[ $retries -lt $max_retries ]] && sleep 0.2
    done
    
    # All retries failed
    echo "Warning: Failed to establish daemon connection after $max_retries attempts" >&2
    return 1
}

#
# Ping daemon to test connectivity
#
_zsh_ai_ping_daemon() {
    local ping_request='{"type":"Ping","id":"ping_test"}'
    local response
    
    response=$(_zsh_ai_send_request "$ping_request" 2>/dev/null)
    [[ -n "$response" ]] && return 0
    return 1
}

#
# Start the AI daemon with shell-based lifecycle management
#
_zsh_ai_start_daemon() {
    # Check if auto-start is disabled
    if [[ "$_ZSH_AI_DAEMON_AUTO_START" != "true" ]]; then
        return 1
    fi
    
    # Check if daemon is already running and responsive
    if _zsh_ai_is_daemon_running; then
        return 0
    fi
    
    # Check restart cooldown
    if ! _zsh_ai_check_restart_cooldown; then
        return 1
    fi
    
    # Try to acquire daemon lock for this session
    if ! _zsh_ai_acquire_daemon_lock; then
        # Another session is managing the daemon, try to connect to existing one
        return _zsh_ai_connect_to_existing_daemon
    fi
    
    # Clean up old socket and PID file
    _zsh_ai_cleanup_daemon_files
    
    # Start daemon in background with enhanced error handling
    local daemon_binary
    if ! daemon_binary=$(_zsh_ai_get_daemon_binary_path); then
        echo "Warning: Could not find daemon binary path" >&2
        _zsh_ai_release_daemon_lock
        return 1
    fi
    
    local daemon_cmd="'$daemon_binary' --socket '$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET'"
    
    # Add config file if it exists
    local config_file
    if config_file=$(_zsh_ai_get_user_config_path); then
        daemon_cmd="$daemon_cmd --config '$config_file'"
    fi
    
    # Start daemon with output redirection and environment variables
    local daemon_log="/tmp/zsh-ai-daemon-$$.log"
    
    # Preserve important environment variables for daemon
    local env_vars=""
    [[ -n "$OPENAI_API_KEY" ]] && env_vars="OPENAI_API_KEY='$OPENAI_API_KEY' "
    [[ -n "$ANTHROPIC_API_KEY" ]] && env_vars="${env_vars}ANTHROPIC_API_KEY='$ANTHROPIC_API_KEY' "
    [[ -n "$GEMINI_API_KEY" ]] && env_vars="${env_vars}GEMINI_API_KEY='$GEMINI_API_KEY' "
    
    # Start daemon with environment variables
    local full_cmd="${env_vars}${daemon_cmd}"
    
    # Debug output
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "DEBUG: Starting daemon with command: $full_cmd" >&2
        echo "DEBUG: Log file: $daemon_log" >&2
    fi
    
    if ! eval "$full_cmd" >"$daemon_log" 2>&1 & then
        echo "Warning: Failed to start zsh-ai-daemon process" >&2
        _zsh_ai_release_daemon_lock
        return 1
    fi
    
    _ZSH_AI_DAEMON_PID=$!
    _ZSH_AI_DAEMON_LAST_RESTART_TIME=$(date +%s)
    
    # Write PID to file for other sessions
    echo "$_ZSH_AI_DAEMON_PID" > "$_ZSH_AI_DAEMON_PID_FILE"
    
    # Wait for daemon to initialize (with timeout)
    if _zsh_ai_wait_for_daemon_startup; then
        # Start background monitoring if enabled
        if [[ "$_ZSH_AI_DAEMON_MONITOR_ENABLED" == "true" ]]; then
            _zsh_ai_start_daemon_monitor
        fi
        
        # Register this session as a daemon user
        _zsh_ai_register_daemon_session
        
        return 0
    else
        # Daemon failed to start properly
        echo "Warning: Daemon started but not responding" >&2
        _zsh_ai_stop_daemon_force
        _zsh_ai_release_daemon_lock
        return 1
    fi
}

#
# Shell-based daemon lifecycle management functions
#

#
# Check if daemon is running and responsive
#
_zsh_ai_is_daemon_running() {
    # Check if we have a PID and process is alive
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        # Check if socket exists and daemon responds
        if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon; then
            return 0
        fi
    fi
    
    # Check if there's a PID file from another session
    if [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        local stored_pid
        stored_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        if [[ -n "$stored_pid" ]] && kill -0 "$stored_pid" 2>/dev/null; then
            # Update our PID reference
            _ZSH_AI_DAEMON_PID="$stored_pid"
            # Test if daemon is responsive
            if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon; then
                return 0
            fi
        fi
    fi
    
    return 1
}

#
# Check restart cooldown to prevent rapid restart loops
#
_zsh_ai_check_restart_cooldown() {
    local current_time=$(date +%s)
    local time_since_restart=$((current_time - _ZSH_AI_DAEMON_LAST_RESTART_TIME))
    
    if [[ $time_since_restart -lt $_ZSH_AI_DAEMON_RESTART_COOLDOWN ]]; then
        local remaining=$((ZSH_AI_DAEMON_RESTART_COOLDOWN - time_since_restart))
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Daemon restart cooldown active: ${remaining}s remaining" >&2
        fi
        return 1
    fi
    
    return 0
}

#
# Acquire daemon management lock
#
_zsh_ai_acquire_daemon_lock() {
    # Use flock if available for atomic locking
    if command -v flock >/dev/null 2>&1; then
        # Try to acquire lock with timeout using flock
        local lock_fd
        exec {lock_fd}>"$_ZSH_AI_DAEMON_LOCK_FILE"
        if flock -n -x "$lock_fd" 2>/dev/null; then
            echo "$_ZSH_AI_DAEMON_SESSION_ID" >&"$lock_fd"
            exec {lock_fd}>&-
            return 0
        fi
        exec {lock_fd}>&-
        return 1
    else
        # Fallback to simple file-based locking
        if [[ -f "$_ZSH_AI_DAEMON_LOCK_FILE" ]]; then
            local lock_session
            lock_session=$(cat "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null)
            # Check if locking session still exists
            if [[ -n "$lock_session" ]] && kill -0 "$lock_session" 2>/dev/null; then
                return 1  # Lock held by active session
            fi
        fi
        
        # Acquire lock
        echo "$_ZSH_AI_DAEMON_SESSION_ID" > "$_ZSH_AI_DAEMON_LOCK_FILE"
        return 0
    fi
}

#
# Release daemon management lock
#
_zsh_ai_release_daemon_lock() {
    if [[ -f "$_ZSH_AI_DAEMON_LOCK_FILE" ]]; then
        local lock_session
        lock_session=$(cat "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null)
        if [[ "$lock_session" == "$_ZSH_AI_DAEMON_SESSION_ID" ]]; then
            rm -f "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null
        fi
    fi
}

#
# Connect to existing daemon from another session
#
_zsh_ai_connect_to_existing_daemon() {
    if [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        local stored_pid
        stored_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        if [[ -n "$stored_pid" ]] && kill -0 "$stored_pid" 2>/dev/null; then
            _ZSH_AI_DAEMON_PID="$stored_pid"
            if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon; then
                _zsh_ai_register_daemon_session
                return 0
            fi
        fi
    fi
    return 1
}

#
# Clean up daemon files
#
_zsh_ai_cleanup_daemon_files() {
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
    [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]] && rm -f "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null
}

#
# Wait for daemon startup with timeout
#
_zsh_ai_wait_for_daemon_startup() {
    local wait_time=0
    local max_wait=10
    local check_interval=0.5
    
    while [[ $wait_time -lt $max_wait ]]; do
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "DEBUG: Waiting for daemon startup... (${wait_time}s/${max_wait}s)" >&2
            echo "DEBUG: Socket exists: $([[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && echo "YES" || echo "NO")" >&2
        fi
        
        if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "DEBUG: Daemon startup successful after ${wait_time}s" >&2
            fi
            return 0
        fi
        sleep $check_interval
        wait_time=$(echo "$wait_time + $check_interval" | bc -l 2>/dev/null || echo $((wait_time + 1)))
    done
    
    return 1
}

#
# Start background daemon monitoring
#
_zsh_ai_start_daemon_monitor() {
    # Kill existing monitor if running
    if [[ -n "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null
    fi
    
    # Start new monitor in background
    _zsh_ai_daemon_monitor_loop &
    _ZSH_AI_DAEMON_PROCESS_MONITOR_PID=$!
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Started daemon monitor (PID: $_ZSH_AI_DAEMON_PROCESS_MONITOR_PID)" >&2
    fi
}

#
# Background daemon monitoring loop
#
_zsh_ai_daemon_monitor_loop() {
    while true; do
        sleep "$_ZSH_AI_DAEMON_MONITOR_INTERVAL"
        
        # Check if main shell session still exists
        if ! kill -0 "$_ZSH_AI_DAEMON_SESSION_ID" 2>/dev/null; then
            # Main session died, clean up
            _zsh_ai_cleanup_orphaned_daemon
            break
        fi
        
        # Check daemon health
        if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && ! kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            # Daemon died, attempt restart
            if [[ "$_ZSH_AI_DAEMON_AUTO_START" == "true" ]]; then
                _zsh_ai_restart_daemon_background
            fi
        fi
    done
}

#
# Restart daemon in background monitor
#
_zsh_ai_restart_daemon_background() {
    local current_time=$(date +%s)
    
    # Check restart attempts and cooldown
    if [[ $_ZSH_AI_DAEMON_RESTART_ATTEMPTS -ge $_ZSH_AI_DAEMON_MAX_RESTART_ATTEMPTS ]]; then
        local time_since_restart=$((current_time - _ZSH_AI_DAEMON_LAST_RESTART_TIME))
        if [[ $time_since_restart -lt $_ZSH_AI_DAEMON_RESTART_COOLDOWN ]]; then
            return 1
        fi
        # Reset attempts after cooldown
        _ZSH_AI_DAEMON_RESTART_ATTEMPTS=0
    fi
    
    ((_ZSH_AI_DAEMON_RESTART_ATTEMPTS++))
    
    # Clean up and restart
    _zsh_ai_cleanup_daemon_files
    
    # Start daemon
    local daemon_binary
    if ! daemon_binary=$(_zsh_ai_get_daemon_binary_path); then
        return 1
    fi
    
    local daemon_cmd="'$daemon_binary' --socket '$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET'"
    local config_file
    if config_file=$(_zsh_ai_get_user_config_path); then
        daemon_cmd="$daemon_cmd --config '$config_file'"
    fi
    
    # Preserve important environment variables for daemon
    local env_vars=""
    [[ -n "$OPENAI_API_KEY" ]] && env_vars="OPENAI_API_KEY='$OPENAI_API_KEY' "
    [[ -n "$ANTHROPIC_API_KEY" ]] && env_vars="${env_vars}ANTHROPIC_API_KEY='$ANTHROPIC_API_KEY' "
    [[ -n "$GEMINI_API_KEY" ]] && env_vars="${env_vars}GEMINI_API_KEY='$GEMINI_API_KEY' "
    
    local daemon_log="/tmp/zsh-ai-daemon-monitor-$$.log"
    local full_cmd="${env_vars}${daemon_cmd}"
    if eval "$full_cmd" >"$daemon_log" 2>&1 & then
        _ZSH_AI_DAEMON_PID=$!
        _ZSH_AI_DAEMON_LAST_RESTART_TIME=$current_time
        echo "$_ZSH_AI_DAEMON_PID" > "$_ZSH_AI_DAEMON_PID_FILE"
        
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Daemon restarted by monitor (PID: $_ZSH_AI_DAEMON_PID, attempt: $_ZSH_AI_DAEMON_RESTART_ATTEMPTS)" >&2
        fi
    fi
}

#
# Register current shell session as daemon user
#
_zsh_ai_register_daemon_session() {
    # Add current session to shared sessions list
    if [[ ! " ${_ZSH_AI_DAEMON_SHARED_SESSIONS[*]} " =~ " $_ZSH_AI_DAEMON_SESSION_ID " ]]; then
        _ZSH_AI_DAEMON_SHARED_SESSIONS+=("$_ZSH_AI_DAEMON_SESSION_ID")
    fi
}

#
# Unregister shell session from daemon users
#
_zsh_ai_unregister_daemon_session() {
    # Remove current session from shared sessions list
    local new_sessions=()
    for session in "${_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}"; do
        if [[ "$session" != "$_ZSH_AI_DAEMON_SESSION_ID" ]]; then
            new_sessions+=("$session")
        fi
    done
    _ZSH_AI_DAEMON_SHARED_SESSIONS=("${new_sessions[@]}")
}

#
# Stop daemon forcefully
#
_zsh_ai_stop_daemon_force() {
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        sleep 0.5
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            kill -9 "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        fi
    fi
    _ZSH_AI_DAEMON_PID=""
}

#
# Clean up orphaned daemon
#
_zsh_ai_cleanup_orphaned_daemon() {
    # Check if any sessions are still using the daemon
    local active_sessions=()
    for session in "${_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}"; do
        if kill -0 "$session" 2>/dev/null; then
            active_sessions+=("$session")
        fi
    done
    
    # If no active sessions, clean up daemon
    if [[ ${#active_sessions[@]} -eq 0 ]]; then
        _zsh_ai_stop_daemon_force
        _zsh_ai_cleanup_daemon_files
        _zsh_ai_release_daemon_lock
        
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Cleaned up orphaned daemon" >&2
        fi
    else
        _ZSH_AI_DAEMON_SHARED_SESSIONS=("${active_sessions[@]}")
    fi
}

#
# Enhanced daemon monitoring integrated with shell hooks
#
_zsh_ai_monitor_daemon_health() {
    local current_time=$(date +%s)
    
    # Skip if monitoring is disabled or too frequent
    if [[ "$_ZSH_AI_DAEMON_MONITOR_ENABLED" != "true" ]] || \
       [[ $((current_time - _ZSH_AI_DAEMON_LAST_MONITOR_CHECK)) -lt $_ZSH_AI_DAEMON_MONITOR_INTERVAL ]]; then
        return 0
    fi
    
    _ZSH_AI_DAEMON_LAST_MONITOR_CHECK=$current_time
    
    # Check if daemon is still running
    if ! _zsh_ai_is_daemon_running; then
        if [[ "$_ZSH_AI_DAEMON_AUTO_START" == "true" ]]; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Daemon health check failed, attempting restart..." >&2
            fi
            _zsh_ai_start_daemon
        fi
    fi
}

#
# User-space daemon installation and management functions
#

#
# Check if daemon binary is available in user space
#
_zsh_ai_check_daemon_binary() {
    # Check if daemon is in PATH
    if command -v zsh-ai-daemon >/dev/null 2>&1; then
        return 0
    fi
    
    # Check user install directory
    if [[ -x "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR/zsh-ai-daemon" ]]; then
        return 0
    fi
    
    return 1
}

#
# Get daemon binary path
#
_zsh_ai_get_daemon_binary_path() {
    # Check if daemon is in PATH
    if command -v zsh-ai-daemon >/dev/null 2>&1; then
        command -v zsh-ai-daemon
        return 0
    fi
    
    # Check user install directory
    if [[ -x "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR/zsh-ai-daemon" ]]; then
        echo "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR/zsh-ai-daemon"
        return 0
    fi
    
    return 1
}

#
# Setup user-space daemon installation
#
_zsh_ai_setup_user_daemon_installation() {
    # Create user directories
    if ! _zsh_ai_create_user_directories; then
        return 1
    fi
    
    # Setup PATH management
    if [[ "$ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT" == "true" ]]; then
        _zsh_ai_setup_user_path
    fi
    
    # Check if daemon binary exists
    if ! _zsh_ai_check_daemon_binary; then
        if [[ "$ZSH_AUTOSUGGEST_AI_AUTO_INSTALL" == "true" ]]; then
            _zsh_ai_attempt_daemon_installation
        else
            echo "Warning: zsh-ai-daemon binary not found. Please install it manually." >&2
            return 1
        fi
    fi
    
    # Setup user configuration
    _zsh_ai_setup_user_configuration
    
    return 0
}

#
# Create user directories for daemon installation
#
_zsh_ai_create_user_directories() {
    local dirs=(
        "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR"
        "$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR"
        "$HOME/.local/share/zsh-ai-daemon"
        "$HOME/.cache/zsh-ai-daemon"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            if ! mkdir -p "$dir" 2>/dev/null; then
                echo "Warning: Failed to create directory: $dir" >&2
                return 1
            fi
        fi
    done
    
    return 0
}

#
# Setup user PATH management
#
_zsh_ai_setup_user_path() {
    # Check if user install directory is in PATH
    if [[ ":$PATH:" != *":$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR:"* ]]; then
        # Add to PATH for current session
        export PATH="$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR:$PATH"
        
        # Add to shell configuration files
        _zsh_ai_add_to_shell_config
    fi
}

#
# Add user install directory to shell configuration
#
_zsh_ai_add_to_shell_config() {
    local shell_configs=(
        "$HOME/.zshrc"
        "$HOME/.zprofile"
        "$HOME/.profile"
    )
    
    local path_export="export PATH=\"$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR:\$PATH\""
    local path_comment="# Added by zsh-ai-daemon for user-space installation"
    
    # Find the most appropriate config file
    local target_config=""
    for config in "${shell_configs[@]}"; do
        if [[ -f "$config" ]]; then
            target_config="$config"
            break
        fi
    done
    
    # If no config file exists, create .zshrc
    if [[ -z "$target_config" ]]; then
        target_config="$HOME/.zshrc"
        touch "$target_config"
    fi
    
    # Check if PATH export already exists
    if ! grep -q "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR" "$target_config" 2>/dev/null; then
        echo "" >> "$target_config"
        echo "$path_comment" >> "$target_config"
        echo "$path_export" >> "$target_config"
        
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Added PATH export to $target_config" >&2
        fi
    fi
}

#
# Attempt automatic daemon installation
#
_zsh_ai_attempt_daemon_installation() {
    # Check if we can build from source
    if _zsh_ai_can_build_daemon; then
        if _zsh_ai_build_and_install_daemon; then
            return 0
        fi
    fi
    
    # Check if we can download pre-built binary
    if _zsh_ai_can_download_daemon; then
        if _zsh_ai_download_daemon_binary; then
            return 0
        fi
    fi
    
    echo "Warning: Could not automatically install daemon binary" >&2
    echo "Please install zsh-ai-daemon manually to: $ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR" >&2
    return 1
}

#
# Check if we can build daemon from source
#
_zsh_ai_can_build_daemon() {
    # Check for Rust/Cargo
    if ! command -v cargo >/dev/null 2>&1; then
        return 1
    fi
    
    # Check if we're in a project directory with Cargo.toml
    local search_dir="$PWD"
    while [[ "$search_dir" != "/" ]]; do
        if [[ -f "$search_dir/Cargo.toml" ]]; then
            # Check if it's the zsh-ai-daemon project
            if grep -q "zsh-ai-daemon" "$search_dir/Cargo.toml" 2>/dev/null; then
                return 0
            fi
        fi
        search_dir="$(dirname "$search_dir")"
    done
    
    return 1
}

#
# Build and install daemon from source
#
_zsh_ai_build_and_install_daemon() {
    # Find project root
    local project_root="$PWD"
    while [[ "$project_root" != "/" ]]; do
        if [[ -f "$project_root/Cargo.toml" ]] && grep -q "zsh-ai-daemon" "$project_root/Cargo.toml" 2>/dev/null; then
            break
        fi
        project_root="$(dirname "$project_root")"
    done
    
    if [[ "$project_root" == "/" ]]; then
        return 1
    fi
    
    # Build daemon
    if ! (cd "$project_root" && cargo build --release) >/dev/null 2>&1; then
        echo "Warning: Failed to build daemon binary" >&2
        return 1
    fi
    
    # Install binary
    local binary_path="$project_root/target/release/zsh-ai-daemon"
    if [[ -f "$binary_path" ]]; then
        if cp "$binary_path" "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR/"; then
            chmod +x "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR/zsh-ai-daemon"
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Built and installed daemon binary to $ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR" >&2
            fi
            return 0
        fi
    fi
    
    return 1
}

#
# Check if we can download pre-built daemon binary
#
_zsh_ai_can_download_daemon() {
    # Check for download tools
    if command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

#
# Download pre-built daemon binary
#
_zsh_ai_download_daemon_binary() {
    # This would typically download from a release URL
    # For now, we'll just return failure since we don't have a release system
    echo "Warning: Pre-built binary download not yet implemented" >&2
    return 1
}

#
# Setup user configuration
#
_zsh_ai_setup_user_configuration() {
    local config_file="$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR/config.toml"
    
    # Create default configuration if it doesn't exist
    if [[ ! -f "$config_file" ]]; then
        _zsh_ai_create_default_user_config "$config_file"
    fi
    
    # Set appropriate permissions
    chmod 600 "$config_file" 2>/dev/null
    
    return 0
}

#
# Create default user configuration
#
_zsh_ai_create_default_user_config() {
    local config_file="$1"
    
    cat > "$config_file" << 'EOF'
# AI Strategy Module Configuration
# User-space installation

[openai]
# Your OpenAI API key (required)
api_key = ""
# OpenAI API base URL
base_url = "https://api.openai.com/v1"
# Model to use for completions
model = "gpt-3.5-turbo"
# Maximum tokens per request
max_tokens = 100
# Temperature for randomness (0.0 to 1.0)
temperature = 0.3
# Request timeout in seconds
timeout_secs = 10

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
# Unix socket path for IPC communication (user-space)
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
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Created default configuration at $config_file" >&2
    fi
}

#
# Get user daemon configuration file path
#
_zsh_ai_get_user_config_path() {
    local config_file="$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR/config.toml"
    if [[ -f "$config_file" ]]; then
        echo "$config_file"
        return 0
    fi
    return 1
}

#
# Update daemon socket path for user-space
#
_zsh_ai_update_daemon_socket_path() {
    # Use user-specific socket path to avoid conflicts
    if [[ "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" == "/tmp/zsh-ai-daemon.sock" ]]; then
        ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/zsh-ai-daemon-$USER.sock"
        _ZSH_AI_DAEMON_LOCK_FILE="/tmp/zsh-ai-daemon-$USER.lock"
        _ZSH_AI_DAEMON_PID_FILE="/tmp/zsh-ai-daemon-$USER.pid"
    fi
}

#
# Check daemon installation status
#
_zsh_ai_check_installation_status() {
    local status="OK"
    local issues=()
    
    # Check daemon binary
    if ! _zsh_ai_check_daemon_binary; then
        status="MISSING_BINARY"
        issues+=("Daemon binary not found")
    fi
    
    # Check user directories
    local dirs=(
        "$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR"
        "$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR"
    )
    
    for dir in "${dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            status="MISSING_DIRS"
            issues+=("Directory missing: $dir")
        fi
    done
    
    # Check configuration
    local config_file="$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR/config.toml"
    if [[ ! -f "$config_file" ]]; then
        status="MISSING_CONFIG"
        issues+=("Configuration file missing: $config_file")
    fi
    
    # Check PATH
    if [[ ":$PATH:" != *":$ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR:"* ]]; then
        status="PATH_ISSUE"
        issues+=("User install directory not in PATH")
    fi
    
    echo "$status"
    if [[ ${#issues[@]} -gt 0 ]]; then
        for issue in "${issues[@]}"; do
            echo "  - $issue" >&2
        done
    fi
    
    [[ "$status" == "OK" ]]
}

#
# Shell session-based daemon lifecycle functions
#

#
# Initialize daemon for shell session
#
_zsh_ai_init_session_daemon() {
    # Set session-specific variables
    _ZSH_AI_DAEMON_SESSION_ID="$$"
    _ZSH_AI_DAEMON_SESSION_START_TIME=$(date +%s)
    
    # Create session-specific files
    local session_dir="/tmp/zsh-ai-session-$$"
    mkdir -p "$session_dir" 2>/dev/null
    
    # Register session startup hook
    _zsh_ai_register_session_hooks
    
    # Check if daemon should be started for this session
    if [[ "$_ZSH_AI_DAEMON_AUTO_START" == "true" ]]; then
        _zsh_ai_start_session_daemon
    fi
}

#
# Start daemon for current session
#
_zsh_ai_start_session_daemon() {
    # Check if daemon is already running and shared
    if _zsh_ai_is_daemon_running; then
        # Connect to existing daemon
        _zsh_ai_register_daemon_session
        return 0
    fi
    
    # Start new daemon instance
    if _zsh_ai_start_daemon; then
        _zsh_ai_register_daemon_session
        return 0
    fi
    
    return 1
}

#
# Register shell session hooks for daemon lifecycle
#
_zsh_ai_register_session_hooks() {
    # Register exit hook if available
    if command -v add-zsh-hook >/dev/null 2>&1; then
        add-zsh-hook zshexit _zsh_ai_session_exit_hook
        add-zsh-hook precmd _zsh_ai_session_precmd_hook
    else
        # Fallback: use trap for exit
        trap '_zsh_ai_session_exit_hook' EXIT
    fi
    
    # Register signal handlers for clean shutdown
    trap '_zsh_ai_session_signal_handler TERM' TERM
    trap '_zsh_ai_session_signal_handler INT' INT
    trap '_zsh_ai_session_signal_handler HUP' HUP
}

#
# Session exit hook
#
_zsh_ai_session_exit_hook() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Session exit hook triggered for PID $$" >&2
    fi
    
    # Unregister this session
    _zsh_ai_unregister_daemon_session
    
    # Check if we should shut down daemon
    _zsh_ai_check_daemon_shutdown_needed
    
    # Clean up session files
    _zsh_ai_cleanup_session_files
}

#
# Session precmd hook for daemon health monitoring
#
_zsh_ai_session_precmd_hook() {
    # Perform periodic recovery check (includes daemon monitoring)
    _zsh_ai_periodic_recovery_check
    
    # Check for orphaned daemon processes
    _zsh_ai_check_orphaned_processes
}

#
# Session signal handler
#
_zsh_ai_session_signal_handler() {
    local signal="$1"
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Session received signal: $signal" >&2
    fi
    
    # Perform cleanup
    _zsh_ai_session_exit_hook
    
    # Re-raise signal for default handling
    trap - "$signal"
    kill -"$signal" "$$"
}

#
# Check if daemon shutdown is needed
#
_zsh_ai_check_daemon_shutdown_needed() {
    # Count active sessions using the daemon
    local active_sessions=()
    for session in "${_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}"; do
        if [[ "$session" != "$_ZSH_AI_DAEMON_SESSION_ID" ]] && kill -0 "$session" 2>/dev/null; then
            active_sessions+=("$session")
        fi
    done
    
    # Update shared sessions list
    _ZSH_AI_DAEMON_SHARED_SESSIONS=("${active_sessions[@]}")
    
    # If no other sessions, shut down daemon
    if [[ ${#active_sessions[@]} -eq 0 ]]; then
        _zsh_ai_shutdown_session_daemon
    fi
}

#
# Shutdown daemon for session
#
_zsh_ai_shutdown_session_daemon() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Shutting down daemon for session $$" >&2
    fi
    
    # Stop background monitor
    if [[ -n "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PROCESS_MONITOR_PID" 2>/dev/null
    fi
    
    # Send graceful shutdown to daemon
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]]; then
        _zsh_ai_send_request '{"type":"Shutdown","id":"session_shutdown"}' >/dev/null 2>&1
        
        # Wait for graceful shutdown
        local wait_time=0
        while [[ $wait_time -lt 3 ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; do
            sleep 0.5
            ((wait_time++))
        done
        
        # Force kill if still running
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            _zsh_ai_stop_daemon_force
        fi
    fi
    
    # Clean up daemon files
    _zsh_ai_cleanup_daemon_files
    
    # Release daemon lock
    _zsh_ai_release_daemon_lock
}

#
# Clean up session-specific files
#
_zsh_ai_cleanup_session_files() {
    local session_dir="/tmp/zsh-ai-session-$$"
    if [[ -d "$session_dir" ]]; then
        rm -rf "$session_dir" 2>/dev/null
    fi
    
    # Clean up session-specific logs
    local session_logs=(
        "/tmp/zsh-ai-daemon-$$.log"
        "/tmp/zsh-ai-daemon-monitor-$$.log"
    )
    
    for log in "${session_logs[@]}"; do
        [[ -f "$log" ]] && rm -f "$log" 2>/dev/null
    done
}

#
# Check for orphaned daemon processes
#
_zsh_ai_check_orphaned_processes() {
    local current_time=$(date +%s)
    
    # Only check periodically to avoid overhead
    local last_orphan_check=${_ZSH_AI_LAST_ORPHAN_CHECK:-0}
    if [[ $((current_time - last_orphan_check)) -lt 60 ]]; then
        return 0
    fi
    
    _ZSH_AI_LAST_ORPHAN_CHECK=$current_time
    
    # Check if our daemon PID is still valid
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && ! kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Detected orphaned daemon PID: $_ZSH_AI_DAEMON_PID" >&2
        fi
        
        # Clear invalid PID
        _ZSH_AI_DAEMON_PID=""
        
        # Try to reconnect to existing daemon or start new one
        if [[ "$_ZSH_AI_DAEMON_AUTO_START" == "true" ]]; then
            _zsh_ai_start_session_daemon
        fi
    fi
    
    # Check for stale PID files
    if [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        local stored_pid
        stored_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        if [[ -n "$stored_pid" ]] && ! kill -0 "$stored_pid" 2>/dev/null; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Removing stale PID file: $_ZSH_AI_DAEMON_PID_FILE" >&2
            fi
            rm -f "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null
        fi
    fi
    
    # Check for stale socket files
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        if ! _zsh_ai_ping_daemon >/dev/null 2>&1; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Removing stale socket file: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" >&2
            fi
            rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
        fi
    fi
}

#
# Handle daemon persistence across shell restarts
#
_zsh_ai_handle_daemon_persistence() {
    # Check if there's a persistent daemon from previous session
    if [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        local stored_pid
        stored_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        
        if [[ -n "$stored_pid" ]] && kill -0 "$stored_pid" 2>/dev/null; then
            # Test if daemon is responsive
            if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon >/dev/null 2>&1; then
                # Adopt existing daemon
                _ZSH_AI_DAEMON_PID="$stored_pid"
                _zsh_ai_register_daemon_session
                
                if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                    echo "Adopted persistent daemon (PID: $stored_pid)" >&2
                fi
                
                return 0
            fi
        fi
        
        # Clean up stale files
        rm -f "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null
    fi
    
    return 1
}

#
# Get session daemon status
#
_zsh_ai_get_session_daemon_status() {
    local status="UNKNOWN"
    local daemon_pid=""
    local daemon_responsive=false
    local session_count=0
    
    # Check daemon PID
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]]; then
        daemon_pid="$_ZSH_AI_DAEMON_PID"
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            status="RUNNING"
        else
            status="DEAD"
        fi
    elif [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        daemon_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        if [[ -n "$daemon_pid" ]] && kill -0 "$daemon_pid" 2>/dev/null; then
            status="RUNNING_OTHER_SESSION"
        else
            status="STALE_PID_FILE"
        fi
    else
        status="NOT_RUNNING"
    fi
    
    # Check daemon responsiveness
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && _zsh_ai_ping_daemon >/dev/null 2>&1; then
        daemon_responsive=true
    fi
    
    # Count active sessions
    for session in "${_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}"; do
        if kill -0 "$session" 2>/dev/null; then
            ((session_count++))
        fi
    done
    
    cat <<EOF
Session Daemon Status:
  Status: $status
  PID: ${daemon_pid:-"N/A"}
  Responsive: $daemon_responsive
  Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET
  Socket Exists: $([[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && echo "Yes" || echo "No")
  Active Sessions: $session_count
  Current Session: $_ZSH_AI_DAEMON_SESSION_ID
  Session Start Time: $(date -d "@$_ZSH_AI_DAEMON_SESSION_START_TIME" 2>/dev/null || echo "Unknown")
  Auto Start: $_ZSH_AI_DAEMON_AUTO_START
  Monitor Enabled: $_ZSH_AI_DAEMON_MONITOR_ENABLED
EOF
}

#
# Daemon health monitoring and recovery functions (no external services)
#

#
# Comprehensive daemon health check
#
_zsh_ai_comprehensive_health_check() {
    local health_status="HEALTHY"
    local health_issues=()
    local health_warnings=()
    
    # Check daemon process
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]]; then
        if ! kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            health_status="UNHEALTHY"
            health_issues+=("Daemon process not running (PID: $_ZSH_AI_DAEMON_PID)")
        fi
    else
        health_warnings+=("No daemon PID tracked")
    fi
    
    # Check socket file
    if [[ ! -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        health_status="UNHEALTHY"
        health_issues+=("Socket file missing: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET")
    fi
    
    # Check daemon responsiveness
    if ! _zsh_ai_ping_daemon >/dev/null 2>&1; then
        health_status="UNHEALTHY"
        health_issues+=("Daemon not responding to ping")
    fi
    
    # Check configuration
    local config_file
    if config_file=$(_zsh_ai_get_user_config_path); then
        if [[ ! -r "$config_file" ]]; then
            health_warnings+=("Configuration file not readable: $config_file")
        fi
    else
        health_warnings+=("No configuration file found")
    fi
    
    # Check daemon binary
    if ! _zsh_ai_check_daemon_binary; then
        health_status="UNHEALTHY"
        health_issues+=("Daemon binary not found")
    fi
    
    # Check disk space for cache and logs
    local cache_dir="$HOME/.cache/zsh-ai-daemon"
    if [[ -d "$cache_dir" ]]; then
        local available_space
        available_space=$(df "$cache_dir" | awk 'NR==2 {print $4}' 2>/dev/null || echo "0")
        if [[ "$available_space" -lt 10240 ]]; then  # Less than 10MB
            health_warnings+=("Low disk space in cache directory: ${available_space}KB available")
        fi
    fi
    
    # Check for stale lock files
    if [[ -f "$_ZSH_AI_DAEMON_LOCK_FILE" ]]; then
        local lock_session
        lock_session=$(cat "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null)
        if [[ -n "$lock_session" ]] && ! kill -0 "$lock_session" 2>/dev/null; then
            health_warnings+=("Stale lock file detected")
        fi
    fi
    
    # Return health status
    echo "$health_status"
    
    # Report issues and warnings
    if [[ ${#health_issues[@]} -gt 0 ]]; then
        echo "Health Issues:" >&2
        for issue in "${health_issues[@]}"; do
            echo "  ❌ $issue" >&2
        done
    fi
    
    if [[ ${#health_warnings[@]} -gt 0 ]]; then
        echo "Health Warnings:" >&2
        for warning in "${health_warnings[@]}"; do
            echo "  ⚠️  $warning" >&2
        done
    fi
    
    [[ "$health_status" == "HEALTHY" ]]
}

#
# Automated recovery system
#
_zsh_ai_automated_recovery() {
    local recovery_strategy="$1"
    local recovery_success=false
    
    case "$recovery_strategy" in
        "restart_daemon")
            if _zsh_ai_recovery_restart_daemon_enhanced; then
                recovery_success=true
            fi
            ;;
        "reset_connection")
            if _zsh_ai_recovery_reset_connection_enhanced; then
                recovery_success=true
            fi
            ;;
        "cleanup_files")
            if _zsh_ai_recovery_cleanup_files; then
                recovery_success=true
            fi
            ;;
        "rebuild_config")
            if _zsh_ai_recovery_rebuild_config; then
                recovery_success=true
            fi
            ;;
        "full_reset")
            if _zsh_ai_recovery_full_reset; then
                recovery_success=true
            fi
            ;;
        *)
            echo "Unknown recovery strategy: $recovery_strategy" >&2
            return 1
            ;;
    esac
    
    if [[ "$recovery_success" == "true" ]]; then
        # Verify recovery worked
        sleep 1
        if _zsh_ai_comprehensive_health_check >/dev/null 2>&1; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Recovery strategy '$recovery_strategy' succeeded" >&2
            fi
            return 0
        else
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Recovery strategy '$recovery_strategy' failed verification" >&2
            fi
            return 1
        fi
    fi
    
    return 1
}

#
# Enhanced daemon restart with better error handling
#
_zsh_ai_recovery_restart_daemon_enhanced() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Attempting enhanced daemon restart..." >&2
    fi
    
    # Stop existing daemon gracefully
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        # Send graceful shutdown
        _zsh_ai_send_request '{"type":"Shutdown","id":"recovery_restart"}' >/dev/null 2>&1
        
        # Wait for graceful shutdown
        local wait_count=0
        while [[ $wait_count -lt 10 ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; do
            sleep 0.5
            ((wait_count++))
        done
        
        # Force kill if still running
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            kill -KILL "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        fi
    fi
    
    # Clean up files
    _zsh_ai_cleanup_daemon_files
    
    # Reset daemon state
    _ZSH_AI_DAEMON_PID=""
    _ZSH_AI_ERROR_COUNT=0
    
    # Start daemon with enhanced monitoring
    if _zsh_ai_start_daemon; then
        # Wait for daemon to be fully ready
        local ready_wait=0
        while [[ $ready_wait -lt 20 ]]; do
            if _zsh_ai_ping_daemon >/dev/null 2>&1; then
                return 0
            fi
            sleep 0.5
            ((ready_wait++))
        done
    fi
    
    return 1
}

#
# Enhanced connection reset
#
_zsh_ai_recovery_reset_connection_enhanced() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Attempting enhanced connection reset..." >&2
    fi
    
    # Clean up socket files
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
    
    # Reset connection state
    _ZSH_AI_LAST_REQUEST_TIME=0
    _ZSH_AI_REQUEST_COUNTER=0
    
    # Wait for daemon to recreate socket
    local socket_wait=0
    while [[ $socket_wait -lt 10 ]]; do
        if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
            # Test connection
            if _zsh_ai_ping_daemon >/dev/null 2>&1; then
                return 0
            fi
        fi
        sleep 0.5
        ((socket_wait++))
    done
    
    return 1
}

#
# Recovery by cleaning up stale files
#
_zsh_ai_recovery_cleanup_files() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Cleaning up stale files..." >&2
    fi
    
    local cleaned_files=0
    
    # Clean up stale socket files
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && ! _zsh_ai_ping_daemon >/dev/null 2>&1; then
        rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null && ((cleaned_files++))
    fi
    
    # Clean up stale PID files
    if [[ -f "$_ZSH_AI_DAEMON_PID_FILE" ]]; then
        local stored_pid
        stored_pid=$(cat "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null)
        if [[ -n "$stored_pid" ]] && ! kill -0 "$stored_pid" 2>/dev/null; then
            rm -f "$_ZSH_AI_DAEMON_PID_FILE" 2>/dev/null && ((cleaned_files++))
        fi
    fi
    
    # Clean up stale lock files
    if [[ -f "$_ZSH_AI_DAEMON_LOCK_FILE" ]]; then
        local lock_session
        lock_session=$(cat "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null)
        if [[ -n "$lock_session" ]] && ! kill -0 "$lock_session" 2>/dev/null; then
            rm -f "$_ZSH_AI_DAEMON_LOCK_FILE" 2>/dev/null && ((cleaned_files++))
        fi
    fi
    
    # Clean up old log files
    local log_files
    log_files=$(find /tmp -name "zsh-ai-daemon-*.log" -mtime +1 2>/dev/null || true)
    if [[ -n "$log_files" ]]; then
        echo "$log_files" | xargs rm -f 2>/dev/null && ((cleaned_files++))
    fi
    
    # Clean up old session directories
    local session_dirs
    session_dirs=$(find /tmp -name "zsh-ai-session-*" -type d -mtime +1 2>/dev/null || true)
    if [[ -n "$session_dirs" ]]; then
        echo "$session_dirs" | xargs rm -rf 2>/dev/null && ((cleaned_files++))
    fi
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Cleaned up $cleaned_files stale files" >&2
    fi
    
    [[ $cleaned_files -gt 0 ]]
}

#
# Recovery by rebuilding configuration
#
_zsh_ai_recovery_rebuild_config() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Rebuilding configuration..." >&2
    fi
    
    # Backup existing config if it exists
    local config_file="$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR/config.toml"
    if [[ -f "$config_file" ]]; then
        local backup_file="$config_file.backup.$(date +%Y%m%d_%H%M%S)"
        cp "$config_file" "$backup_file" 2>/dev/null
    fi
    
    # Recreate configuration
    if _zsh_ai_create_default_user_config "$config_file"; then
        return 0
    fi
    
    return 1
}

#
# Full system reset
#
_zsh_ai_recovery_full_reset() {
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Performing full system reset..." >&2
    fi
    
    # Stop all daemon processes
    _zsh_ai_stop_daemon_force
    
    # Clean up all files
    _zsh_ai_recovery_cleanup_files
    
    # Reset all state variables
    _ZSH_AI_DAEMON_PID=""
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=false
    _ZSH_AI_RECOVERY_MODE=false
    _ZSH_AI_USER_NOTIFIED_ISSUES=()
    _ZSH_AI_ERROR_HISTORY=()
    _ZSH_AI_DAEMON_RESTART_COUNT=0
    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
    _ZSH_AI_LAST_HEALTH_CHECK=0
    _ZSH_AI_DAEMON_SHARED_SESSIONS=()
    
    # Rebuild configuration
    _zsh_ai_recovery_rebuild_config
    
    # Restart daemon
    if _zsh_ai_start_daemon; then
        return 0
    fi
    
    return 1
}

#
# Intelligent recovery orchestrator
#
_zsh_ai_intelligent_recovery() {
    local health_status
    health_status=$(_zsh_ai_comprehensive_health_check 2>/dev/null)
    
    if [[ "$health_status" == "HEALTHY" ]]; then
        return 0  # No recovery needed
    fi
    
    # Try recovery strategies in order of invasiveness
    local recovery_strategies=(
        "cleanup_files"
        "reset_connection"
        "restart_daemon"
        "rebuild_config"
        "full_reset"
    )
    
    for strategy in "${recovery_strategies[@]}"; do
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Trying recovery strategy: $strategy" >&2
        fi
        
        if _zsh_ai_automated_recovery "$strategy"; then
            if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                echo "Recovery successful with strategy: $strategy" >&2
            fi
            return 0
        fi
        
        # Wait between strategies
        sleep 1
    done
    
    # All recovery strategies failed
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "All recovery strategies failed" >&2
    fi
    
    return 1
}

#
# Daemon diagnostics and reporting
#
_zsh_ai_generate_diagnostics() {
    local timestamp=$(date)
    local uptime_info=""
    
    if [[ -n "$_ZSH_AI_DAEMON_SESSION_START_TIME" ]] && [[ "$_ZSH_AI_DAEMON_SESSION_START_TIME" -gt 0 ]]; then
        local current_time=$(date +%s)
        local session_uptime=$((current_time - _ZSH_AI_DAEMON_SESSION_START_TIME))
        uptime_info="Session uptime: ${session_uptime}s"
    fi
    
    cat <<EOF
=== ZSH AI Daemon Diagnostics ===
Generated: $timestamp
$uptime_info

System Information:
  OS: $(uname -s)
  Shell: $SHELL
  User: $USER
  PID: $$
  Working Directory: $PWD

Daemon Status:
  Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED
  Auto Start: $_ZSH_AI_DAEMON_AUTO_START
  Monitor Enabled: $_ZSH_AI_DAEMON_MONITOR_ENABLED
  Current PID: $_ZSH_AI_DAEMON_PID
  Socket Path: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET
  Socket Exists: $([[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && echo "Yes" || echo "No")
  Lock File: $_ZSH_AI_DAEMON_LOCK_FILE
  PID File: $_ZSH_AI_DAEMON_PID_FILE

Health Status:
EOF
    
    # Add health check results
    local health_status
    health_status=$(_zsh_ai_comprehensive_health_check 2>&1)
    echo "$health_status" | sed 's/^/  /'
    
    cat <<EOF

Configuration:
  Install Dir: $ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR
  Config Dir: $ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR
  Config File: $(_zsh_ai_get_user_config_path 2>/dev/null || echo "Not found")
  Binary Path: $(_zsh_ai_get_daemon_binary_path 2>/dev/null || echo "Not found")

Error Information:
  Error Count: $_ZSH_AI_ERROR_COUNT
  Fallback Mode: $_ZSH_AI_FALLBACK_MODE
  Recovery Mode: $_ZSH_AI_RECOVERY_MODE
  Graceful Degradation: $_ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE
  Last Error Type: $_ZSH_AI_LAST_ERROR_TYPE
  Restart Count: $_ZSH_AI_DAEMON_RESTART_COUNT

Session Information:
  Session ID: $_ZSH_AI_DAEMON_SESSION_ID
  Shared Sessions: ${#_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}
  Active Sessions: $(echo "${_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}" | tr ' ' '\n' | while read -r session; do [[ -n "$session" ]] && kill -0 "$session" 2>/dev/null && echo "$session"; done | wc -l)

Performance Metrics:
  Last Request Time: $_ZSH_AI_LAST_REQUEST_TIME
  Request Counter: $_ZSH_AI_REQUEST_COUNTER
  Last Health Check: $_ZSH_AI_LAST_HEALTH_CHECK
  Last Recovery Check: $_ZSH_AI_LAST_RECOVERY_CHECK

File System:
  Cache Directory: $HOME/.cache/zsh-ai-daemon
  Cache Exists: $([[ -d "$HOME/.cache/zsh-ai-daemon" ]] && echo "Yes" || echo "No")
  Log Files: $(ls /tmp/zsh-ai-daemon-*.log 2>/dev/null | wc -l)
  Session Dirs: $(ls -d /tmp/zsh-ai-session-* 2>/dev/null | wc -l)

Recent Error History:
EOF
    
    # Show recent errors
    local error_count=${#_ZSH_AI_ERROR_HISTORY[@]}
    if [[ $error_count -gt 0 ]]; then
        local start_index=$((error_count > 5 ? error_count - 5 : 0))
        for ((i = start_index; i < error_count; i++)); do
            local error_entry="${_ZSH_AI_ERROR_HISTORY[$((i + 1))]}"
            local error_time="${error_entry%:*}"
            local error_type="${error_entry#*:}"
            echo "  $(date -d "@$error_time" 2>/dev/null || echo "$error_time"): $error_type"
        done
    else
        echo "  No recent errors"
    fi
    
    echo ""
    echo "=== End Diagnostics ==="
}

#
# User-accessible health monitoring commands
#

#
# Manual health check command
#
zsh_ai_health_check() {
    echo "🏥 Performing comprehensive health check..."
    echo ""
    
    local health_status
    health_status=$(_zsh_ai_comprehensive_health_check)
    
    echo ""
    case "$health_status" in
        "HEALTHY")
            echo "✅ System is healthy!"
            ;;
        "UNHEALTHY")
            echo "❌ System has health issues"
            echo ""
            echo "Run 'zsh_ai_recover' to attempt automatic recovery"
            ;;
        *)
            echo "❓ Unknown health status: $health_status"
            ;;
    esac
}

#
# Enhanced manual recovery command
#
zsh_ai_recover_enhanced() {
    echo "🔧 Starting enhanced recovery process..."
    echo ""
    
    # Show current status
    echo "Current status:"
    _zsh_ai_comprehensive_health_check >/dev/null
    echo ""
    
    # Attempt intelligent recovery
    if _zsh_ai_intelligent_recovery; then
        echo "✅ Recovery completed successfully!"
        echo ""
        echo "Verifying recovery..."
        if _zsh_ai_comprehensive_health_check >/dev/null 2>&1; then
            echo "✅ System is now healthy"
        else
            echo "⚠️  Recovery completed but issues remain"
        fi
    else
        echo "❌ Automatic recovery failed"
        echo ""
        echo "Manual intervention may be required."
        echo "Run 'zsh_ai_diagnostics' for detailed information."
    fi
}

#
# Generate and display diagnostics
#
zsh_ai_diagnostics() {
    _zsh_ai_generate_diagnostics
}

#
# Get AI suggestion for the given prefix
#
_zsh_ai_get_suggestion() {
    local prefix="$1"
    local provider="${2:-$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER}"
    local context_json
    
    # Build context for AI request
    context_json=$(_zsh_ai_build_context "$prefix")
    
    # Validate context safety before sending
    if ! _zsh_ai_validate_context_safety "$context_json"; then
        echo "Context validation failed - request blocked for security" >&2
        return 1
    fi
    
    # Create request message
    local request_id="req_$(date +%s)_$$_$((_ZSH_AI_REQUEST_COUNTER++))"
    local request_json=$(cat <<EOF
{
    "type": "GetSuggestion",
    "id": "$request_id",
    "provider": "$provider",
    "context": $context_json
}
EOF
)
    
    # Send request and get response
    local response
    response=$(_zsh_ai_send_request "$request_json")
    
    # Parse response and extract suggestion
    if [[ -n "$response" ]]; then
        echo "$response" | _zsh_ai_parse_suggestion_response
    fi
}

#
# Build context JSON for AI request
# Implements intelligent context collection with error handling
#
_zsh_ai_build_context() {
    local prefix="$1"
    local cwd="$PWD"
    local history_json="[]"
    local env_json="{}"
    local git_json="null"
    local context_hash=""
    
    # Validate input
    [[ -n "$prefix" ]] || return 1
    
    # Build command history if enabled with error handling
    if [[ "$ZSH_AUTOSUGGEST_AI_SHARE_HISTORY" == "true" ]]; then
        if ! history_json=$(_zsh_ai_build_history_json); then
            echo "Warning: Failed to build history context" >&2
            history_json="[]"
        fi
    fi
    
    # Build environment variables if enabled with error handling
    if [[ "$ZSH_AUTOSUGGEST_AI_SHARE_ENV" == "true" ]]; then
        if ! env_json=$(_zsh_ai_build_env_json); then
            echo "Warning: Failed to build environment context" >&2
            env_json="{}"
        fi
    fi
    
    # Build git status if in git repository with error handling
    if git rev-parse --git-dir >/dev/null 2>&1; then
        if ! git_json=$(_zsh_ai_build_git_json); then
            echo "Warning: Failed to build git context" >&2
            git_json="null"
        fi
    fi
    
    # Generate context hash for caching decisions
    context_hash=$(_zsh_ai_generate_context_hash "$prefix" "$cwd" "$history_json" "$git_json")
    
    # Create context JSON with error handling
    local context_json
    context_json=$(cat <<EOF
{
    "prefix": $(printf '%s' "$prefix" | jq -R . 2>/dev/null || echo '""'),
    "cwd": $(printf '%s' "$cwd" | jq -R . 2>/dev/null || echo '""'),
    "history": $history_json,
    "env_vars": $env_json,
    "git_status": $git_json,
    "context_hash": $(printf '%s' "$context_hash" | jq -R . 2>/dev/null || echo '""'),
    "timestamp": $(date +%s)
}
EOF
)
    
    # Validate generated JSON
    if echo "$context_json" | jq empty 2>/dev/null; then
        echo "$context_json"
        return 0
    else
        echo "Error: Failed to generate valid context JSON" >&2
        return 1
    fi
}

#
# Generate context hash for caching and change detection
#
_zsh_ai_generate_context_hash() {
    local prefix="$1"
    local cwd="$2"
    local history_json="$3"
    local git_json="$4"
    
    # Create hash input from key context elements
    local hash_input="${prefix}|${cwd}|${history_json}|${git_json}"
    
    # Generate hash (use available hash command)
    if command -v sha256sum >/dev/null 2>&1; then
        echo "$hash_input" | sha256sum | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        echo "$hash_input" | shasum -a 256 | cut -d' ' -f1
    elif command -v md5sum >/dev/null 2>&1; then
        echo "$hash_input" | md5sum | cut -d' ' -f1
    else
        # Fallback to simple checksum
        echo "$hash_input" | cksum | cut -d' ' -f1
    fi
}

#
# Build command history JSON array
# Implements intelligent history collection with context awareness
#
_zsh_ai_build_history_json() {
    local history_size="$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE"
    local history_commands=()
    local processed_commands=()
    
    # Skip if history size is 0
    [[ "$history_size" -gt 0 ]] || { echo "[]"; return 0; }
    
    # Get recent commands from history with improved logic
    local i=1
    local collected=0
    
    while [[ $collected -lt $history_size && $i -le 100 ]]; do
        local cmd
        if cmd=$(fc -ln -$i -$i 2>/dev/null); then
            # Clean up command (remove leading/trailing whitespace)
            cmd=$(echo "$cmd" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            
            # Skip empty commands and duplicates
            if [[ -n "$cmd" ]] && [[ ! " ${processed_commands[*]} " =~ " ${cmd} " ]]; then
                # Check if command should be included (privacy filtering)
                if _zsh_ai_should_include_command "$cmd"; then
                    history_commands+=("$cmd")
                    processed_commands+=("$cmd")
                    ((collected++))
                fi
            fi
        fi
        ((i++))
    done
    
    # Reverse array to get chronological order (most recent first)
    local reversed_commands=()
    for ((i=${#history_commands[@]}-1; i>=0; i--)); do
        reversed_commands+=("${history_commands[$i]}")
    done
    
    # Convert to JSON array with error handling
    printf '['
    local first=true
    for cmd in "${reversed_commands[@]}"; do
        if [[ "$first" == "true" ]]; then
            first=false
        else
            printf ','
        fi
        
        # Safely encode command as JSON string
        if ! printf '%s' "$cmd" | jq -R . 2>/dev/null; then
            # Fallback for commands that can't be JSON encoded
            printf '""'
        fi
    done
    printf ']'
}

#
# Build environment variables JSON object
# Collects relevant environment variables with privacy filtering
#
_zsh_ai_build_env_json() {
    local env_vars=()
    local key value
    
    # Define safe environment variables to include
    local safe_vars=(
        "USER" "HOME" "SHELL" "TERM" "LANG" "LC_ALL" "PATH"
        "PWD" "OLDPWD" "EDITOR" "PAGER" "BROWSER"
        "NODE_ENV" "RAILS_ENV" "DJANGO_SETTINGS_MODULE"
        "VIRTUAL_ENV" "CONDA_DEFAULT_ENV" "PIPENV_ACTIVE"
        "DOCKER_HOST" "KUBERNETES_NAMESPACE" "KUBECONFIG"
        "AWS_PROFILE" "AWS_REGION" "GCP_PROJECT" "AZURE_SUBSCRIPTION"
        "GIT_AUTHOR_NAME" "GIT_AUTHOR_EMAIL" "GIT_COMMITTER_NAME"
    )
    
    # Collect safe environment variables
    for var in "${safe_vars[@]}"; do
        if [[ -n "${(P)var}" ]]; then
            value="${(P)var}"
            # Additional privacy check - skip if contains sensitive patterns
            if _zsh_ai_is_safe_env_value "$value"; then
                env_vars+=("$(printf '"%s": %s' "$var" "$(printf '%s' "$value" | jq -R .)")")
            fi
        fi
    done
    
    # Build JSON object
    if [[ ${#env_vars[@]} -gt 0 ]]; then
        printf '{ %s }' "$(IFS=', '; echo "${env_vars[*]}")"
    else
        echo "{}"
    fi
}

#
# Check if environment variable value is safe to share
#
_zsh_ai_is_safe_env_value() {
    local value="$1"
    
    # Skip empty values
    [[ -n "$value" ]] || return 1
    
    # Check against exclude patterns
    for pattern in "${ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS[@]}"; do
        if [[ "$value" == $~pattern ]]; then
            return 1
        fi
    done
    
    # Skip values that look like tokens, keys, or passwords
    if [[ "$value" =~ ^[A-Za-z0-9+/]{20,}={0,2}$ ]] || \
       [[ "$value" =~ ^[a-f0-9]{32,}$ ]] || \
       [[ "$value" =~ ^[A-Z0-9_]{20,}$ ]]; then
        return 1
    fi
    
    return 0
}

#
# Sanitize command before sending to API
#
_zsh_ai_sanitize_command() {
    local cmd="$1"
    local sanitized="$cmd"
    
    if [[ "$ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS" == "true" ]]; then
        # Remove password arguments
        sanitized=$(echo "$sanitized" | sed -E 's/--password[=[:space:]]+[^[:space:]]+/--password=***/g')
        sanitized=$(echo "$sanitized" | sed -E 's/-p[[:space:]]+[^[:space:]]+/-p ***/g')
        
        # Remove common credential patterns
        sanitized=$(echo "$sanitized" | sed -E 's/(password|token|key|secret)[=:][^[:space:]]+/\1=***/g')
        
        # Remove URLs with credentials
        sanitized=$(echo "$sanitized" | sed -E 's|https?://[^:]+:[^@]+@[^[:space:]]+|https://***:***@[REDACTED]|g')
        
        # Remove sensitive file paths if enabled
        if [[ "$ZSH_AUTOSUGGEST_AI_FILTER_SENSITIVE_PATHS" == "true" ]]; then
            sanitized=$(echo "$sanitized" | sed -E 's|/\.ssh/[^[:space:]]*|/.ssh/[REDACTED]|g')
            sanitized=$(echo "$sanitized" | sed -E 's|/\.gnupg/[^[:space:]]*|/.gnupg/[REDACTED]|g')
            sanitized=$(echo "$sanitized" | sed -E 's|/\.aws/[^[:space:]]*|/.aws/[REDACTED]|g')
        fi
    fi
    
    echo "$sanitized"
}

#
# Check if command matches exclude patterns
#
_zsh_ai_is_command_excluded() {
    local cmd="$1"
    local pattern
    
    for pattern in "${ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS[@]}"; do
        case "$cmd" in
            $pattern)
                return 0
                ;;
        esac
    done
    
    return 1
}

#
# Validate context size and content before sending
#
_zsh_ai_validate_context_safety() {
    local context_json="$1"
    local context_size=${#context_json}
    
    # Check context size limit
    if [[ $context_size -gt $ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE ]]; then
        echo "Context too large: $context_size bytes" >&2
        return 1
    fi
    
    # Check for potential sensitive data that might have been missed
    if [[ "$ZSH_AUTOSUGGEST_AI_REDACT_CREDENTIALS" == "true" ]]; then
        if echo "$context_json" | grep -qiE "(password|secret|token|key).*[a-zA-Z0-9]{10,}"; then
            echo "Potential sensitive data detected in context" >&2
            return 1
        fi
    fi
    
    return 0
}

#
# Build git status JSON object
#
_zsh_ai_build_git_json() {
    local branch=$(git branch --show-current 2>/dev/null)
    local has_changes=false
    local has_staged=false
    
    # Check for changes
    if ! git diff --quiet 2>/dev/null; then
        has_changes=true
    fi
    
    # Check for staged changes
    if ! git diff --cached --quiet 2>/dev/null; then
        has_staged=true
    fi
    
    cat <<EOF
{
    "branch": $(printf '%s' "$branch" | jq -R .),
    "has_changes": $has_changes,
    "has_staged": $has_staged
}
EOF
}

#
# Check if command should be included in context
#
_zsh_ai_should_include_command() {
    local cmd="$1"
    
    # Check if command is excluded by patterns
    if _zsh_ai_is_command_excluded "$cmd"; then
        return 1
    fi
    
    # Additional privacy checks
    if [[ "$ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS" == "true" ]]; then
        # Check for sensitive patterns in the command
        if echo "$cmd" | grep -qiE "(password|secret|token|key|auth)"; then
            return 1
        fi
    fi
    
    return 0
}

#
# Prediction engine with cache-first logic and intelligent decision making
# Determines when to use cache vs make new API requests
#
_zsh_ai_prediction_engine() {
    local prefix="$1"
    local context_hash="$2"
    local suggestion=""
    
    # First, try to get suggestion from cache (handled by daemon)
    # The daemon implements cache-first logic automatically
    
    # Check if we should make a new API request
    if _zsh_ai_should_request_prediction "$prefix" "$context_hash"; then
        # Make API request through daemon (daemon handles caching)
        if suggestion=$(_zsh_ai_get_suggestion "$prefix"); then
            echo "$suggestion"
            return 0
        fi
    fi
    
    return 1
}

#
# Determine if a new AI prediction should be requested
# Implements intelligent request decision making based on context changes
#
_zsh_ai_should_request_prediction() {
    local prefix="$1"
    local context_hash="$2"
    local current_time=$(date +%s)
    
    # Always request for valid prefixes
    [[ -n "$prefix" ]] || return 1
    
    # Check minimum time between requests (rate limiting)
    local time_diff=$((current_time - _ZSH_AI_LAST_REQUEST_TIME))
    if [[ $time_diff -lt 1 ]]; then
        return 1
    fi
    
    # Check if context has changed significantly
    if [[ -n "$context_hash" ]] && _zsh_ai_context_changed "$context_hash"; then
        _ZSH_AI_LAST_REQUEST_TIME=$current_time
        return 0
    fi
    
    # Check prefix length and complexity
    if [[ ${#prefix} -ge 3 ]] && _zsh_ai_is_complex_prefix "$prefix"; then
        _ZSH_AI_LAST_REQUEST_TIME=$current_time
        return 0
    fi
    
    return 1
}

#
# Check if context has changed significantly since last request
#
_zsh_ai_context_changed() {
    local new_hash="$1"
    local last_hash="${_ZSH_AI_LAST_CONTEXT_HASH:-}"
    
    if [[ "$new_hash" != "$last_hash" ]]; then
        _ZSH_AI_LAST_CONTEXT_HASH="$new_hash"
        return 0
    fi
    
    return 1
}

#
# Check if prefix is complex enough to warrant AI prediction
#
_zsh_ai_is_complex_prefix() {
    local prefix="$1"
    
    # Check for command with arguments
    [[ "$prefix" =~ [[:space:]] ]] && return 0
    
    # Check for complex commands (git, docker, kubectl, etc.)
    [[ "$prefix" =~ ^(git|docker|kubectl|npm|yarn|pip|cargo|make|cmake) ]] && return 0
    
    # Check for file paths
    [[ "$prefix" =~ / ]] && return 0
    
    # Check for options/flags
    [[ "$prefix" =~ - ]] && return 0
    
    return 1
}

#
# Send request to daemon via Unix socket
# Implements timeout, error handling, connection validation, and streaming support
#
_zsh_ai_send_request() {
    local request_json="$1"
    local streaming="${2:-false}"
    local socket="$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    local timeout="$ZSH_AUTOSUGGEST_AI_TIMEOUT"
    local response
    local retries=0
    local max_retries=2
    
    # Validate inputs
    [[ -n "$request_json" ]] || return 1
    [[ -S "$socket" ]] || return 1
    
    # Retry logic for connection issues
    while [[ $retries -lt $max_retries ]]; do
        # Send request with timeout
        if [[ "$streaming" == "true" ]]; then
            # Handle streaming responses
            if _zsh_ai_send_streaming_request "$request_json" "$socket" "$timeout"; then
                return 0
            fi
        else
            # Handle regular responses
            if response=$(echo "$request_json" | timeout "$timeout" nc -U "$socket" 2>/dev/null); then
                # Check if we got a valid response
                if [[ -n "$response" ]]; then
                    echo "$response"
                    return 0
                fi
            fi
        fi
        
        ((retries++))
        
        # If connection failed, try to reconnect daemon
        if [[ $retries -lt $max_retries ]]; then
            echo "Warning: IPC request failed, attempting to reconnect daemon (attempt $retries)" >&2
            if _zsh_ai_ensure_daemon; then
                sleep 0.1
                continue
            fi
        fi
    done
    
    # All retries failed
    echo "Error: Failed to communicate with daemon after $max_retries attempts" >&2
    return 1
}

#
# Send streaming request to daemon
# Processes real-time suggestion display
#
_zsh_ai_send_streaming_request() {
    local request_json="$1"
    local socket="$2"
    local timeout="$3"
    local line
    local suggestion_parts=()
    
    # Send request and process streaming response
    {
        echo "$request_json"
        # Keep connection open briefly for streaming
        sleep 0.1
    } | timeout "$timeout" nc -U "$socket" 2>/dev/null | while IFS= read -r line; do
        if [[ -n "$line" ]]; then
            # Parse streaming response
            local chunk
            if chunk=$(echo "$line" | jq -r '.chunk // empty' 2>/dev/null); then
                if [[ -n "$chunk" && "$chunk" != "null" ]]; then
                    suggestion_parts+=("$chunk")
                    # Display partial suggestion immediately
                    printf '%s' "$chunk"
                fi
            elif echo "$line" | jq -e '.suggestion' >/dev/null 2>&1; then
                # Final complete suggestion
                local final_suggestion
                final_suggestion=$(echo "$line" | jq -r '.suggestion // empty' 2>/dev/null)
                if [[ -n "$final_suggestion" && "$final_suggestion" != "null" ]]; then
                    echo "$final_suggestion"
                    return 0
                fi
            fi
        fi
    done
    
    return 1
}

#
# Enhanced IPC client with connection pooling and error recovery
#
_zsh_ai_ipc_client() {
    local command="$1"
    local data="$2"
    local streaming="${3:-false}"
    
    case "$command" in
        "ping")
            _zsh_ai_send_request '{"type":"Ping","id":"ping"}' false
            ;;
        "suggestion")
            _zsh_ai_send_request "$data" "$streaming"
            ;;
        "shutdown")
            _zsh_ai_send_request '{"type":"Shutdown","id":"shutdown"}' false
            ;;
        "stats")
            _zsh_ai_send_request '{"type":"GetStats","id":"stats"}' false
            ;;
        *)
            echo "Error: Unknown IPC command: $command" >&2
            return 1
            ;;
    esac
}

#
# Test IPC connection health
#
_zsh_ai_test_ipc_connection() {
    local test_response
    
    if test_response=$(_zsh_ai_ipc_client "ping"); then
        if echo "$test_response" | jq -e '.type == "Pong"' >/dev/null 2>&1; then
            return 0
        fi
    fi
    
    return 1
}

#
# Recover from IPC connection failures
#
_zsh_ai_recover_ipc_connection() {
    local recovery_attempts=0
    local max_recovery_attempts=3
    
    echo "Warning: IPC connection lost, attempting recovery..." >&2
    
    while [[ $recovery_attempts -lt $max_recovery_attempts ]]; do
        # Clean up old socket
        [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
        
        # Restart daemon
        if _zsh_ai_start_daemon; then
            # Test connection
            if _zsh_ai_test_ipc_connection; then
                echo "IPC connection recovered successfully" >&2
                return 0
            fi
        fi
        
        ((recovery_attempts++))
        sleep 0.5
    done
    
    echo "Error: Failed to recover IPC connection after $max_recovery_attempts attempts" >&2
    _ZSH_AI_FALLBACK_MODE=true
    return 1
}

#
# Build suggestion request JSON message
#
_zsh_ai_build_suggestion_request() {
    local prefix="$1"
    local context="$2"
    local provider="${3:-$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER}"
    local request_id
    
    # Generate unique request ID
    if command -v uuidgen >/dev/null 2>&1; then
        request_id=$(uuidgen)
    else
        request_id="req_$(date +%s)_$$_$((_ZSH_AI_REQUEST_COUNTER++))"
    fi
    
    # Build request JSON
    cat <<EOF
{
    "type": "GetSuggestion",
    "id": "$request_id",
    "provider": "$provider",
    "prefix": $(printf '%s' "$prefix" | jq -R . 2>/dev/null || echo '""'),
    "context": $context,
    "timestamp": $(date +%s)
}
EOF
}

#
# Build provider-specific request JSON message
#
_zsh_ai_build_provider_request() {
    local provider="$1"
    local prefix="$2"
    local context="$3"
    local request_id
    
    # Generate unique request ID
    if command -v uuidgen >/dev/null 2>&1; then
        request_id=$(uuidgen)
    else
        request_id="provider_req_$(date +%s)_$$_$((_ZSH_AI_REQUEST_COUNTER++))"
    fi
    
    # Build provider-specific request JSON
    cat <<EOF
{
    "type": "GetSuggestion",
    "id": "$request_id",
    "provider": "$provider",
    "prefix": $(printf '%s' "$prefix" | jq -R . 2>/dev/null || echo '""'),
    "context": $context,
    "timestamp": $(date +%s)
}
EOF
}

#
# Ping daemon with retry mechanism
#
_zsh_ai_ping_daemon_with_retry() {
    local max_retries="${ZSH_AUTOSUGGEST_AI_MAX_RETRIES:-3}"
    local retry_count=0
    local delay=0.1
    
    while [[ $retry_count -lt $max_retries ]]; do
        if _zsh_ai_ping_daemon; then
            return 0
        fi
        
        ((retry_count++))
        if [[ $retry_count -lt $max_retries ]]; then
            sleep "$delay"
            delay=$(echo "$delay * 2" | bc 2>/dev/null || echo "0.2")
        fi
    done
    
    return 1
}

#
# Test daemon connection with comprehensive checks
#
_zsh_ai_test_daemon_connection() {
    # Check if socket exists
    if [[ ! -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        return 1
    fi
    
    # Test basic connectivity
    if ! _zsh_ai_ping_daemon; then
        return 1
    fi
    
    # Test request/response cycle
    local test_request='{"type":"GetStats","id":"connection_test"}'
    local response
    
    if response=$(_zsh_ai_send_request "$test_request" 2>/dev/null); then
        # Validate response format
        if echo "$response" | jq -e '.type' >/dev/null 2>&1; then
            return 0
        fi
    fi
    
    return 1
}

#
# Get daemon statistics
#
_zsh_ai_get_daemon_stats() {
    local stats_request='{"type":"GetStats","id":"stats_request"}'
    local response
    
    if response=$(_zsh_ai_send_request "$stats_request" 2>/dev/null); then
        echo "$response"
        return 0
    fi
    
    return 1
}

#
# List available providers
#
_zsh_ai_list_providers() {
    local providers_request='{"type":"ListProviders","id":"providers_request"}'
    local response
    
    if response=$(_zsh_ai_send_request "$providers_request" 2>/dev/null); then
        if command -v jq >/dev/null 2>&1; then
            echo "$response" | jq -r '.providers[]? // empty' 2>/dev/null
        else
            echo "$response"
        fi
        return 0
    fi
    
    return 1
}

#
# Check provider health
#
_zsh_ai_check_provider_health() {
    local provider="$1"
    local health_request
    local response
    
    [[ -n "$provider" ]] || return 1
    
    health_request=$(cat <<EOF
{
    "type": "CheckProviderHealth",
    "id": "health_check_$(date +%s)",
    "provider": "$provider"
}
EOF
)
    
    if response=$(_zsh_ai_send_request "$health_request" 2>/dev/null); then
        echo "$response"
        return 0
    fi
    
    return 1
}

#
# Switch to different provider
#
_zsh_ai_switch_provider() {
    local new_provider="$1"
    local switch_request
    local response
    
    [[ -n "$new_provider" ]] || return 1
    
    switch_request=$(cat <<EOF
{
    "type": "SwitchProvider",
    "id": "switch_$(date +%s)",
    "provider": "$new_provider"
}
EOF
)
    
    if response=$(_zsh_ai_send_request "$switch_request" 2>/dev/null); then
        if command -v jq >/dev/null 2>&1; then
            local success
            success=$(echo "$response" | jq -r '.success // false' 2>/dev/null)
            if [[ "$success" == "true" ]]; then
                ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="$new_provider"
                echo "$response"
                return 0
            fi
        fi
    fi
    
    return 1
}

#
# Parse suggestion response from daemon
# Handles both direct input and piped input
#
_zsh_ai_parse_suggestion_response() {
    local response="$1"
    
    # If no argument provided, read from stdin (for backward compatibility)
    if [[ -z "$response" ]]; then
        read -r response
    fi
    
    # Extract suggestion from JSON response with error handling
    if [[ -n "$response" ]]; then
        local suggestion
        if suggestion=$(echo "$response" | jq -r '.suggestion // empty' 2>/dev/null); then
            # Validate that suggestion is not empty or null
            if [[ -n "$suggestion" && "$suggestion" != "null" ]]; then
                echo "$suggestion"
                return 0
            fi
        fi
    fi
    
    return 1
}

#
# Enhanced fallback system functions
#

#
# Handle AI failures with comprehensive error recovery and user notification
#
_zsh_ai_handle_ai_failure() {
    local failure_type="$1"
    local current_time=$(date +%s)
    
    # Record error in history
    _ZSH_AI_ERROR_HISTORY+=("${current_time}:${failure_type}")
    _ZSH_AI_LAST_ERROR_TYPE="$failure_type"
    
    # Increment error count
    ((_ZSH_AI_ERROR_COUNT++))
    
    # Log failure for debugging
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "AI failure ($failure_type): error count $_ZSH_AI_ERROR_COUNT" >&2
    fi
    
    # Classify error severity and determine recovery strategy
    local error_severity
    error_severity=$(_zsh_ai_classify_error_severity "$failure_type")
    
    # Attempt automatic recovery based on error type and count
    if [[ $_ZSH_AI_ERROR_COUNT -lt $_ZSH_AI_MAX_CONSECUTIVE_ERRORS ]]; then
        _zsh_ai_attempt_recovery "$failure_type" "$error_severity"
    else
        # Enter graceful degradation mode
        _zsh_ai_enter_graceful_degradation "$failure_type"
    fi
    
    # Notify user if appropriate
    _zsh_ai_notify_user_if_needed "$failure_type" "$error_severity"
}

#
# Classify error severity for appropriate response
#
_zsh_ai_classify_error_severity() {
    local failure_type="$1"
    
    case "$failure_type" in
        "daemon_unavailable"|"daemon_crashed")
            echo "critical"
            ;;
        "network_error"|"api_timeout"|"api_error")
            echo "high"
            ;;
        "suggestion_failed"|"parse_error")
            echo "medium"
            ;;
        "cache_error"|"context_error")
            echo "low"
            ;;
        *)
            echo "unknown"
            ;;
    esac
}

#
# Attempt automatic recovery based on error type
#
_zsh_ai_attempt_recovery() {
    local failure_type="$1"
    local error_severity="$2"
    
    _ZSH_AI_RECOVERY_MODE=true
    
    # Try recovery strategies in order of preference
    local strategy_index=$_ZSH_AI_CURRENT_RECOVERY_STRATEGY
    local max_strategies=${#_ZSH_AI_RECOVERY_STRATEGIES[@]}
    
    while [[ $strategy_index -lt $max_strategies ]]; do
        local strategy="${_ZSH_AI_RECOVERY_STRATEGIES[$((strategy_index + 1))]}"
        
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Attempting recovery strategy: $strategy" >&2
        fi
        
        case "$strategy" in
            "restart_daemon")
                if _zsh_ai_recovery_restart_daemon; then
                    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
                    _ZSH_AI_RECOVERY_MODE=false
                    return 0
                fi
                ;;
            "reset_connection")
                if _zsh_ai_recovery_reset_connection; then
                    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
                    _ZSH_AI_RECOVERY_MODE=false
                    return 0
                fi
                ;;
            "fallback_mode")
                _zsh_ai_recovery_enable_fallback_mode
                _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
                _ZSH_AI_RECOVERY_MODE=false
                return 0
                ;;
            "disable_ai")
                _zsh_ai_recovery_disable_ai
                _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
                _ZSH_AI_RECOVERY_MODE=false
                return 0
                ;;
        esac
        
        ((strategy_index++))
    done
    
    # All recovery strategies failed
    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
    _ZSH_AI_RECOVERY_MODE=false
    return 1
}

#
# Recovery strategy: Restart daemon
#
_zsh_ai_recovery_restart_daemon() {
    # Check if we've exceeded restart limit
    if [[ $_ZSH_AI_DAEMON_RESTART_COUNT -ge $_ZSH_AI_MAX_DAEMON_RESTARTS ]]; then
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Daemon restart limit exceeded ($_ZSH_AI_MAX_DAEMON_RESTARTS)" >&2
        fi
        return 1
    fi
    
    ((_ZSH_AI_DAEMON_RESTART_COUNT++))
    
    # Kill existing daemon if running
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        sleep 0.5
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            kill -9 "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        fi
    fi
    
    # Clean up socket
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
    
    # Start new daemon
    if _zsh_ai_start_daemon; then
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "Daemon restarted successfully (restart #$_ZSH_AI_DAEMON_RESTART_COUNT)" >&2
        fi
        return 0
    fi
    
    return 1
}

#
# Recovery strategy: Reset IPC connection
#
_zsh_ai_recovery_reset_connection() {
    # Test current connection
    if _zsh_ai_test_ipc_connection; then
        return 0  # Connection is actually working
    fi
    
    # Clean up socket and try to reconnect
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
    
    # Wait a moment for daemon to recreate socket
    sleep 0.2
    
    # Test connection again
    if _zsh_ai_test_ipc_connection; then
        if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
            echo "IPC connection reset successfully" >&2
        fi
        return 0
    fi
    
    return 1
}

#
# Recovery strategy: Enable fallback mode
#
_zsh_ai_recovery_enable_fallback_mode() {
    _ZSH_AI_FALLBACK_MODE=true
    _ZSH_AI_FALLBACK_ACTIVE=true
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=true
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "Enabled fallback mode - using traditional strategies" >&2
    fi
}

#
# Recovery strategy: Disable AI completely
#
_zsh_ai_recovery_disable_ai() {
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    _ZSH_AI_FALLBACK_MODE=true
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=true
    
    if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
        echo "AI strategy disabled due to persistent failures" >&2
    fi
}

#
# Enter graceful degradation mode
#
_zsh_ai_enter_graceful_degradation() {
    local failure_type="$1"
    
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=true
    _ZSH_AI_FALLBACK_MODE=true
    _ZSH_AI_FALLBACK_ACTIVE=true
    
    # Notify user about degradation
    _zsh_ai_notify_user "degradation" "AI suggestions temporarily disabled due to persistent failures ($failure_type). Using fallback strategies."
}

#
# User notification system
#
_zsh_ai_notify_user_if_needed() {
    local failure_type="$1"
    local error_severity="$2"
    
    # Only notify for significant issues and avoid spam
    case "$error_severity" in
        "critical")
            if [[ ! " ${_ZSH_AI_USER_NOTIFIED_ISSUES[*]} " =~ " critical " ]]; then
                _zsh_ai_notify_user "error" "AI daemon is unavailable. Falling back to traditional suggestions."
                _ZSH_AI_USER_NOTIFIED_ISSUES+=("critical")
            fi
            ;;
        "high")
            if [[ $_ZSH_AI_ERROR_COUNT -ge 3 ]] && [[ ! " ${_ZSH_AI_USER_NOTIFIED_ISSUES[*]} " =~ " high " ]]; then
                _zsh_ai_notify_user "warning" "AI suggestions experiencing issues. Performance may be degraded."
                _ZSH_AI_USER_NOTIFIED_ISSUES+=("high")
            fi
            ;;
    esac
}

#
# Display user notification
#
_zsh_ai_notify_user() {
    local notification_type="$1"
    local message="$2"
    
    # Only show notifications if not already shown recently
    local current_time=$(date +%s)
    local last_notification_time=${_ZSH_AI_LAST_NOTIFICATION_TIME:-0}
    
    if [[ $((current_time - last_notification_time)) -lt 300 ]]; then
        return  # Don't spam notifications (5 minute cooldown)
    fi
    
    _ZSH_AI_LAST_NOTIFICATION_TIME=$current_time
    
    case "$notification_type" in
        "error")
            echo "🚨 ZSH AI: $message" >&2
            ;;
        "warning")
            echo "⚠️  ZSH AI: $message" >&2
            ;;
        "info")
            echo "ℹ️  ZSH AI: $message" >&2
            ;;
        "degradation")
            echo "🔄 ZSH AI: $message" >&2
            ;;
        "recovery")
            echo "✅ ZSH AI: $message" >&2
            ;;
    esac
}

#
# Health check system
#
_zsh_ai_perform_health_check() {
    local current_time=$(date +%s)
    
    # Skip if health check was performed recently
    if [[ $((current_time - _ZSH_AI_LAST_HEALTH_CHECK)) -lt $_ZSH_AI_HEALTH_CHECK_INTERVAL ]]; then
        return 0
    fi
    
    _ZSH_AI_LAST_HEALTH_CHECK=$current_time
    
    # Test daemon availability
    if ! _zsh_ai_ping_daemon >/dev/null 2>&1; then
        _zsh_ai_handle_ai_failure "health_check_failed"
        return 1
    fi
    
    # Test API connectivity (if daemon is available)
    if ! _zsh_ai_test_api_health; then
        _zsh_ai_handle_ai_failure "api_health_failed"
        return 1
    fi
    
    # Health check passed - reset error count if in recovery
    if [[ $_ZSH_AI_RECOVERY_MODE == "true" ]] || [[ $_ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE == "true" ]]; then
        _zsh_ai_attempt_recovery_from_degradation
    fi
    
    return 0
}

#
# Test API health through daemon
#
_zsh_ai_test_api_health() {
    local health_request='{"type":"HealthCheck","id":"health_check"}'
    local response
    
    if response=$(_zsh_ai_send_request "$health_request" 2>/dev/null); then
        if echo "$response" | jq -e '.healthy == true' >/dev/null 2>&1; then
            return 0
        fi
    fi
    
    return 1
}

#
# Attempt recovery from degradation mode
#
_zsh_ai_attempt_recovery_from_degradation() {
    if [[ $_ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE == "true" ]]; then
        # Test if AI is working again
        local test_suggestion
        if test_suggestion=$(_zsh_ai_get_suggestion_with_timeout "test" 2>/dev/null); then
            # Recovery successful
            _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=false
            _ZSH_AI_FALLBACK_MODE=false
            _ZSH_AI_FALLBACK_ACTIVE=false
            _ZSH_AI_ERROR_COUNT=0
            _ZSH_AI_RECOVERY_MODE=false
            _ZSH_AI_USER_NOTIFIED_ISSUES=()
            
            _zsh_ai_notify_user "recovery" "AI suggestions restored and working normally."
            return 0
        fi
    fi
    
    return 1
}

#
# Check if recovery attempt should be made based on timing
#
_zsh_ai_should_attempt_recovery() {
    local current_time=$(date +%s)
    local recovery_cooldown="${_ZSH_AI_RECOVERY_COOLDOWN:-60}"
    local last_recovery="${_ZSH_AI_LAST_RECOVERY_CHECK:-0}"
    
    # Check if enough time has passed since last recovery attempt
    if [[ $((current_time - last_recovery)) -ge $recovery_cooldown ]]; then
        return 0
    fi
    
    return 1
}

#
# Get comprehensive system status for diagnostics
#
_zsh_ai_get_system_status() {
    local current_time=$(date +%s)
    
    cat <<EOF
ZSH AI System Status:
  Current Time: $(date)
  AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED
  Fallback Mode: $_ZSH_AI_FALLBACK_MODE
  Graceful Degradation: $_ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE
  Recovery Mode: $_ZSH_AI_RECOVERY_MODE
  Error Count: $_ZSH_AI_ERROR_COUNT
  Last Error Type: $_ZSH_AI_LAST_ERROR_TYPE
  Daemon Restart Count: $_ZSH_AI_DAEMON_RESTART_COUNT
  Last Health Check: $(date -d "@$_ZSH_AI_LAST_HEALTH_CHECK" 2>/dev/null || echo "Never")
  
Daemon Status:
  PID: $_ZSH_AI_DAEMON_PID
  Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET
  Socket Exists: $([[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && echo "Yes" || echo "No")
  
Error History (last 10):
EOF
    
    # Show recent errors
    local error_count=${#_ZSH_AI_ERROR_HISTORY[@]}
    local start_index=$((error_count > 10 ? error_count - 10 : 0))
    
    for ((i = start_index; i < error_count; i++)); do
        local error_entry="${_ZSH_AI_ERROR_HISTORY[$((i + 1))]}"
        local error_time="${error_entry%:*}"
        local error_type="${error_entry#*:}"
        echo "  $(date -d "@$error_time" 2>/dev/null || echo "$error_time"): $error_type"
    done
    
    echo ""
    echo "Recovery Strategies Available:"
    for strategy in "${_ZSH_AI_RECOVERY_STRATEGIES[@]}"; do
        echo "  - $strategy"
    done
}

#
# Try fallback strategies when AI fails
# Implements seamless fallback to existing zsh-autosuggestions strategies
#
_zsh_ai_try_fallback_strategies() {
    local prefix="$1"
    local fallback_strategies=(${=ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES})
    
    # Mark fallback as active
    _ZSH_AI_FALLBACK_ACTIVE=true
    
    # Try each fallback strategy in order
    for strategy in "${fallback_strategies[@]}"; do
        if typeset -f "_zsh_autosuggest_strategy_$strategy" >/dev/null 2>&1; then
            local suggestion
            if suggestion=$(_zsh_autosuggest_strategy_$strategy "$prefix"); then
                if [[ -n "$suggestion" && "$suggestion" != "$prefix" ]]; then
                    echo "$suggestion"
                    return 0
                fi
            fi
        fi
    done
    
    return 1
}

#
# Get AI suggestion with timeout handling
# Prevents hanging on slow API responses
#
_zsh_ai_get_suggestion_with_timeout() {
    local prefix="$1"
    local timeout="$ZSH_AUTOSUGGEST_AI_FALLBACK_TIMEOUT"
    local suggestion=""
    
    # Use timeout to prevent hanging
    if command -v timeout >/dev/null 2>&1; then
        suggestion=$(timeout "$timeout" _zsh_ai_get_suggestion "$prefix" 2>/dev/null)
    else
        # Fallback for systems without timeout command
        suggestion=$(_zsh_ai_get_suggestion "$prefix")
    fi
    
    if [[ -n "$suggestion" ]]; then
        echo "$suggestion"
        return 0
    fi
    
    return 1
}

#
# Reset AI strategy to working state
# Allows recovery from fallback mode when daemon becomes available
#
_zsh_ai_reset_fallback_mode() {
    if [[ "$_ZSH_AI_FALLBACK_MODE" == "true" ]]; then
        # Test if daemon is now available
        if _zsh_ai_ping_daemon >/dev/null 2>&1; then
            echo "AI daemon recovered. Re-enabling AI strategy." >&2
            _ZSH_AI_FALLBACK_MODE=false
            _ZSH_AI_FALLBACK_ACTIVE=false
            _ZSH_AI_ERROR_COUNT=0
            return 0
        fi
    fi
    return 1
}

#
# Get current strategy status for debugging
#
_zsh_ai_get_strategy_status() {
    cat <<EOF
AI Strategy Status:
  Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED
  Registered: $_ZSH_AI_STRATEGY_REGISTERED
  Fallback Mode: $_ZSH_AI_FALLBACK_MODE
  Fallback Active: $_ZSH_AI_FALLBACK_ACTIVE
  Error Count: $_ZSH_AI_ERROR_COUNT
  Current Strategy List: $ZSH_AUTOSUGGEST_STRATEGY
  Original Strategy List: $_ZSH_AI_ORIGINAL_STRATEGY
  Fallback Strategies: $ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES
EOF
}

#
# Restore original strategy configuration
# Useful for disabling AI strategy temporarily
#
_zsh_ai_restore_original_strategy() {
    if [[ -n "$_ZSH_AI_ORIGINAL_STRATEGY" ]]; then
        ZSH_AUTOSUGGEST_STRATEGY="$_ZSH_AI_ORIGINAL_STRATEGY"
        _ZSH_AI_STRATEGY_REGISTERED=false
        echo "Restored original strategy configuration: $ZSH_AUTOSUGGEST_STRATEGY" >&2
        return 0
    else
        echo "No original strategy configuration to restore" >&2
        return 1
    fi
}

#
# Dynamic strategy management functions
#

#
# Enable AI strategy dynamically
#
_zsh_ai_enable_strategy() {
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
    
    # Re-register strategy if not already registered
    if [[ "$_ZSH_AI_STRATEGY_REGISTERED" != "true" ]]; then
        _zsh_ai_register_strategy
    fi
    
    echo "AI strategy enabled" >&2
}

#
# Disable AI strategy dynamically
#
_zsh_ai_disable_strategy() {
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    _ZSH_AI_FALLBACK_MODE=true
    
    # Optionally restore original strategy configuration
    if [[ "$ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES" == "true" ]]; then
        _zsh_ai_restore_original_strategy
    fi
    
    echo "AI strategy disabled" >&2
}

#
# Toggle AI strategy state
#
_zsh_ai_toggle_strategy() {
    if [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" == "true" ]]; then
        _zsh_ai_disable_strategy
    else
        _zsh_ai_enable_strategy
    fi
}

#
# Periodic recovery check (called on precmd hook)
# Attempts to recover from fallback mode periodically and performs health checks
#
_zsh_ai_periodic_recovery_check() {
    local current_time=$(date +%s)
    
    # Perform shell-based daemon health monitoring
    _zsh_ai_monitor_daemon_health
    
    # Perform regular health checks
    _zsh_ai_perform_health_check
    
    # Perform provider health monitoring
    _zsh_ai_periodic_provider_health_check
    
    # Perform comprehensive health monitoring (less frequent)
    local current_time=$(date +%s)
    local last_comprehensive_check=${_ZSH_AI_LAST_COMPREHENSIVE_CHECK:-0}
    if [[ $((current_time - last_comprehensive_check)) -gt 300 ]]; then  # Every 5 minutes
        _ZSH_AI_LAST_COMPREHENSIVE_CHECK=$current_time
        
        # Only run comprehensive check if we're not in fallback mode
        if [[ "$_ZSH_AI_FALLBACK_MODE" != "true" ]]; then
            local health_status
            health_status=$(_zsh_ai_comprehensive_health_check 2>/dev/null)
            
            if [[ "$health_status" != "HEALTHY" ]]; then
                if [[ "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
                    echo "Comprehensive health check failed, attempting intelligent recovery" >&2
                fi
                _zsh_ai_intelligent_recovery >/dev/null 2>&1
            fi
        fi
    fi
    
    # Only check recovery if we're in fallback mode and it's been a while
    if [[ "$_ZSH_AI_FALLBACK_MODE" == "true" ]]; then
        local last_check_time=${_ZSH_AI_LAST_RECOVERY_CHECK:-0}
        
        # Check every 30 seconds
        if [[ $((current_time - last_check_time)) -gt 30 ]]; then
            _ZSH_AI_LAST_RECOVERY_CHECK=$current_time
            
            # Try to reset fallback mode
            _zsh_ai_reset_fallback_mode >/dev/null 2>&1
        fi
    fi
    
    # Clean up old error history (keep only last 50 entries)
    if [[ ${#_ZSH_AI_ERROR_HISTORY[@]} -gt 50 ]]; then
        local new_history=()
        local start_index=$((${#_ZSH_AI_ERROR_HISTORY[@]} - 50))
        for ((i = start_index; i < ${#_ZSH_AI_ERROR_HISTORY[@]}; i++)); do
            new_history+=("${_ZSH_AI_ERROR_HISTORY[$((i + 1))]}")
        done
        _ZSH_AI_ERROR_HISTORY=("${new_history[@]}")
    fi
}

#
# Multi-source suggestion coordination functions
#

#
# Enhanced AI strategy with multi-source coordination
# Collects suggestions from multiple sources and intelligently selects the best one
#
_zsh_autosuggest_strategy_ai_multi_source() {
    local prefix="$1"
    
    # Check if multi-source mode is enabled
    [[ "$ZSH_AUTOSUGGEST_AI_MULTI_SOURCE" != "true" ]] && {
        _zsh_autosuggest_strategy_ai "$prefix"
        return $?
    }
    
    # Validate configuration and initialization
    _zsh_ai_validate_config || return 1
    
    # Check if AI strategy is enabled
    [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" != "true" ]] && return 1
    
    # Validate input
    [[ ${#prefix} -lt "$ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH" ]] && return 1
    
    # Collect suggestions from all available sources
    local suggestions=()
    _zsh_ai_collect_multi_source_suggestions "$prefix" suggestions
    
    # Process and select the best suggestion
    local best_suggestion
    best_suggestion=$(_zsh_ai_select_best_suggestion "$prefix" "${suggestions[@]}")
    
    if [[ -n "$best_suggestion" && "$best_suggestion" != "$prefix" ]]; then
        echo "$best_suggestion"
        return 0
    fi
    
    return 1
}

#
# Collect suggestions from multiple sources
# Gathers suggestions from AI, history, completion, and other strategies
#
_zsh_ai_collect_multi_source_suggestions() {
    local prefix="$1"
    local suggestions_var="$2"
    local source_weights=(${=ZSH_AUTOSUGGEST_AI_SOURCE_WEIGHTS})
    local start_time=$(date +%s%3N 2>/dev/null || date +%s)
    
    # Clear previous suggestions
    eval "${suggestions_var}=()"
    
    # Collect from each configured source
    for weight_spec in "${source_weights[@]}"; do
        local source="${weight_spec%:*}"
        local weight="${weight_spec#*:}"
        
        # Skip if weight is too low (simple comparison without bc)
        local weight_check
        if command -v bc >/dev/null 2>&1; then
            weight_check=$(echo "$weight >= $ZSH_AUTOSUGGEST_AI_MIN_CONFIDENCE" | bc -l 2>/dev/null || echo "1")
        else
            # Simple fallback comparison
            weight_check="1"  # Always include for now
        fi
        [[ "$weight_check" == "1" ]] || continue
        
        local suggestion=""
        local source_start_time=$(date +%s%3N 2>/dev/null || date +%s)
        
        # Get suggestion from source
        case "$source" in
            "ai")
                if [[ "$_ZSH_AI_FALLBACK_MODE" != "true" ]]; then
                    suggestion=$(_zsh_ai_get_suggestion_with_timeout "$prefix" 2>/dev/null)
                fi
                ;;
            "history")
                if typeset -f _zsh_autosuggest_strategy_history >/dev/null 2>&1; then
                    suggestion=$(_zsh_autosuggest_strategy_history "$prefix" 2>/dev/null)
                fi
                ;;
            "completion")
                if typeset -f _zsh_autosuggest_strategy_completion >/dev/null 2>&1; then
                    suggestion=$(_zsh_autosuggest_strategy_completion "$prefix" 2>/dev/null)
                fi
                ;;
            "match_prev_cmd")
                if typeset -f _zsh_autosuggest_strategy_match_prev_cmd >/dev/null 2>&1; then
                    suggestion=$(_zsh_autosuggest_strategy_match_prev_cmd "$prefix" 2>/dev/null)
                fi
                ;;
        esac
        
        # Record performance metrics
        local source_end_time=$(date +%s%3N 2>/dev/null || date +%s)
        local response_time=$((source_end_time - source_start_time))
        _zsh_ai_update_source_performance "$source" "$response_time" "$([[ -n "$suggestion" ]] && echo "1" || echo "0")"
        
        # Add suggestion if valid
        if [[ -n "$suggestion" && "$suggestion" != "$prefix" ]]; then
            # Create suggestion object with metadata
            local suggestion_obj="${source}:${weight}:${response_time}:${suggestion}"
            eval "${suggestions_var}+=(\"\$suggestion_obj\")"
        fi
    done
    
    # Record total collection time
    local end_time=$(date +%s%3N 2>/dev/null || date +%s)
    _ZSH_AI_LAST_MULTI_SOURCE_TIME=$((end_time - start_time))
}

#
# Select the best suggestion from collected suggestions
# Implements intelligent selection based on context, performance, and user preferences
#
_zsh_ai_select_best_suggestion() {
    local prefix="$1"
    shift
    local suggestions=("$@")
    
    # Return empty if no suggestions
    [[ ${#suggestions[@]} -eq 0 ]] && return 1
    
    # If only one suggestion, return it
    if [[ ${#suggestions[@]} -eq 1 ]]; then
        local suggestion_text="${suggestions[1]#*:*:*:}"
        echo "$suggestion_text"
        return 0
    fi
    
    # Apply deduplication if enabled
    if [[ "$ZSH_AUTOSUGGEST_AI_DEDUPLICATE" == "true" ]]; then
        local deduplicated_result
        deduplicated_result=$(_zsh_ai_deduplicate_suggestions "${suggestions[@]}")
        suggestions=(${=deduplicated_result})
    fi
    
    # Apply intelligent selection if enabled
    if [[ "$ZSH_AUTOSUGGEST_AI_INTELLIGENT_SELECTION" == "true" ]]; then
        local best_suggestion
        best_suggestion=$(_zsh_ai_intelligent_selection "$prefix" "${suggestions[@]}")
        if [[ -n "$best_suggestion" ]]; then
            echo "$best_suggestion"
            return 0
        fi
    fi
    
    # Fallback to weight-based selection
    local best_suggestion
    best_suggestion=$(_zsh_ai_weight_based_selection "${suggestions[@]}")
    if [[ -n "$best_suggestion" ]]; then
        echo "$best_suggestion"
        return 0
    fi
    
    return 1
}

#
# Deduplicate suggestions based on content similarity
#
_zsh_ai_deduplicate_suggestions() {
    local suggestions=("$@")
    local unique_suggestions=()
    local seen_suggestions=()
    
    for suggestion_obj in "${suggestions[@]}"; do
        local suggestion_text="${suggestion_obj#*:*:*:}"
        local is_duplicate=false
        
        # Check against existing suggestions
        for seen in "${seen_suggestions[@]}"; do
            if _zsh_ai_suggestions_similar "$suggestion_text" "$seen"; then
                is_duplicate=true
                break
            fi
        done
        
        # Add if not duplicate
        if [[ "$is_duplicate" == "false" ]]; then
            unique_suggestions+=("$suggestion_obj")
            seen_suggestions+=("$suggestion_text")
        fi
    done
    
    # Return unique suggestions as space-separated string for compatibility
    echo "${unique_suggestions[@]}"
}

#
# Check if two suggestions are similar enough to be considered duplicates
#
_zsh_ai_suggestions_similar() {
    local suggestion1="$1"
    local suggestion2="$2"
    
    # Exact match
    [[ "$suggestion1" == "$suggestion2" ]] && return 0
    
    # Check if one is a prefix of the other (with some tolerance)
    if [[ "$suggestion1" == "$suggestion2"* ]] || [[ "$suggestion2" == "$suggestion1"* ]]; then
        local len1=${#suggestion1}
        local len2=${#suggestion2}
        local min_len=$((len1 < len2 ? len1 : len2))
        local max_len=$((len1 > len2 ? len1 : len2))
        
        # Consider similar if the shorter is at least 80% of the longer
        [[ $((min_len * 100 / max_len)) -ge 80 ]] && return 0
    fi
    
    return 1
}

#
# Intelligent suggestion selection based on context and performance
#
_zsh_ai_intelligent_selection() {
    local prefix="$1"
    shift
    local suggestions=("$@")
    local best_suggestion=""
    local best_score=0
    
    for suggestion_obj in "${suggestions[@]}"; do
        local source="${suggestion_obj%%:*}"
        local weight="${suggestion_obj#*:}"; weight="${weight%%:*}"
        local response_time="${suggestion_obj#*:*:}"; response_time="${response_time%%:*}"
        local suggestion_text="${suggestion_obj#*:*:*:}"
        
        # Calculate composite score
        local score
        score=$(_zsh_ai_calculate_suggestion_score "$prefix" "$source" "$weight" "$response_time" "$suggestion_text")
        
        # Update best if this score is higher
        local score_check
        if command -v bc >/dev/null 2>&1; then
            score_check=$(echo "$score > $best_score" | bc -l 2>/dev/null || echo "0")
        else
            # Simple fallback comparison
            score_check="1"  # Always update for now
        fi
        if [[ "$score_check" == "1" ]]; then
            best_score="$score"
            best_suggestion="$suggestion_text"
        fi
    done
    
    echo "$best_suggestion"
}

#
# Calculate suggestion score based on multiple factors
#
_zsh_ai_calculate_suggestion_score() {
    local prefix="$1"
    local source="$2"
    local weight="$3"
    local response_time="$4"
    local suggestion_text="$5"
    
    # Base score from source weight
    local score="$weight"
    
    # Simplified scoring without bc dependency
    if command -v bc >/dev/null 2>&1; then
        # Adjust for response time (faster is better)
        if [[ "$response_time" -gt 0 ]]; then
            local time_penalty=$(echo "scale=3; $response_time / 1000" | bc -l 2>/dev/null || echo "0")
            score=$(echo "scale=3; $score - ($time_penalty * 0.1)" | bc -l 2>/dev/null || echo "$score")
        fi
        
        # Adjust for suggestion length (prefer reasonable length)
        local suggestion_len=${#suggestion_text}
        local prefix_len=${#prefix}
        local length_ratio=$((suggestion_len - prefix_len))
        
        if [[ $length_ratio -gt 0 && $length_ratio -lt 50 ]]; then
            # Bonus for reasonable additional length
            local length_bonus=$(echo "scale=3; $length_ratio / 100" | bc -l 2>/dev/null || echo "0")
            score=$(echo "scale=3; $score + $length_bonus" | bc -l 2>/dev/null || echo "$score")
        elif [[ $length_ratio -gt 100 ]]; then
            # Penalty for very long suggestions
            local length_penalty=$(echo "scale=3; ($length_ratio - 100) / 200" | bc -l 2>/dev/null || echo "0")
            score=$(echo "scale=3; $score - $length_penalty" | bc -l 2>/dev/null || echo "$score")
        fi
        
        # Adjust based on source performance history
        local source_performance
        source_performance=$(_zsh_ai_get_source_performance "$source")
        if [[ -n "$source_performance" ]]; then
            local performance_bonus=$(echo "scale=3; $source_performance * 0.2" | bc -l 2>/dev/null || echo "0")
            score=$(echo "scale=3; $score + $performance_bonus" | bc -l 2>/dev/null || echo "$score")
        fi
    else
        # Simple scoring fallback
        local suggestion_len=${#suggestion_text}
        local prefix_len=${#prefix}
        local length_ratio=$((suggestion_len - prefix_len))
        
        # Simple adjustments without floating point
        if [[ "$response_time" -gt 1000 ]]; then
            score="0.8"  # Penalty for slow responses
        fi
        
        # Safely calculate length ratio
        if [[ $suggestion_len -gt 0 && $prefix_len -gt 0 ]]; then
            local length_ratio=$((suggestion_len - prefix_len))
            if [[ $length_ratio -gt 100 ]]; then
                score="0.6"  # Penalty for very long suggestions
            fi
        fi
    fi
    
    echo "$score"
}

#
# Weight-based selection (fallback method)
#
_zsh_ai_weight_based_selection() {
    local suggestions=("$@")
    local best_suggestion=""
    local best_weight=0
    
    for suggestion_obj in "${suggestions[@]}"; do
        local weight="${suggestion_obj#*:}"; weight="${weight%%:*}"
        local suggestion_text="${suggestion_obj#*:*:*:}"
        
        # Simple weight comparison
        local weight_check
        if command -v bc >/dev/null 2>&1; then
            weight_check=$(echo "$weight > $best_weight" | bc -l 2>/dev/null || echo "0")
        else
            # Simple string comparison fallback
            weight_check="1"  # Always update for simplicity
        fi
        if [[ "$weight_check" == "1" ]]; then
            best_weight="$weight"
            best_suggestion="$suggestion_text"
        fi
    done
    
    echo "$best_suggestion"
}

#
# Update source performance metrics
#
_zsh_ai_update_source_performance() {
    local source="$1"
    local response_time="$2"
    local success="$3"
    
    # Simple performance tracking (could be enhanced with more sophisticated metrics)
    local current_performance
    current_performance=$(_zsh_ai_get_source_performance "$source")
    
    if [[ -z "$current_performance" ]]; then
        current_performance="0.5"  # Default performance
    fi
    
    # Update performance based on success and response time
    local new_performance
    if command -v bc >/dev/null 2>&1; then
        if [[ "$success" == "1" ]]; then
            # Success: improve performance, but penalize slow responses
            local time_factor=$(echo "scale=3; 1000 / ($response_time + 100)" | bc -l 2>/dev/null || echo "1")
            new_performance=$(echo "scale=3; ($current_performance * 0.9) + (0.1 * $time_factor)" | bc -l 2>/dev/null || echo "$current_performance")
        else
            # Failure: decrease performance
            new_performance=$(echo "scale=3; $current_performance * 0.8" | bc -l 2>/dev/null || echo "$current_performance")
        fi
    else
        # Simple performance update without bc
        if [[ "$success" == "1" ]]; then
            if [[ "$response_time" -lt 500 ]]; then
                new_performance="0.9"  # Good performance
            else
                new_performance="0.7"  # Slower performance
            fi
        else
            new_performance="0.3"  # Poor performance
        fi
    fi
    
    # Store updated performance
    _zsh_ai_set_source_performance "$source" "$new_performance"
}

#
# Get source performance metric
#
_zsh_ai_get_source_performance() {
    local source="$1"
    
    for perf_entry in "${_ZSH_AI_SOURCE_PERFORMANCE[@]}"; do
        if [[ "$perf_entry" == "$source:"* ]]; then
            echo "${perf_entry#*:}"
            return 0
        fi
    done
    
    return 1
}

#
# Set source performance metric
#
_zsh_ai_set_source_performance() {
    local source="$1"
    local performance="$2"
    local updated=false
    
    # Update existing entry
    local i=1
    while [[ $i -le ${#_ZSH_AI_SOURCE_PERFORMANCE[@]} ]]; do
        if [[ "${_ZSH_AI_SOURCE_PERFORMANCE[$i]}" == "$source:"* ]]; then
            _ZSH_AI_SOURCE_PERFORMANCE[$i]="$source:$performance"
            updated=true
            break
        fi
        ((i++))
    done
    
    # Add new entry if not found
    if [[ "$updated" == "false" ]]; then
        _ZSH_AI_SOURCE_PERFORMANCE+=("$source:$performance")
    fi
}

#
# Get multi-source statistics for debugging
#
_zsh_ai_get_multi_source_stats() {
    cat <<EOF
Multi-Source Statistics:
  Multi-Source Mode: $ZSH_AUTOSUGGEST_AI_MULTI_SOURCE
  Merge Suggestions: $ZSH_AUTOSUGGEST_AI_MERGE_SUGGESTIONS
  Deduplicate: $ZSH_AUTOSUGGEST_AI_DEDUPLICATE
  Intelligent Selection: $ZSH_AUTOSUGGEST_AI_INTELLIGENT_SELECTION
  Last Collection Time: ${_ZSH_AI_LAST_MULTI_SOURCE_TIME}ms
  Source Weights: $ZSH_AUTOSUGGEST_AI_SOURCE_WEIGHTS
  Source Performance:
EOF
    
    for perf_entry in "${_ZSH_AI_SOURCE_PERFORMANCE[@]}"; do
        echo "    ${perf_entry%:*}: ${perf_entry#*:}"
    done
}

#
# Multi-provider support functions
#

#
# Get list of available providers
#
_zsh_ai_get_available_providers() {
    local providers=()
    
    # Send request to daemon to get available providers
    local request='{"type":"ListProviders","id":"list_providers"}'
    local response
    
    if response=$(_zsh_ai_send_request "$request" 2>/dev/null); then
        # Parse JSON response to extract provider list
        if command -v jq >/dev/null 2>&1; then
            echo "$response" | jq -r '.providers[]? // empty' 2>/dev/null
        else
            # Fallback parsing without jq
            echo "$response" | grep -o '"[^"]*"' | sed 's/"//g' | grep -E '^(openai|ollama|anthropic|gemini)$'
        fi
    else
        # Fallback to configured providers if daemon is not available
        echo "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER"
        echo "$ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS" | tr ' ' '\n'
    fi
}

#
# Check provider health status
#
_zsh_ai_check_provider_health() {
    local provider="$1"
    local request="{\"type\":\"CheckProviderHealth\",\"id\":\"health_check\",\"provider\":\"$provider\"}"
    local response
    
    if response=$(_zsh_ai_send_request "$request" 2>/dev/null); then
        if command -v jq >/dev/null 2>&1; then
            local status
            status=$(echo "$response" | jq -r '.status // "unknown"' 2>/dev/null)
            echo "$status"
        else
            # Fallback parsing
            if echo "$response" | grep -q '"status":"healthy"'; then
                echo "healthy"
            elif echo "$response" | grep -q '"status":"unhealthy"'; then
                echo "unhealthy"
            else
                echo "unknown"
            fi
        fi
    else
        echo "unavailable"
    fi
}

#
# Switch to a different provider
#
_zsh_ai_switch_provider() {
    local new_provider="$1"
    local force="${2:-false}"
    
    # Validate provider
    if [[ -z "$new_provider" ]]; then
        echo "Error: Provider name required" >&2
        return 1
    fi
    
    # Check if provider is available (unless forced)
    if [[ "$force" != "true" ]]; then
        local available_providers
        available_providers=$(_zsh_ai_get_available_providers)
        if ! echo "$available_providers" | grep -q "^$new_provider$"; then
            echo "Error: Provider '$new_provider' is not available" >&2
            echo "Available providers: $(echo "$available_providers" | tr '\n' ' ')" >&2
            return 1
        fi
    fi
    
    # Send switch request to daemon
    local request="{\"type\":\"SwitchProvider\",\"id\":\"switch_provider\",\"provider\":\"$new_provider\"}"
    local response
    
    if response=$(_zsh_ai_send_request "$request" 2>/dev/null); then
        # Update local configuration
        ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="$new_provider"
        _ZSH_AI_CURRENT_PROVIDER="$new_provider"
        
        # Record switch in history
        local timestamp=$(date +%s)
        _ZSH_AI_PROVIDER_SWITCH_HISTORY+=("${timestamp}:${new_provider}")
        
        echo "✅ Switched to provider: $new_provider"
        return 0
    else
        echo "❌ Failed to switch to provider: $new_provider" >&2
        return 1
    fi
}

#
# Get current provider status
#
_zsh_ai_get_provider_status() {
    local provider="${1:-$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER}"
    local health_status
    local response_time="unknown"
    
    # Check health
    health_status=$(_zsh_ai_check_provider_health "$provider")
    
    # Get additional metrics if available
    local request="{\"type\":\"GetProviderStats\",\"id\":\"provider_stats\",\"provider\":\"$provider\"}"
    local response
    
    if response=$(_zsh_ai_send_request "$request" 2>/dev/null); then
        if command -v jq >/dev/null 2>&1; then
            response_time=$(echo "$response" | jq -r '.response_time // "unknown"' 2>/dev/null)
        fi
    fi
    
    cat <<EOF
Provider: $provider
Health: $health_status
Response Time: $response_time
EOF
}

#
# Provider-aware caching functions
#

#
# Generate provider-specific cache key
#
_zsh_ai_generate_provider_cache_key() {
    local prefix="$1"
    local provider="$2"
    local context_hash="$3"
    
    # Include provider in cache key to avoid cross-provider cache pollution
    local cache_input="${provider}:${prefix}:${context_hash}"
    
    # Generate hash
    if command -v sha256sum >/dev/null 2>&1; then
        echo "$cache_input" | sha256sum | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        echo "$cache_input" | shasum -a 256 | cut -d' ' -f1
    elif command -v md5sum >/dev/null 2>&1; then
        echo "$cache_input" | md5sum | cut -d' ' -f1
    else
        echo "$cache_input" | cksum | cut -d' ' -f1
    fi
}

#
# Provider health monitoring
#

#
# Periodic provider health check
#
_zsh_ai_periodic_provider_health_check() {
    local current_time=$(date +%s)
    local last_check=${_ZSH_AI_LAST_PROVIDER_HEALTH_CHECK:-0}
    local check_interval=$ZSH_AUTOSUGGEST_AI_PROVIDER_HEALTH_CHECK_INTERVAL
    
    # Skip if not enough time has passed
    if [[ $((current_time - last_check)) -lt $check_interval ]]; then
        return 0
    fi
    
    _ZSH_AI_LAST_PROVIDER_HEALTH_CHECK=$current_time
    
    # Check primary provider health
    local primary_health
    primary_health=$(_zsh_ai_check_provider_health "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER")
    
    # If primary provider is unhealthy and auto-switching is enabled, try fallback
    if [[ "$primary_health" != "healthy" ]] && [[ "$ZSH_AUTOSUGGEST_AI_AUTO_PROVIDER_SWITCHING" == "true" ]]; then
        _zsh_ai_attempt_provider_failover
    fi
}

#
# Attempt provider failover
#
_zsh_ai_attempt_provider_failover() {
    local fallback_providers
    fallback_providers=(${=ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS})
    
    for provider in "${fallback_providers[@]}"; do
        if [[ "$provider" != "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER" ]]; then
            local health
            health=$(_zsh_ai_check_provider_health "$provider")
            
            if [[ "$health" == "healthy" ]]; then
                echo "🔄 Auto-switching to healthy provider: $provider" >&2
                if _zsh_ai_switch_provider "$provider" "true"; then
                    ((_ZSH_AI_PROVIDER_FAILOVER_COUNT++))
                    return 0
                fi
            fi
        fi
    done
    
    echo "⚠️  No healthy fallback providers available" >&2
    return 1
}

# Administrative functions for manual recovery and diagnostics
#

#
# Manually trigger recovery process
#
zsh_ai_recover() {
    echo "🔄 Initiating manual AI recovery..."
    
    # Reset all error states
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=false
    _ZSH_AI_RECOVERY_MODE=false
    _ZSH_AI_USER_NOTIFIED_ISSUES=()
    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
    
    # Attempt to restart daemon
    if _zsh_ai_recovery_restart_daemon; then
        echo "✅ Daemon restarted successfully"
        
        # Test functionality
        if _zsh_ai_test_ipc_connection; then
            echo "✅ IPC connection working"
            
            if _zsh_ai_test_api_health; then
                echo "✅ API health check passed"
                echo "🎉 AI recovery completed successfully!"
                ZSH_AUTOSUGGEST_AI_ENABLED=true
                return 0
            else
                echo "⚠️  API health check failed"
            fi
        else
            echo "❌ IPC connection failed"
        fi
    else
        echo "❌ Failed to restart daemon"
    fi
    
    echo "❌ Manual recovery failed. Check system status with 'zsh_ai_status'"
    return 1
}

#
# Display comprehensive system status with multi-provider information
#
zsh_ai_status() {
    echo "🤖 ZSH AI Strategy Status"
    echo "========================"
    echo ""
    
    # Basic system status
    echo "System Status:"
    echo "  AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
    echo "  Daemon PID: ${_ZSH_AI_DAEMON_PID:-"Not running"}"
    echo "  Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    echo "  Socket Exists: $([[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && echo "Yes" || echo "No")"
    echo ""
    
    # Provider information
    echo "Provider Configuration:"
    echo "  Primary Provider: $ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER"
    echo "  Fallback Providers: $ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS"
    echo "  Local Only Mode: $ZSH_AUTOSUGGEST_AI_LOCAL_ONLY"
    echo "  Auto Provider Switching: $ZSH_AUTOSUGGEST_AI_AUTO_PROVIDER_SWITCHING"
    echo ""
    
    # Provider health status
    echo "Provider Health Status:"
    local available_providers
    available_providers=$(_zsh_ai_get_available_providers 2>/dev/null)
    
    if [[ -n "$available_providers" ]]; then
        while IFS= read -r provider; do
            if [[ -n "$provider" ]]; then
                local health_status
                health_status=$(_zsh_ai_check_provider_health "$provider" 2>/dev/null)
                local status_icon
                case "$health_status" in
                    "healthy") status_icon="✅" ;;
                    "unhealthy") status_icon="❌" ;;
                    "unavailable") status_icon="🔌" ;;
                    *) status_icon="❓" ;;
                esac
                
                local current_marker=""
                if [[ "$provider" == "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER" ]]; then
                    current_marker=" (current)"
                fi
                
                echo "  $status_icon $provider: $health_status$current_marker"
            fi
        done <<< "$available_providers"
    else
        echo "  ❌ Unable to retrieve provider information"
    fi
    echo ""
    
    # Performance metrics
    if [[ ${#_ZSH_AI_PROVIDER_SWITCH_HISTORY[@]} -gt 0 ]]; then
        echo "Provider Switch History (last 5):"
        local count=0
        local total=${#_ZSH_AI_PROVIDER_SWITCH_HISTORY[@]}
        local start=$((total > 5 ? total - 5 : 0))
        
        for ((i = start; i < total; i++)); do
            local entry="${_ZSH_AI_PROVIDER_SWITCH_HISTORY[$((i + 1))]}"
            local timestamp="${entry%:*}"
            local provider="${entry#*:}"
            local date_str
            date_str=$(date -d "@$timestamp" 2>/dev/null || echo "$timestamp")
            echo "  🔄 $date_str: Switched to $provider"
        done
        echo ""
    fi
    
    # Error information
    echo "Error Information:"
    echo "  Error Count: $_ZSH_AI_ERROR_COUNT"
    echo "  Fallback Mode: $_ZSH_AI_FALLBACK_MODE"
    echo "  Provider Failover Count: $_ZSH_AI_PROVIDER_FAILOVER_COUNT"
    echo "  Last Error: ${_ZSH_AI_LAST_ERROR_TYPE:-"None"}"
    echo ""
    
    # Session information
    echo "Session Information:"
    echo "  Session ID: $_ZSH_AI_DAEMON_SESSION_ID"
    echo "  Active Sessions: ${#_ZSH_AI_DAEMON_SHARED_SESSIONS[@]}"
    echo "  Request Counter: $_ZSH_AI_REQUEST_COUNTER"
    echo ""
    
    # Configuration files
    echo "Configuration:"
    local config_file
    config_file=$(_zsh_ai_get_user_config_path 2>/dev/null)
    echo "  Config File: ${config_file:-"Not found"}"
    echo "  Install Dir: $ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR"
    echo "  Binary Path: $(_zsh_ai_get_daemon_binary_path 2>/dev/null || echo "Not found")"
}

#
# Reset AI system to initial state
#
zsh_ai_reset() {
    echo "🔄 Resetting AI system..."
    
    # Stop daemon
    if [[ -n "$_ZSH_AI_DAEMON_PID" ]] && kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
        kill "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        sleep 1
        if kill -0 "$_ZSH_AI_DAEMON_PID" 2>/dev/null; then
            kill -9 "$_ZSH_AI_DAEMON_PID" 2>/dev/null
        fi
    fi
    
    # Clean up socket
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
    
    # Reset all variables
    _ZSH_AI_DAEMON_PID=""
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_GRACEFUL_DEGRADATION_ACTIVE=false
    _ZSH_AI_RECOVERY_MODE=false
    _ZSH_AI_USER_NOTIFIED_ISSUES=()
    _ZSH_AI_ERROR_HISTORY=()
    _ZSH_AI_DAEMON_RESTART_COUNT=0
    _ZSH_AI_CURRENT_RECOVERY_STRATEGY=0
    _ZSH_AI_LAST_HEALTH_CHECK=0
    
    # Restart setup
    _zsh_autosuggest_ai_setup
    
    echo "✅ AI system reset completed"
}

#
# Enable debug mode
#
zsh_ai_debug() {
    ZSH_AUTOSUGGEST_AI_DEBUG=true
    echo "🐛 AI debug mode enabled"
    echo "Debug information will be shown for AI operations"
}

#
# Disable debug mode
#
zsh_ai_debug_off() {
    ZSH_AUTOSUGGEST_AI_DEBUG=false
    echo "🔇 AI debug mode disabled"
}

#
# Test AI functionality
#
zsh_ai_test() {
    echo "🧪 Testing AI functionality..."
    
    # Test daemon connection
    if _zsh_ai_ping_daemon; then
        echo "✅ Daemon connection: OK"
    else
        echo "❌ Daemon connection: FAILED"
        return 1
    fi
    
    # Test API health
    if _zsh_ai_test_api_health; then
        echo "✅ API health: OK"
    else
        echo "❌ API health: FAILED"
        return 1
    fi
    
    # Test suggestion generation
    local test_suggestion
    if test_suggestion=$(_zsh_ai_get_suggestion_with_timeout "git" 2>/dev/null); then
        if [[ -n "$test_suggestion" ]]; then
            echo "✅ Suggestion generation: OK"
            echo "   Sample suggestion: $test_suggestion"
        else
            echo "⚠️  Suggestion generation: Empty response"
        fi
    else
        echo "❌ Suggestion generation: FAILED"
        return 1
    fi
    
    echo "🎉 All tests passed!"
    return 0
}

#
# Switch to a different AI provider
#
zsh_ai_switch_provider() {
    local provider="$1"
    
    if [[ -z "$provider" ]]; then
        echo "Usage: zsh_ai_switch_provider <provider_name>"
        echo ""
        echo "Available providers:"
        _zsh_ai_get_available_providers | sed 's/^/  /'
        return 1
    fi
    
    echo "🔄 Switching to provider: $provider"
    if _zsh_ai_switch_provider "$provider"; then
        echo "✅ Successfully switched to $provider"
        echo ""
        echo "Current provider status:"
        _zsh_ai_get_provider_status "$provider"
    else
        echo "❌ Failed to switch to $provider"
        return 1
    fi
}

#
# List all available AI providers
#
zsh_ai_list_providers() {
    echo "🔍 Available AI Providers:"
    echo "========================="
    echo ""
    
    local available_providers
    available_providers=$(_zsh_ai_get_available_providers 2>/dev/null)
    
    if [[ -n "$available_providers" ]]; then
        while IFS= read -r provider; do
            if [[ -n "$provider" ]]; then
                local health_status
                health_status=$(_zsh_ai_check_provider_health "$provider" 2>/dev/null)
                
                local status_icon
                case "$health_status" in
                    "healthy") status_icon="✅" ;;
                    "unhealthy") status_icon="❌" ;;
                    "unavailable") status_icon="🔌" ;;
                    *) status_icon="❓" ;;
                esac
                
                local current_marker=""
                if [[ "$provider" == "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER" ]]; then
                    current_marker=" (current primary)"
                fi
                
                local fallback_marker=""
                if echo "$ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS" | grep -q "$provider"; then
                    fallback_marker=" (fallback)"
                fi
                
                echo "$status_icon $provider - $health_status$current_marker$fallback_marker"
            fi
        done <<< "$available_providers"
    else
        echo "❌ No providers available or daemon not responding"
        echo ""
        echo "Configured providers:"
        echo "  Primary: $ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER"
        echo "  Fallback: $ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS"
    fi
}

#
# Test all configured AI providers
#
zsh_ai_test_providers() {
    echo "🧪 Testing All AI Providers"
    echo "============================"
    echo ""
    
    local available_providers
    available_providers=$(_zsh_ai_get_available_providers 2>/dev/null)
    local test_prefix="git"
    local total_tests=0
    local passed_tests=0
    
    if [[ -n "$available_providers" ]]; then
        while IFS= read -r provider; do
            if [[ -n "$provider" ]]; then
                ((total_tests++))
                echo "Testing provider: $provider"
                echo "----------------------------"
                
                # Health check
                local health_status
                health_status=$(_zsh_ai_check_provider_health "$provider" 2>/dev/null)
                echo "  Health Status: $health_status"
                
                if [[ "$health_status" == "healthy" ]]; then
                    # Test suggestion generation
                    echo "  Testing suggestion generation..."
                    local suggestion
                    if suggestion=$(_zsh_ai_get_suggestion "$test_prefix" "$provider" 2>/dev/null); then
                        if [[ -n "$suggestion" ]]; then
                            echo "  ✅ Suggestion: $suggestion"
                            ((passed_tests++))
                        else
                            echo "  ⚠️  Empty suggestion returned"
                        fi
                    else
                        echo "  ❌ Suggestion generation failed"
                    fi
                else
                    echo "  ❌ Provider unhealthy, skipping suggestion test"
                fi
                
                echo ""
            fi
        done <<< "$available_providers"
        
        echo "Test Results: $passed_tests/$total_tests providers passed"
        
        if [[ $passed_tests -eq $total_tests ]]; then
            echo "🎉 All providers are working correctly!"
            return 0
        elif [[ $passed_tests -gt 0 ]]; then
            echo "⚠️  Some providers have issues"
            return 1
        else
            echo "❌ All providers failed tests"
            return 1
        fi
    else
        echo "❌ No providers available for testing"
        return 1
    fi
}

#
# Check health of a specific provider
#
zsh_ai_check_provider() {
    local provider="${1:-$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER}"
    
    echo "🏥 Checking Provider Health: $provider"
    echo "======================================"
    echo ""
    
    # Basic health check
    local health_status
    health_status=$(_zsh_ai_check_provider_health "$provider" 2>/dev/null)
    echo "Health Status: $health_status"
    
    # Get detailed status
    _zsh_ai_get_provider_status "$provider"
    
    # Test suggestion if healthy
    if [[ "$health_status" == "healthy" ]]; then
        echo ""
        echo "Testing suggestion generation..."
        local suggestion
        if suggestion=$(_zsh_ai_get_suggestion "git" "$provider" 2>/dev/null); then
            if [[ -n "$suggestion" ]]; then
                echo "✅ Test suggestion: $suggestion"
            else
                echo "⚠️  Empty suggestion returned"
            fi
        else
            echo "❌ Suggestion generation failed"
        fi
    fi
}

#
# Enhanced test command with provider-specific testing
#
zsh_ai_test() {
    local provider="$1"
    
    if [[ -n "$provider" ]]; then
        # Test specific provider
        echo "🧪 Testing specific provider: $provider"
        zsh_ai_check_provider "$provider"
    else
        # Test all providers
        echo "🧪 Testing AI functionality (all providers)..."
        echo ""
        
        # Test daemon connection first
        if _zsh_ai_ping_daemon; then
            echo "✅ Daemon connection: OK"
        else
            echo "❌ Daemon connection: FAILED"
            return 1
        fi
        
        echo ""
        
        # Test all providers
        zsh_ai_test_providers
    fi
}

#
# Show help for AI commands
#
zsh_ai_help() {
    cat <<EOF
ZSH AI Strategy Commands:

System Management:
  zsh_ai_status              - Show comprehensive system status with provider info
  zsh_ai_recover             - Manually trigger recovery process
  zsh_ai_recover_enhanced    - Enhanced recovery with intelligent strategies
  zsh_ai_health_check        - Comprehensive health check
  zsh_ai_diagnostics         - Generate detailed diagnostics report
  zsh_ai_reset               - Reset AI system to initial state
  zsh_ai_debug               - Enable debug mode
  zsh_ai_debug_off           - Disable debug mode

Provider Management:
  zsh_ai_list_providers      - List all available AI providers with status
  zsh_ai_switch_provider <provider> - Switch to a different AI provider
  zsh_ai_check_provider [provider]  - Check health of specific provider
  zsh_ai_test [provider]     - Test AI functionality (all or specific provider)
  zsh_ai_test_providers      - Test all configured providers

Help:
  zsh_ai_help                - Show this help message

Configuration Variables:
  ZSH_AUTOSUGGEST_AI_ENABLED                    - Enable/disable AI suggestions
  ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER           - Primary AI provider
  ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS         - Space-separated fallback providers
  ZSH_AUTOSUGGEST_AI_LOCAL_ONLY                 - Restrict to local providers only
  ZSH_AUTOSUGGEST_AI_AUTO_PROVIDER_SWITCHING    - Enable automatic provider failover
  ZSH_AUTOSUGGEST_AI_PROVIDER_TIMEOUT           - Provider request timeout
  ZSH_AUTOSUGGEST_AI_DEBUG                      - Enable debug output

Examples:
  zsh_ai_list_providers                         - Show all providers
  zsh_ai_switch_provider ollama                 - Switch to Ollama provider
  zsh_ai_test openai                           - Test OpenAI provider specifically
  zsh_ai_check_provider anthropic              - Check Anthropic provider health

For more information, see the documentation or check system status.
EOF
}

# Initialize AI strategy if this script is sourced
if [[ "${BASH_SOURCE[0]}" != "${0}" ]] || [[ "${(%):-%N}" != "${0}" ]]; then
    _zsh_autosuggest_ai_setup
fi
#
# Daemon Instance Recovery and Cleanup Utilities
# Provides shell functions for detecting and cleaning up stale daemon processes
#

#
# Detect and clean up stale daemon processes
#
zsh_ai_cleanup_stale_instances() {
    echo "🧹 Cleaning up stale daemon instances..."
    
    local cleaned_count=0
    local socket_dir="/tmp"
    local config_dir="$ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR"
    
    # Clean up stale socket files
    for socket_file in "$socket_dir"/zsh-ai-daemon*.sock; do
        [[ -e "$socket_file" ]] || continue
        
        local lock_file="${socket_file%.sock}.lock"
        
        if [[ -f "$lock_file" ]]; then
            # Check if lock is stale
            if _zsh_ai_is_lock_stale "$lock_file"; then
                echo "  Removing stale lock: $lock_file"
                rm -f "$lock_file" 2>/dev/null
                ((cleaned_count++))
            fi
        fi
        
        # Check if socket is orphaned (no corresponding process)
        if [[ -S "$socket_file" ]] && ! _zsh_ai_is_socket_active "$socket_file"; then
            echo "  Removing orphaned socket: $socket_file"
            rm -f "$socket_file" 2>/dev/null
            ((cleaned_count++))
        fi
    done
    
    # Clean up stale PID files
    for pid_file in "$socket_dir"/zsh-ai-daemon*.pid; do
        [[ -e "$pid_file" ]] || continue
        
        if _zsh_ai_is_pid_file_stale "$pid_file"; then
            echo "  Removing stale PID file: $pid_file"
            rm -f "$pid_file" 2>/dev/null
            ((cleaned_count++))
        fi
    done
    
    # Clean up stale log files (older than 7 days)
    find "$socket_dir" -name "zsh-ai-daemon*.log" -mtime +7 -type f 2>/dev/null | while read -r log_file; do
        echo "  Removing old log file: $log_file"
        rm -f "$log_file" 2>/dev/null
        ((cleaned_count++))
    done
    
    if [[ $cleaned_count -gt 0 ]]; then
        echo "✅ Cleaned up $cleaned_count stale files"
    else
        echo "✅ No stale instances found"
    fi
}

#
# Check if a lock file is stale
#
_zsh_ai_is_lock_stale() {
    local lock_file="$1"
    
    [[ -f "$lock_file" ]] || return 0  # Missing lock file is considered stale
    
    # Read lock file content (format: PID|SOCKET_PATH|CREATED_AT|LAST_HEARTBEAT)
    local lock_content
    lock_content=$(cat "$lock_file" 2>/dev/null) || return 0
    
    local pid socket_path created_at last_heartbeat
    IFS='|' read -r pid socket_path created_at last_heartbeat <<< "$lock_content"
    
    # Check if PID is valid and process is running
    if [[ -n "$pid" ]] && [[ "$pid" =~ ^[0-9]+$ ]]; then
        if kill -0 "$pid" 2>/dev/null; then
            # Process exists, check heartbeat age
            local current_time=$(date +%s)
            local heartbeat_age=$((current_time - last_heartbeat))
            
            # Consider stale if heartbeat is older than 5 minutes
            if [[ $heartbeat_age -gt 300 ]]; then
                return 0  # Stale
            else
                return 1  # Not stale
            fi
        else
            return 0  # Process doesn't exist, lock is stale
        fi
    else
        return 0  # Invalid PID format, lock is stale
    fi
}

#
# Check if a socket is actively being used
#
_zsh_ai_is_socket_active() {
    local socket_file="$1"
    
    [[ -S "$socket_file" ]] || return 1  # Not a socket
    
    # Try to connect to the socket with a timeout
    if command -v timeout >/dev/null 2>&1; then
        if echo '{"type":"Ping","id":"test"}' | timeout 1 nc -U "$socket_file" >/dev/null 2>&1; then
            return 0  # Socket is active
        fi
    else
        # Fallback without timeout
        if echo '{"type":"Ping","id":"test"}' | nc -U "$socket_file" >/dev/null 2>&1; then
            return 0  # Socket is active
        fi
    fi
    
    return 1  # Socket is not responding
}

#
# Check if a PID file is stale
#
_zsh_ai_is_pid_file_stale() {
    local pid_file="$1"
    
    [[ -f "$pid_file" ]] || return 0  # Missing PID file is considered stale
    
    local pid
    pid=$(cat "$pid_file" 2>/dev/null) || return 0
    
    # Check if PID is valid and process is running
    if [[ -n "$pid" ]] && [[ "$pid" =~ ^[0-9]+$ ]]; then
        if kill -0 "$pid" 2>/dev/null; then
            return 1  # Process exists, not stale
        else
            return 0  # Process doesn't exist, PID file is stale
        fi
    else
        return 0  # Invalid PID format, PID file is stale
    fi
}

#
# List all daemon instances (running and stale)
#
zsh_ai_list_instances() {
    echo "📋 Daemon Instance Status:"
    echo ""
    
    local found_instances=false
    local socket_dir="/tmp"
    
    # Check for socket files
    for socket_file in "$socket_dir"/zsh-ai-daemon*.sock; do
        [[ -e "$socket_file" ]] || continue
        found_instances=true
        
        local lock_file="${socket_file%.sock}.lock"
        local pid_file="${socket_file%.sock}.pid"
        local log_file="${socket_file%.sock}.log"
        
        echo "Socket: $socket_file"
        
        # Check socket status
        if [[ -S "$socket_file" ]]; then
            if _zsh_ai_is_socket_active "$socket_file"; then
                echo "  Status: ✅ Active"
            else
                echo "  Status: ❌ Inactive/Orphaned"
            fi
        else
            echo "  Status: ❓ Not a socket"
        fi
        
        # Check lock file
        if [[ -f "$lock_file" ]]; then
            local lock_content
            lock_content=$(cat "$lock_file" 2>/dev/null)
            if [[ -n "$lock_content" ]]; then
                local pid socket_path created_at last_heartbeat
                IFS='|' read -r pid socket_path created_at last_heartbeat <<< "$lock_content"
                
                echo "  Lock File: $lock_file"
                echo "    PID: $pid"
                echo "    Created: $(date -d "@$created_at" 2>/dev/null || echo "$created_at")"
                echo "    Last Heartbeat: $(date -d "@$last_heartbeat" 2>/dev/null || echo "$last_heartbeat")"
                
                if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                    echo "    Process: ✅ Running"
                else
                    echo "    Process: ❌ Not running"
                fi
                
                if _zsh_ai_is_lock_stale "$lock_file"; then
                    echo "    Lock Status: ❌ Stale"
                else
                    echo "    Lock Status: ✅ Valid"
                fi
            fi
        else
            echo "  Lock File: ❌ Missing"
        fi
        
        # Check PID file
        if [[ -f "$pid_file" ]]; then
            local pid
            pid=$(cat "$pid_file" 2>/dev/null)
            echo "  PID File: $pid_file (PID: $pid)"
            
            if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                echo "    Process: ✅ Running"
            else
                echo "    Process: ❌ Not running"
            fi
        else
            echo "  PID File: ❌ Missing"
        fi
        
        # Check log file
        if [[ -f "$log_file" ]]; then
            local log_size
            log_size=$(stat -f%z "$log_file" 2>/dev/null || stat -c%s "$log_file" 2>/dev/null || echo "unknown")
            local log_modified
            log_modified=$(stat -f%m "$log_file" 2>/dev/null || stat -c%Y "$log_file" 2>/dev/null)
            echo "  Log File: $log_file"
            echo "    Size: $log_size bytes"
            if [[ -n "$log_modified" ]]; then
                echo "    Modified: $(date -d "@$log_modified" 2>/dev/null || echo "$log_modified")"
            fi
        else
            echo "  Log File: ❌ Missing"
        fi
        
        echo ""
    done
    
    if [[ "$found_instances" != "true" ]]; then
        echo "No daemon instances found."
    fi
}

#
# Force restart daemon with cleanup
#
zsh_ai_restart_daemon() {
    echo "🔄 Restarting daemon with cleanup..."
    
    # Stop current daemon
    zsh_ai_stop_daemon_force
    
    # Clean up stale instances
    zsh_ai_cleanup_stale_instances
    
    # Start daemon
    if _zsh_ai_start_daemon; then
        echo "✅ Daemon restarted successfully"
        
        # Verify daemon is working
        if _zsh_ai_ping_daemon >/dev/null 2>&1; then
            echo "✅ Daemon is responding to requests"
        else
            echo "⚠️  Daemon started but not responding to requests"
        fi
    else
        echo "❌ Failed to restart daemon"
        return 1
    fi
}

#
# Force stop daemon and clean up all related processes
#
zsh_ai_stop_daemon_force() {
    echo "🛑 Force stopping daemon..."
    
    local stopped_count=0
    
    # Stop daemon using existing function first
    if _zsh_ai_stop_daemon >/dev/null 2>&1; then
        ((stopped_count++))
    fi
    
    # Find and kill any remaining daemon processes
    local daemon_pids
    daemon_pids=$(pgrep -f "zsh-ai-daemon" 2>/dev/null)
    
    if [[ -n "$daemon_pids" ]]; then
        echo "  Found running daemon processes: $daemon_pids"
        
        for pid in $daemon_pids; do
            if kill -0 "$pid" 2>/dev/null; then
                echo "  Stopping process $pid..."
                kill "$pid" 2>/dev/null
                sleep 0.5
                
                # Force kill if still running
                if kill -0 "$pid" 2>/dev/null; then
                    echo "  Force killing process $pid..."
                    kill -9 "$pid" 2>/dev/null
                fi
                ((stopped_count++))
            fi
        done
    fi
    
    # Clean up socket files
    local socket_dir="/tmp"
    for socket_file in "$socket_dir"/zsh-ai-daemon*.sock; do
        [[ -e "$socket_file" ]] && rm -f "$socket_file" 2>/dev/null
    done
    
    # Clean up lock files
    for lock_file in "$socket_dir"/zsh-ai-daemon*.lock; do
        [[ -e "$lock_file" ]] && rm -f "$lock_file" 2>/dev/null
    done
    
    # Clean up PID files
    for pid_file in "$socket_dir"/zsh-ai-daemon*.pid; do
        [[ -e "$pid_file" ]] && rm -f "$pid_file" 2>/dev/null
    done
    
    # Reset daemon state variables
    _ZSH_AI_DAEMON_PID=""
    _ZSH_AI_DAEMON_SESSION_ID=""
    _ZSH_AI_DAEMON_SHARED_SESSIONS=()
    
    if [[ $stopped_count -gt 0 ]]; then
        echo "✅ Stopped $stopped_count daemon processes"
    else
        echo "✅ No daemon processes were running"
    fi
}

#
# Comprehensive daemon health check and diagnostics
#
zsh_ai_daemon_diagnostics() {
    echo "🔍 Comprehensive Daemon Diagnostics"
    echo "=================================="
    echo ""
    
    # Basic system information
    echo "System Information:"
    echo "  OS: $(uname -s)"
    echo "  Shell: $SHELL"
    echo "  User: $USER"
    echo "  Current PID: $$"
    echo "  Working Directory: $PWD"
    echo ""
    
    # Configuration status
    echo "Configuration:"
    echo "  AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
    echo "  Socket Path: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    echo "  Config Dir: $ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR"
    echo "  Install Dir: $ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR"
    echo ""
    
    # Daemon status
    echo "Daemon Status:"
    local daemon_binary
    daemon_binary=$(_zsh_ai_get_daemon_binary_path 2>/dev/null)
    if [[ -n "$daemon_binary" ]] && [[ -x "$daemon_binary" ]]; then
        echo "  Binary: ✅ $daemon_binary"
    else
        echo "  Binary: ❌ Not found or not executable"
    fi
    
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        echo "  Socket: ✅ $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
        
        if _zsh_ai_is_socket_active "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"; then
            echo "  Socket Status: ✅ Active and responding"
        else
            echo "  Socket Status: ❌ Not responding"
        fi
    else
        echo "  Socket: ❌ Not found"
    fi
    
    local lock_file="${ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET%.sock}.lock"
    if [[ -f "$lock_file" ]]; then
        echo "  Lock File: ✅ $lock_file"
        
        if _zsh_ai_is_lock_stale "$lock_file"; then
            echo "  Lock Status: ❌ Stale"
        else
            echo "  Lock Status: ✅ Valid"
        fi
        
        # Show lock file contents
        local lock_content
        lock_content=$(cat "$lock_file" 2>/dev/null)
        if [[ -n "$lock_content" ]]; then
            local pid socket_path created_at last_heartbeat
            IFS='|' read -r pid socket_path created_at last_heartbeat <<< "$lock_content"
            echo "    PID: $pid"
            echo "    Created: $(date -d "@$created_at" 2>/dev/null || echo "$created_at")"
            echo "    Last Heartbeat: $(date -d "@$last_heartbeat" 2>/dev/null || echo "$last_heartbeat")"
            
            if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                echo "    Process Status: ✅ Running"
            else
                echo "    Process Status: ❌ Not running"
            fi
        fi
    else
        echo "  Lock File: ❌ Not found"
    fi
    
    echo ""
    
    # Health check
    echo "Health Check:"
    if _zsh_ai_ping_daemon >/dev/null 2>&1; then
        echo "  Daemon Ping: ✅ Responding"
    else
        echo "  Daemon Ping: ❌ Not responding"
    fi
    
    # Try to get daemon stats
    local stats_response
    stats_response=$(_zsh_ai_ipc_client "stats" 2>/dev/null)
    if [[ -n "$stats_response" ]]; then
        echo "  Stats Request: ✅ Success"
        echo "  Stats Response: $stats_response"
    else
        echo "  Stats Request: ❌ Failed"
    fi
    
    echo ""
    
    # Error status
    echo "Error Status:"
    echo "  Error Count: $_ZSH_AI_ERROR_COUNT"
    echo "  Fallback Mode: $_ZSH_AI_FALLBACK_MODE"
    echo "  Recovery Mode: $_ZSH_AI_RECOVERY_MODE"
    echo "  Last Error: $_ZSH_AI_LAST_ERROR_TYPE"
    echo "  Restart Count: $_ZSH_AI_DAEMON_RESTART_COUNT"
    echo ""
    
    # Recent errors
    if [[ ${#_ZSH_AI_ERROR_HISTORY[@]} -gt 0 ]]; then
        echo "Recent Errors (last 5):"
        local error_count=${#_ZSH_AI_ERROR_HISTORY[@]}
        local start_index=$((error_count > 5 ? error_count - 5 : 0))
        
        for ((i = start_index; i < error_count; i++)); do
            local error_entry="${_ZSH_AI_ERROR_HISTORY[$((i + 1))]}"
            local error_time="${error_entry%:*}"
            local error_type="${error_entry#*:}"
            echo "  $(date -d "@$error_time" 2>/dev/null || echo "$error_time"): $error_type"
        done
    else
        echo "Recent Errors: None"
    fi
    
    echo ""
    
    # File system status
    echo "File System:"
    local log_file="${ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET%.sock}.log"
    if [[ -f "$log_file" ]]; then
        local log_size
        log_size=$(stat -f%z "$log_file" 2>/dev/null || stat -c%s "$log_file" 2>/dev/null || echo "unknown")
        echo "  Log File: ✅ $log_file ($log_size bytes)"
    else
        echo "  Log File: ❌ Not found"
    fi
    
    # Check for other instances
    echo ""
    echo "Other Instances:"
    local other_sockets
    other_sockets=$(find /tmp -name "zsh-ai-daemon*.sock" -type s 2>/dev/null | grep -v "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" || true)
    if [[ -n "$other_sockets" ]]; then
        echo "$other_sockets" | while read -r socket; do
            if _zsh_ai_is_socket_active "$socket"; then
                echo "  ✅ Active: $socket"
            else
                echo "  ❌ Inactive: $socket"
            fi
        done
    else
        echo "  None found"
    fi
    
    echo ""
    echo "=================================="
    echo "Diagnostics complete."
}

#
# Automatic recovery function
#
zsh_ai_recover() {
    echo "🔧 Starting automatic recovery..."
    
    # Run diagnostics first
    local health_status
    health_status=$(_zsh_ai_comprehensive_health_check 2>/dev/null)
    
    if [[ "$health_status" == "HEALTHY" ]]; then
        echo "✅ System is already healthy, no recovery needed"
        return 0
    fi
    
    echo "Current status: $health_status"
    echo ""
    
    # Try recovery strategies
    local recovery_strategies=(
        "cleanup_stale_instances"
        "restart_daemon"
        "rebuild_config"
        "full_reset"
    )
    
    for strategy in "${recovery_strategies[@]}"; do
        echo "Trying recovery strategy: $strategy"
        
        case "$strategy" in
            "cleanup_stale_instances")
                zsh_ai_cleanup_stale_instances
                ;;
            "restart_daemon")
                zsh_ai_restart_daemon
                ;;
            "rebuild_config")
                _zsh_ai_recovery_rebuild_config
                ;;
            "full_reset")
                _zsh_ai_recovery_full_reset
                ;;
        esac
        
        # Check if recovery was successful
        sleep 2
        local new_health_status
        new_health_status=$(_zsh_ai_comprehensive_health_check 2>/dev/null)
        
        if [[ "$new_health_status" == "HEALTHY" ]]; then
            echo "✅ Recovery successful with strategy: $strategy"
            return 0
        fi
        
        echo "Strategy $strategy did not fully resolve issues, trying next..."
        echo ""
    done
    
    echo "❌ All recovery strategies failed"
    echo "Manual intervention may be required."
    echo "Run 'zsh_ai_daemon_diagnostics' for detailed information."
    return 1
}

#
# Show daemon instance status summary
#
zsh_ai_status() {
    echo "📊 ZSH AI Daemon Status"
    echo "======================"
    
    # Basic status
    if [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" == "true" ]]; then
        echo "AI Strategy: ✅ Enabled"
    else
        echo "AI Strategy: ❌ Disabled"
    fi
    
    # Daemon status
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        if _zsh_ai_is_socket_active "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"; then
            echo "Daemon: ✅ Running and responding"
        else
            echo "Daemon: ⚠️  Socket exists but not responding"
        fi
    else
        echo "Daemon: ❌ Not running"
    fi
    
    # Health status
    local health_status
    health_status=$(_zsh_ai_comprehensive_health_check 2>/dev/null)
    case "$health_status" in
        "HEALTHY")
            echo "Health: ✅ Healthy"
            ;;
        "UNHEALTHY")
            echo "Health: ❌ Unhealthy"
            ;;
        *)
            echo "Health: ❓ Unknown"
            ;;
    esac
    
    # Error status
    if [[ $_ZSH_AI_ERROR_COUNT -gt 0 ]]; then
        echo "Errors: ⚠️  $_ZSH_AI_ERROR_COUNT recent errors"
    else
        echo "Errors: ✅ No recent errors"
    fi
    
    # Fallback mode
    if [[ "$_ZSH_AI_FALLBACK_MODE" == "true" ]]; then
        echo "Mode: ⚠️  Fallback mode active"
    else
        echo "Mode: ✅ Normal operation"
    fi
    
    echo ""
    echo "Commands:"
    echo "  zsh_ai_recover          - Attempt automatic recovery"
    echo "  zsh_ai_restart_daemon   - Restart daemon with cleanup"
    echo "  zsh_ai_daemon_diagnostics - Show detailed diagnostics"
    echo "  zsh_ai_list_instances   - List all daemon instances"
    echo "  zsh_ai_cleanup_stale_instances - Clean up stale files"
}
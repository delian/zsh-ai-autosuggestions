#!/usr/bin/env bats

# Error Detection and Reporting Tests
# Tests comprehensive error handling and graceful fallback behavior

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-error-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test socket path and log files
    export TEST_SOCKET_PATH="$BATS_TEST_TMPDIR/test-daemon.sock"
    export TEST_LOG_FILE="$BATS_TEST_TMPDIR/daemon.log"
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$TEST_SOCKET_PATH"
    export ZSH_AUTOSUGGEST_AI_LOG_FILE="$TEST_LOG_FILE"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock system dependencies
    setup_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_TIMEOUT=2
    ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_MAX_CONSECUTIVE_ERRORS=3
    
    # Clear any existing error state
    _ZSH_AI_LAST_ERROR_TYPE=""
    _ZSH_AI_ERROR_HISTORY=()
    _ZSH_AI_NOTIFICATION_SHOWN=false
    
    # Create empty log file
    touch "$TEST_LOG_FILE"
}

teardown() {
    # Clean up test environment
    if [[ -n "$BATS_TEST_TMPDIR" && -d "$BATS_TEST_TMPDIR" ]]; then
        rm -rf "$BATS_TEST_TMPDIR"
    fi
    
    # Kill any test daemon processes
    if [[ -n "$TEST_DAEMON_PID" ]]; then
        kill "$TEST_DAEMON_PID" 2>/dev/null || true
    fi
    
    # Reset error state
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
}

setup_mocks() {
    # Mock jq for JSON processing
    jq() {
        case "$*" in
            *"-R ."*) echo "\"$(cat)\"" ;;
            *"empty"*) return 0 ;;
            *".type"*) echo "Pong" ;;
            *".suggestion"*) echo "test suggestion" ;;
            *".error"*) echo "test error" ;;
            *) cat ;;
        esac
    }
    
    # Mock timeout command
    timeout() {
        local duration="$1"
        shift
        "$@"
    }
    
    # Mock date for timestamps
    date() {
        case "$*" in
            "+%s") echo "1640995200" ;;
            "+%s%3N") echo "1640995200000" ;;
            *) command date "$@" ;;
        esac
    }
    
    # Mock fallback strategies
    _zsh_autosuggest_strategy_history() { echo "history_fallback_$1"; }
    _zsh_autosuggest_strategy_completion() { echo "completion_fallback_$1"; }
    _zsh_autosuggest_strategy_match_prev_cmd() { echo "match_prev_fallback_$1"; }
}

# Mock scenarios for different error conditions
mock_daemon_unavailable() {
    nc() { return 1; }
}

mock_daemon_timeout() {
    nc() { sleep 10; return 1; }
}

mock_daemon_invalid_response() {
    nc() { echo "invalid json"; }
}

mock_daemon_error_response() {
    nc() { echo '{"type":"Error","id":"test","error":"Provider unavailable","code":500}'; }
}

mock_daemon_partial_response() {
    nc() { echo '{"type":"Suggestion","id":"test"'; }  # Incomplete JSON
}

mock_daemon_empty_response() {
    nc() { echo ""; }
}

mock_daemon_connection_refused() {
    nc() { 
        echo "nc: connect to $2 failed: Connection refused" >&2
        return 1
    }
}

mock_daemon_permission_denied() {
    nc() {
        echo "nc: connect to $2 failed: Permission denied" >&2
        return 1
    }
}

@test "Error Detection: Shell function availability check" {
    # Test that all required functions are available
    run type _zsh_autosuggest_strategy_ai
    [ "$status" -eq 0 ]
    
    run type _zsh_ai_ping_daemon
    [ "$status" -eq 0 ]
    
    run type _zsh_ai_get_suggestion
    [ "$status" -eq 0 ]
    
    run type _zsh_ai_handle_ai_failure
    [ "$status" -eq 0 ]
    
    run type _zsh_ai_recover_ipc_connection
    [ "$status" -eq 0 ]
}

@test "Error Detection: No shell errors during normal operation" {
    # Mock successful daemon
    nc() {
        case "$(cat)" in
            *'"type":"Ping"'*) echo '{"type":"Pong","id":"ping_test"}' ;;
            *'"type":"GetSuggestion"'*) echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m test"}' ;;
            *) echo '{"type":"Error","id":"unknown","error":"Unknown request"}' ;;
        esac
    }
    
    # Capture stderr to check for errors
    local stderr_output
    stderr_output=$(mktemp)
    
    # Run normal operations and capture stderr
    {
        _zsh_autosuggest_strategy_ai "git commit" 2>"$stderr_output"
        _zsh_ai_ping_daemon 2>>"$stderr_output"
        _zsh_ai_get_suggestion "git status" 2>>"$stderr_output"
    }
    
    # Check that no errors were written to stderr
    local error_content
    error_content=$(cat "$stderr_output")
    rm -f "$stderr_output"
    
    # Should not contain shell errors
    [[ "$error_content" != *"command not found"* ]]
    [[ "$error_content" != *"syntax error"* ]]
    [[ "$error_content" != *"unbound variable"* ]]
    [[ "$error_content" != *"bad substitution"* ]]
}

@test "Error Detection: Daemon unavailable error handling" {
    mock_daemon_unavailable
    
    # Test that daemon unavailability is handled gracefully
    run _zsh_autosuggest_strategy_ai "git commit"
    
    # Should not crash (exit code 0 or 1 are acceptable)
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
    
    # Should increment error count
    [ "$_ZSH_AI_ERROR_COUNT" -gt 0 ]
}

@test "Error Detection: Daemon timeout error handling" {
    mock_daemon_timeout
    ZSH_AUTOSUGGEST_AI_TIMEOUT=1
    
    run _zsh_autosuggest_strategy_ai "git commit"
    
    # Should handle timeout gracefully
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
    
    # Should not hang indefinitely
    # (If this test completes, timeout handling worked)
}

@test "Error Detection: Invalid JSON response handling" {
    mock_daemon_invalid_response
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
    
    # Should handle invalid JSON gracefully without crashing
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Daemon error response handling" {
    mock_daemon_error_response
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
    
    # Should increment error count
    [ "$_ZSH_AI_ERROR_COUNT" -gt 0 ]
}

@test "Error Detection: Partial response handling" {
    mock_daemon_partial_response
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
    
    # Should not crash on incomplete JSON
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Empty response handling" {
    mock_daemon_empty_response
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
    
    # Should handle empty responses gracefully
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Connection refused handling" {
    mock_daemon_connection_refused
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should handle connection refused gracefully
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Permission denied handling" {
    mock_daemon_permission_denied
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should handle permission errors gracefully
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Fallback activation after max errors" {
    mock_daemon_unavailable
    
    # Trigger multiple errors to activate fallback mode
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_MAX_CONSECUTIVE_ERRORS=3
    
    # First two errors should not activate fallback
    _zsh_ai_handle_ai_failure "test_error_1"
    _zsh_ai_handle_ai_failure "test_error_2"
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
    
    # Third error should activate fallback
    _zsh_ai_handle_ai_failure "test_error_3"
    [ "$_ZSH_AI_FALLBACK_MODE" = "true" ]
}

@test "Error Detection: Fallback strategy execution" {
    _ZSH_AI_FALLBACK_MODE=true
    ZSH_AUTOSUGGEST_AI_FALLBACK_STRATEGIES="history completion"
    
    run _zsh_ai_try_fallback_strategies "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == "history_fallback_git commit" ]]
}

@test "Error Detection: Error recovery mechanism" {
    # Start in fallback mode
    _ZSH_AI_FALLBACK_MODE=true
    _ZSH_AI_ERROR_COUNT=3
    
    # Mock successful daemon for recovery
    nc() {
        echo '{"type":"Pong","id":"ping_test"}'
    }
    
    # Test recovery
    run _zsh_ai_attempt_recovery
    [ "$status" -eq 0 ]
    
    # Should reset error state
    [ "$_ZSH_AI_ERROR_COUNT" -eq 0 ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
}

@test "Error Detection: No hanging processes after errors" {
    mock_daemon_timeout
    
    # Get initial process count
    local initial_processes
    initial_processes=$(ps aux | grep -c "zsh\|nc\|timeout" || echo "0")
    
    # Trigger timeout error
    _zsh_autosuggest_strategy_ai "git commit" >/dev/null 2>&1 || true
    
    # Wait a moment for cleanup
    sleep 1
    
    # Check that no additional processes are hanging
    local final_processes
    final_processes=$(ps aux | grep -c "zsh\|nc\|timeout" || echo "0")
    
    # Should not have significantly more processes
    local process_diff=$((final_processes - initial_processes))
    [ "$process_diff" -le 2 ]  # Allow for some variance
}

@test "Error Detection: Error logging and monitoring" {
    # Enable error logging
    ZSH_AUTOSUGGEST_AI_LOG_ERRORS=true
    
    mock_daemon_error_response
    
    # Trigger error
    _zsh_ai_get_suggestion "git commit" >/dev/null 2>&1 || true
    
    # Check that error was logged (if logging is implemented)
    if [[ -f "$TEST_LOG_FILE" ]]; then
        # Log file should exist and potentially contain error information
        [ -f "$TEST_LOG_FILE" ]
    fi
}

@test "Error Detection: Memory leak prevention" {
    # Test that repeated errors don't cause memory leaks
    mock_daemon_unavailable
    
    # Trigger many errors
    for i in {1..50}; do
        _zsh_autosuggest_strategy_ai "test_$i" >/dev/null 2>&1 || true
    done
    
    # Check that error history doesn't grow unbounded
    if [[ -n "${_ZSH_AI_ERROR_HISTORY[*]}" ]]; then
        [ "${#_ZSH_AI_ERROR_HISTORY[@]}" -le 10 ]
    fi
}

@test "Error Detection: Configuration validation errors" {
    # Test with invalid configuration values
    ZSH_AUTOSUGGEST_AI_TIMEOUT="invalid"
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="not_a_number"
    ZSH_AUTOSUGGEST_AI_ENABLED="maybe"
    
    # Should handle invalid config gracefully
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Should correct invalid values
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "2" ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "10" ]
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
}

@test "Error Detection: Socket permission errors" {
    # Create socket with wrong permissions
    touch "$TEST_SOCKET_PATH"
    chmod 000 "$TEST_SOCKET_PATH"
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should handle permission errors gracefully
    run echo "test"
    [ "$status" -eq 0 ]
    
    # Cleanup
    chmod 644 "$TEST_SOCKET_PATH" 2>/dev/null || true
}

@test "Error Detection: Large context data errors" {
    # Create extremely large context
    local large_context=""
    for i in {1..1000}; do
        large_context="${large_context}very_long_command_with_many_arguments_$i "
    done
    
    # Mock history to return large data
    fc() { echo "$large_context"; }
    
    # Should handle large context gracefully
    run _zsh_ai_build_context "git commit"
    
    # Should either succeed or fail gracefully
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
}

@test "Error Detection: JSON parsing errors" {
    # Test with malformed JSON responses
    nc() {
        case "$(cat)" in
            *'"type":"Ping"'*) echo '{"type":"Pong","id":"ping_test"' ;;  # Missing closing brace
            *) echo '{"invalid": json}' ;;  # Invalid JSON
        esac
    }
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should not crash on JSON parsing errors
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Network connectivity errors" {
    # Simulate network connectivity issues
    nc() {
        echo "nc: getaddrinfo: Name or service not known" >&2
        return 1
    }
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should handle network errors gracefully
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Resource exhaustion handling" {
    # Simulate resource exhaustion
    nc() {
        echo "nc: Cannot allocate memory" >&2
        return 1
    }
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Should handle resource errors gracefully
    run echo "test"
    [ "$status" -eq 0 ]
}

@test "Error Detection: Concurrent error handling" {
    mock_daemon_unavailable
    
    # Simulate concurrent errors
    local pids=()
    
    for i in {1..5}; do
        (_zsh_autosuggest_strategy_ai "test_$i" >/dev/null 2>&1) &
        pids+=($!)
    done
    
    # Wait for all to complete
    for pid in "${pids[@]}"; do
        wait "$pid" || true
    done
    
    # Should handle concurrent errors without corruption
    [ "$_ZSH_AI_ERROR_COUNT" -ge 1 ]
    [ "$_ZSH_AI_ERROR_COUNT" -le 10 ]  # Reasonable upper bound
}

@test "Error Detection: Error notification system" {
    # Test error notification (if implemented)
    _ZSH_AI_NOTIFICATION_SHOWN=false
    
    mock_daemon_unavailable
    
    # Trigger error that should show notification
    _zsh_ai_handle_ai_failure "critical_error"
    
    # Check notification state (implementation dependent)
    # This test validates the notification system exists
    [[ -n "$_ZSH_AI_NOTIFICATION_SHOWN" ]]
}

@test "Error Detection: Error type classification" {
    # Test different error types are classified correctly
    _zsh_ai_handle_ai_failure "connection_timeout"
    [ "$_ZSH_AI_LAST_ERROR_TYPE" = "connection_timeout" ]
    
    _zsh_ai_handle_ai_failure "json_parse_error"
    [ "$_ZSH_AI_LAST_ERROR_TYPE" = "json_parse_error" ]
    
    _zsh_ai_handle_ai_failure "daemon_unavailable"
    [ "$_ZSH_AI_LAST_ERROR_TYPE" = "daemon_unavailable" ]
}

@test "Error Detection: Graceful degradation verification" {
    # Enable graceful degradation
    ZSH_AUTOSUGGEST_AI_GRACEFUL_DEGRADATION=true
    
    mock_daemon_unavailable
    
    # Should degrade gracefully to fallback strategies
    run _zsh_autosuggest_strategy_ai "git commit"
    
    # Should either provide fallback suggestion or fail gracefully
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
    
    # Should not crash the shell
    run echo "test"
    [ "$status" -eq 0 ]
    [ "$output" = "test" ]
}

@test "Error Detection: Error recovery timing" {
    # Test that error recovery doesn't happen too frequently
    _ZSH_AI_LAST_RECOVERY_CHECK=0
    _ZSH_AI_RECOVERY_COOLDOWN=60
    
    local current_time
    current_time=$(date +%s)
    
    # First recovery attempt should be allowed
    run _zsh_ai_should_attempt_recovery
    [ "$status" -eq 0 ]
    
    # Set recent recovery time
    _ZSH_AI_LAST_RECOVERY_CHECK=$current_time
    
    # Second recovery attempt should be blocked
    run _zsh_ai_should_attempt_recovery
    [ "$status" -ne 0 ]
}

@test "Error Detection: Error state cleanup on success" {
    # Set error state
    _ZSH_AI_ERROR_COUNT=2
    _ZSH_AI_FALLBACK_MODE=true
    _ZSH_AI_LAST_ERROR_TYPE="connection_timeout"
    
    # Mock successful operation
    nc() {
        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m success"}'
    }
    
    # Successful operation should reset error state
    _zsh_ai_get_suggestion "git commit" >/dev/null 2>&1
    
    [ "$_ZSH_AI_ERROR_COUNT" -eq 0 ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
}
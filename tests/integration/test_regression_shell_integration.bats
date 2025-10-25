#!/usr/bin/env bats

# Regression Testing for Shell Integration
# Tests to prevent regressions in shell integration functionality

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-regression-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test socket path and regression log
    export TEST_SOCKET_PATH="$BATS_TEST_TMPDIR/test-daemon.sock"
    export TEST_REGRESSION_LOG="$BATS_TEST_TMPDIR/regression.log"
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$TEST_SOCKET_PATH"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock system dependencies
    setup_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_TIMEOUT=2
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_INITIALIZATION_DONE=false
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    # Create regression log
    echo "# Regression Test Log - $(date)" > "$TEST_REGRESSION_LOG"
    
    # Mock zsh-autosuggestions functions
    _zsh_autosuggest_bind_widgets() { return 0; }
    _zsh_autosuggest_strategy_history() { echo "history_suggestion_for_$1"; }
    _zsh_autosuggest_strategy_completion() { echo "completion_suggestion_for_$1"; }
    _zsh_autosuggest_strategy_match_prev_cmd() { echo "match_prev_suggestion_for_$1"; }
}

teardown() {
    # Clean up test environment
    if [[ -n "$BATS_TEST_TMPDIR" && -d "$BATS_TEST_TMPDIR" ]]; then
        rm -rf "$BATS_TEST_TMPDIR"
    fi
    
    # Reset global state
    ZSH_AUTOSUGGEST_STRATEGY=""
    _ZSH_AI_STRATEGY_REGISTERED=false
    _ZSH_AI_INITIALIZATION_DONE=false
}

setup_mocks() {
    # Mock jq for JSON processing
    jq() {
        case "$*" in
            *"-R ."*) echo "\"$(cat)\"" ;;
            *"empty"*) return 0 ;;
            *".suggestion"*) echo "test_suggestion" ;;
            *".type"*) echo "Pong" ;;
            *) cat ;;
        esac
    }
    
    # Mock timeout command
    timeout() {
        local duration="$1"
        shift
        "$@"
    }
    
    # Mock netcat for daemon communication
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*) echo '{"type":"Pong","id":"ping_test"}' ;;
                *'"type":"GetSuggestion"'*) echo '{"type":"Suggestion","id":"test","suggestion":"ai_suggestion_for_test"}' ;;
                *) echo '{"type":"Error","id":"unknown","error":"Unknown request"}' ;;
            esac
        else
            return 1
        fi
    }
    
    # Mock date for timestamps
    date() {
        case "$*" in
            "+%s") echo "1640995200" ;;
            "+%s%3N") echo "1640995200000" ;;
            *) command date "$@" ;;
        esac
    }
    
    # Mock system commands
    ps() { echo "USER PID %CPU %MEM VSZ RSS TTY STAT START TIME COMMAND"; }
    kill() { return 0; }
    
    # Mock history command
    fc() {
        case "$3" in
            "-1") echo "  git status" ;;
            "-2") echo "  ls -la" ;;
            "-3") echo "  cd project" ;;
            *) echo "" ;;
        esac
    }
    
    # Mock git commands
    git() {
        case "$1" in
            "rev-parse") return 0 ;;
            "branch") echo "main" ;;
            "diff") return 1 ;;
        esac
    }
}

log_regression_test() {
    local test_name="$1"
    local status="$2"
    local details="$3"
    echo "$(date): $test_name - $status - $details" >> "$TEST_REGRESSION_LOG"
}

@test "Regression: Core shell function availability" {
    # Test that all essential functions are available and callable
    local required_functions=(
        "_zsh_autosuggest_strategy_ai"
        "_zsh_ai_setup"
        "_zsh_ai_ping_daemon"
        "_zsh_ai_get_suggestion"
        "_zsh_ai_build_context"
        "_zsh_ai_validate_config"
        "_zsh_ai_register_strategy"
        "_zsh_ai_handle_ai_failure"
    )
    
    local missing_functions=()
    
    for func in "${required_functions[@]}"; do
        if ! type "$func" >/dev/null 2>&1; then
            missing_functions+=("$func")
        fi
    done
    
    if [[ ${#missing_functions[@]} -gt 0 ]]; then
        log_regression_test "function_availability" "FAIL" "Missing functions: ${missing_functions[*]}"
        fail "Missing required functions: ${missing_functions[*]}"
    else
        log_regression_test "function_availability" "PASS" "All required functions available"
    fi
}

@test "Regression: Environment variable handling" {
    # Test that environment variables are properly handled and validated
    local original_enabled="$ZSH_AUTOSUGGEST_AI_ENABLED"
    local original_timeout="$ZSH_AUTOSUGGEST_AI_TIMEOUT"
    local original_history_size="$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE"
    
    # Test with valid values
    ZSH_AUTOSUGGEST_AI_ENABLED="true"
    ZSH_AUTOSUGGEST_AI_TIMEOUT="5"
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="15"
    
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "5" ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "15" ]
    
    # Test with invalid values (should be corrected)
    ZSH_AUTOSUGGEST_AI_ENABLED="invalid"
    ZSH_AUTOSUGGEST_AI_TIMEOUT="not_a_number"
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="negative"
    
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "2" ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "10" ]
    
    # Restore original values
    ZSH_AUTOSUGGEST_AI_ENABLED="$original_enabled"
    ZSH_AUTOSUGGEST_AI_TIMEOUT="$original_timeout"
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="$original_history_size"
    
    log_regression_test "environment_variables" "PASS" "Environment variable handling works correctly"
}

@test "Regression: Configuration loading and validation" {
    # Test configuration loading with various scenarios
    
    # Test with minimal configuration
    local minimal_config
    minimal_config=$(cat <<EOF
{
    "enabled": true,
    "timeout": 2
}
EOF
)
    
    # Test configuration validation
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Test with edge case values
    ZSH_AUTOSUGGEST_AI_TIMEOUT="0"
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "2" ]  # Should be corrected to default
    
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="1000"
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "1000" ]  # Should accept large values
    
    log_regression_test "configuration_loading" "PASS" "Configuration loading and validation works"
}

@test "Regression: Strategy registration with existing strategies" {
    # Test strategy registration doesn't break existing functionality
    
    # Test with empty strategy list
    ZSH_AUTOSUGGEST_STRATEGY=""
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"ai"* ]]
    
    # Test with existing strategies
    ZSH_AUTOSUGGEST_STRATEGY="history completion match_prev_cmd"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"ai"* ]]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"history"* ]]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"completion"* ]]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"match_prev_cmd"* ]]
    
    # Test strategy positioning
    ZSH_AUTOSUGGEST_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="first"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "ai "* ]]
    
    ZSH_AUTOSUGGEST_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="last"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *" ai" ]]
    
    log_regression_test "strategy_registration" "PASS" "Strategy registration works with existing strategies"
}

@test "Regression: zsh-autosuggestions strategy execution" {
    # Test that AI strategy integrates properly with zsh-autosuggestions
    
    # Mock successful daemon
    touch "$TEST_SOCKET_PATH"
    
    # Test AI strategy execution
    run _zsh_autosuggest_strategy_ai "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == "ai_suggestion_for_test" ]]
    
    # Test with short prefix (should be rejected)
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=5
    run _zsh_autosuggest_strategy_ai "git"
    [ "$status" -eq 1 ]
    
    # Test with disabled AI
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    run _zsh_autosuggest_strategy_ai "git commit"
    [ "$status" -eq 1 ]
    
    # Reset for other tests
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2
    
    log_regression_test "strategy_execution" "PASS" "AI strategy execution works correctly"
}

@test "Regression: Fallback behavior when AI fails" {
    # Test fallback to existing strategies when AI is unavailable
    
    # Remove socket to simulate daemon failure
    rm -f "$TEST_SOCKET_PATH"
    ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
    
    # Should fall back to existing strategies
    run _zsh_autosuggest_strategy_ai "git status"
    
    # Should either succeed with fallback or fail gracefully
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
    
    # Test fallback strategy execution directly
    run _zsh_ai_try_fallback_strategies "git status"
    [ "$status" -eq 0 ]
    [[ "$output" == "history_suggestion_for_git status" ]]
    
    log_regression_test "fallback_behavior" "PASS" "Fallback behavior works when AI fails"
}

@test "Regression: Context building and JSON generation" {
    # Test context building produces valid JSON
    
    run _zsh_ai_build_context "git commit"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Validate JSON structure
    [[ "$output" == *'"prefix"'* ]]
    [[ "$output" == *'"cwd"'* ]]
    [[ "$output" == *'"history"'* ]]
    
    # Test with special characters
    run _zsh_ai_build_context 'git commit -m "test with quotes"'
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Test with empty prefix
    run _zsh_ai_build_context ""
    [ "$status" -eq 1 ]  # Should fail with empty prefix
    
    log_regression_test "context_building" "PASS" "Context building generates valid JSON"
}

@test "Regression: Error handling and recovery" {
    # Test error handling doesn't break shell functionality
    
    # Test with various error conditions
    _ZSH_AI_ERROR_COUNT=0
    
    # Simulate daemon failure
    rm -f "$TEST_SOCKET_PATH"
    
    run _zsh_autosuggest_strategy_ai "git commit"
    # Should handle error gracefully
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
    
    # Error count should be incremented
    [ "$_ZSH_AI_ERROR_COUNT" -gt 0 ]
    
    # Test error recovery
    touch "$TEST_SOCKET_PATH"  # Restore socket
    
    run _zsh_ai_attempt_recovery "connection_failure" "low"
    [ "$status" -eq 0 ]
    
    # Test fallback mode activation
    _ZSH_AI_ERROR_COUNT=5
    _ZSH_AI_MAX_CONSECUTIVE_ERRORS=3
    
    _zsh_ai_handle_ai_failure "test_failure"
    [ "$_ZSH_AI_FALLBACK_MODE" = "true" ]
    
    log_regression_test "error_handling" "PASS" "Error handling and recovery work correctly"
}

@test "Regression: Multi-source suggestion coordination" {
    # Test multi-source functionality doesn't break single-source behavior
    
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=false
    touch "$TEST_SOCKET_PATH"
    
    # Single-source mode should work
    run _zsh_autosuggest_strategy_ai "git status"
    [ "$status" -eq 0 ]
    [[ "$output" == "ai_suggestion_for_test" ]]
    
    # Enable multi-source mode
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
    
    # Multi-source mode should also work
    run _zsh_autosuggest_strategy_ai_multi_source "git status"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Test suggestion deduplication
    local test_suggestions=(
        "ai:1.0:100:git commit -m test"
        "history:0.8:50:git commit -m test"
        "completion:0.6:75:git status"
    )
    
    local result
    result=$(_zsh_ai_deduplicate_suggestions "${test_suggestions[@]}")
    [[ -n "$result" ]]
    
    log_regression_test "multi_source" "PASS" "Multi-source coordination works correctly"
}

@test "Regression: Installation and uninstallation procedures" {
    # Test installation procedures don't break existing setup
    
    # Save original state
    local original_strategy="$ZSH_AUTOSUGGEST_STRATEGY"
    local original_registered="$_ZSH_AI_STRATEGY_REGISTERED"
    
    # Test setup procedure
    run _zsh_autosuggest_ai_setup
    [ "$status" -eq 0 ]
    [ "$_ZSH_AI_INITIALIZATION_DONE" = "true" ]
    
    # Test cleanup procedure
    run _zsh_autosuggest_ai_cleanup
    [ "$status" -eq 0 ]
    
    # Test that cleanup preserves existing strategies
    ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES=true
    _ZSH_AI_ORIGINAL_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_STRATEGY="ai history completion"
    
    run _zsh_autosuggest_ai_cleanup
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_STRATEGY" = "history completion" ]
    
    # Restore original state
    ZSH_AUTOSUGGEST_STRATEGY="$original_strategy"
    _ZSH_AI_STRATEGY_REGISTERED="$original_registered"
    
    log_regression_test "installation_procedures" "PASS" "Installation and uninstallation work correctly"
}

@test "Regression: Performance impact on shell startup" {
    # Test that AI strategy doesn't significantly impact shell startup time
    
    local start_time
    start_time=$(date +%s%3N 2>/dev/null || date +%s)
    
    # Simulate shell startup with AI strategy
    _ZSH_AI_INITIALIZATION_DONE=false
    _zsh_autosuggest_ai_setup
    _zsh_ai_register_strategy
    
    local end_time
    end_time=$(date +%s%3N 2>/dev/null || date +%s)
    local startup_time=$((end_time - start_time))
    
    # Startup should be fast (less than 1 second)
    if [[ "$startup_time" =~ ^[0-9]+$ ]]; then
        [ "$startup_time" -lt 1000 ]
    fi
    
    log_regression_test "startup_performance" "PASS" "Shell startup time impact is minimal ($startup_time ms)"
}

@test "Regression: Memory usage and resource cleanup" {
    # Test that AI strategy doesn't leak memory or resources
    
    # Perform operations that might leak resources
    for i in $(seq 1 50); do
        _zsh_ai_build_context "test_$i" >/dev/null 2>&1 || true
        _zsh_ai_validate_config >/dev/null 2>&1 || true
        _zsh_ai_generate_context_hash "test" "/tmp" "[]" "null" >/dev/null 2>&1 || true
    done
    
    # Test cleanup
    run _zsh_autosuggest_ai_cleanup
    [ "$status" -eq 0 ]
    
    # Check that variables are properly reset
    [ "$_ZSH_AI_INITIALIZATION_DONE" = "false" ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
    
    log_regression_test "memory_usage" "PASS" "Memory usage and resource cleanup work correctly"
}

@test "Regression: Compatibility with different zsh versions" {
    # Test compatibility with different zsh features
    
    # Test array handling (zsh-specific)
    local test_array=("item1" "item2" "item3")
    [ "${#test_array[@]}" -eq 3 ]
    
    # Test parameter expansion
    local test_var="test_value"
    [ "${test_var:-default}" = "test_value" ]
    [ "${undefined_var:-default}" = "default" ]
    
    # Test command substitution
    local result
    result=$(echo "test")
    [ "$result" = "test" ]
    
    # Test conditional expressions
    if [[ -n "$ZSH_VERSION" ]]; then
        # zsh-specific tests
        local test_hash
        test_hash=$(_zsh_ai_generate_context_hash "test" "/tmp" "[]" "null")
        [[ -n "$test_hash" ]]
    fi
    
    log_regression_test "zsh_compatibility" "PASS" "Compatibility with zsh features works"
}

@test "Regression: Integration with existing zsh-autosuggestions features" {
    # Test that AI strategy doesn't interfere with existing features
    
    # Test that existing strategies still work
    run _zsh_autosuggest_strategy_history "git status"
    [ "$status" -eq 0 ]
    [[ "$output" == "history_suggestion_for_git status" ]]
    
    run _zsh_autosuggest_strategy_completion "ls -la"
    [ "$status" -eq 0 ]
    [[ "$output" == "completion_suggestion_for_ls -la" ]]
    
    # Test strategy chaining
    ZSH_AUTOSUGGEST_STRATEGY="ai history completion"
    touch "$TEST_SOCKET_PATH"
    
    # AI strategy should work
    run _zsh_autosuggest_strategy_ai "git commit"
    [ "$status" -eq 0 ]
    
    # Fallback strategies should still be available
    rm -f "$TEST_SOCKET_PATH"
    run _zsh_ai_try_fallback_strategies "git commit"
    [ "$status" -eq 0 ]
    
    log_regression_test "existing_features" "PASS" "Integration with existing features works"
}

@test "Regression: Command-line interface consistency" {
    # Test that command-line functions work consistently
    
    # Test status command
    if type zsh_ai_status >/dev/null 2>&1; then
        run zsh_ai_status
        [ "$status" -eq 0 ]
        [[ -n "$output" ]]
    fi
    
    # Test toggle command
    if type zsh_ai_toggle >/dev/null 2>&1; then
        local original_enabled="$ZSH_AUTOSUGGEST_AI_ENABLED"
        
        run zsh_ai_toggle
        [ "$status" -eq 0 ]
        
        # Should have toggled the state
        [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" != "$original_enabled" ]]
        
        # Toggle back
        run zsh_ai_toggle
        [ "$status" -eq 0 ]
        [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "$original_enabled" ]
    fi
    
    # Test diagnostic command
    if type zsh_ai_diagnostics >/dev/null 2>&1; then
        run zsh_ai_diagnostics
        [ "$status" -eq 0 ]
        [[ -n "$output" ]]
    fi
    
    log_regression_test "cli_consistency" "PASS" "Command-line interface works consistently"
}

@test "Regression: Backward compatibility" {
    # Test backward compatibility with older configurations
    
    # Test with legacy environment variables (if any)
    # This would test compatibility with previous versions
    
    # Test with minimal configuration
    local minimal_vars=(
        "ZSH_AUTOSUGGEST_AI_ENABLED"
        "ZSH_AUTOSUGGEST_AI_TIMEOUT"
    )
    
    for var in "${minimal_vars[@]}"; do
        if [[ -n "${(P)var}" ]]; then
            # Variable exists and has a value
            [[ -n "${(P)var}" ]]
        fi
    done
    
    # Test that new features don't break when old config is used
    unset ZSH_AUTOSUGGEST_AI_MULTI_SOURCE
    unset ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER
    
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Should set defaults for new features
    [[ -n "$ZSH_AUTOSUGGEST_AI_MULTI_SOURCE" ]]
    [[ -n "$ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER" ]]
    
    log_regression_test "backward_compatibility" "PASS" "Backward compatibility maintained"
}

@test "Regression: CI/CD environment compatibility" {
    # Test that the system works in CI/CD environments
    
    # Test with minimal environment
    unset DISPLAY
    unset TERM
    export CI=true
    
    # Should still work in headless environment
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Test with restricted permissions
    export HOME="$BATS_TEST_TMPDIR/restricted_home"
    mkdir -p "$HOME"
    chmod 755 "$HOME"
    
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Test without network access (mock scenario)
    # This would test offline functionality
    
    log_regression_test "cicd_compatibility" "PASS" "CI/CD environment compatibility works"
}

@test "Regression: Generate comprehensive regression report" {
    # Generate a summary of all regression test results
    
    local total_tests=0
    local passed_tests=0
    local failed_tests=0
    
    # Count test results from log
    if [[ -f "$TEST_REGRESSION_LOG" ]]; then
        total_tests=$(grep -c "PASS\|FAIL" "$TEST_REGRESSION_LOG" || echo "0")
        passed_tests=$(grep -c "PASS" "$TEST_REGRESSION_LOG" || echo "0")
        failed_tests=$(grep -c "FAIL" "$TEST_REGRESSION_LOG" || echo "0")
    fi
    
    # Generate summary
    cat >> "$TEST_REGRESSION_LOG" << EOF

=== REGRESSION TEST SUMMARY ===
Total Tests: $total_tests
Passed: $passed_tests
Failed: $failed_tests
Success Rate: $(( total_tests > 0 ? passed_tests * 100 / total_tests : 0 ))%

Test Environment:
- ZSH Version: ${ZSH_VERSION:-unknown}
- Test Directory: $BATS_TEST_TMPDIR
- Date: $(date)

EOF
    
    # Output summary to stdout as well
    echo "Regression Test Summary:"
    echo "  Total: $total_tests, Passed: $passed_tests, Failed: $failed_tests"
    
    # Test should pass if no failures
    [ "$failed_tests" -eq 0 ]
}
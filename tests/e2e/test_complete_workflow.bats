#!/usr/bin/env bats

# End-to-end tests for the complete AI suggestion workflow
# Tests the integration between shell script and daemon components

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-e2e-$$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test configuration
    export TEST_CONFIG_FILE="$BATS_TEST_TMPDIR/test-config.toml"
    cat > "$TEST_CONFIG_FILE" << EOF
[openai]
api_key = "test-key-12345"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.7

[cache]
max_size_mb = 10
ttl_seconds = 3600

[ipc]
socket_path = "$BATS_TEST_TMPDIR/test-daemon.sock"

[privacy]
share_history = true
share_env = false
sanitize_commands = true
exclude_patterns = ["*password*", "*secret*"]
EOF

    # Set test socket path
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$BATS_TEST_TMPDIR/test-daemon.sock"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock external dependencies
    setup_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_INITIALIZATION_DONE=false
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
}

setup_mocks() {
    # Mock zsh-autosuggestions functions
    _zsh_autosuggest_bind_widgets() { return 0; }
    _zsh_autosuggest_strategy_history() { echo "git status"; }
    _zsh_autosuggest_strategy_completion() { echo "git commit"; }
    _zsh_autosuggest_strategy_match_prev_cmd() { echo "git add ."; }
    
    # Mock system commands
    jq() {
        case "$*" in
            *"-R ."*) echo "\"$(cat)\"" ;;
            *"empty"*) return 0 ;;
            *) 
                # Simple JSON parsing for tests
                input=$(cat)
                if [[ "$input" == *'"suggestion"'* ]]; then
                    echo "$input" | sed 's/.*"suggestion": *"\([^"]*\)".*/\1/'
                else
                    echo "$input"
                fi
                ;;
        esac
    }
    
    # Mock netcat for IPC communication
    nc() {
        if [[ "$1" == "-U" && "$2" == "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
            # Simulate daemon responses based on input
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test"}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''AI suggestion'\''","confidence":0.8,"cached":false}'
                    ;;
                *'"type":"GetStats"'*)
                    echo '{"type":"Stats","id":"stats","cache_size":5,"cache_hits":10,"cache_misses":3,"api_requests":8}'
                    ;;
                *)
                    echo '{"type":"Error","id":"unknown","message":"Unknown request"}'
                    return 1
                    ;;
            esac
        else
            return 1
        fi
    }
    
    # Mock timeout command
    timeout() {
        local duration="$1"
        shift
        "$@"
    }
    
    # Mock daemon binary
    zsh-ai-daemon() {
        # Create mock socket file
        touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
        # Simulate daemon running in background
        sleep 3600 &
        TEST_DAEMON_PID=$!
        return 0
    }
    
    # Mock git commands for context building
    git() {
        case "$1" in
            "rev-parse")
                [[ "$2" == "--git-dir" ]] && return 0
                ;;
            "branch")
                [[ "$2" == "--show-current" ]] && echo "main"
                ;;
            "diff")
                if [[ "$2" == "--quiet" ]]; then
                    return 1  # Has changes
                elif [[ "$2" == "--cached" && "$3" == "--quiet" ]]; then
                    return 0  # No staged changes
                fi
                ;;
        esac
    }
    
    # Mock history command
    fc() {
        case "$*" in
            *"-ln -1 -1"*) echo "  git status" ;;
            *"-ln -2 -2"*) echo "  ls -la" ;;
            *"-ln -3 -3"*) echo "  cd project" ;;
            *) echo "" ;;
        esac
    }
    
    # Mock hash commands
    sha256sum() { echo "abc123def456 -"; }
    shasum() { echo "abc123def456 -"; }
    md5sum() { echo "abc123def456 -"; }
    cksum() { echo "123456 10 -"; }
    
    # Mock date command for timestamps
    date() {
        case "$*" in
            "+%s") echo "1640995200" ;;
            "+%s%3N") echo "1640995200000" ;;
            *) command date "$@" ;;
        esac
    }
}

@test "Complete workflow: AI strategy initialization" {
    run _zsh_autosuggest_ai_setup
    [ "$status" -eq 0 ]
    [ "$_ZSH_AI_INITIALIZATION_DONE" = "true" ]
}

@test "Complete workflow: Strategy registration with existing strategies" {
    ZSH_AUTOSUGGEST_STRATEGY="history completion"
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"ai"* ]]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"history"* ]]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"completion"* ]]
}

@test "Complete workflow: Daemon connectivity check" {
    # Start mock daemon
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    run _zsh_ai_ping_daemon
    [ "$status" -eq 0 ]
}

@test "Complete workflow: Context collection and validation" {
    # Set up test environment
    export PWD="/home/testuser/project"
    export USER="testuser"
    
    run _zsh_ai_build_context "git commit"
    [ "$status" -eq 0 ]
    
    # Validate context contains expected elements
    [[ "$output" == *'"prefix"'* ]]
    [[ "$output" == *'"cwd"'* ]]
    [[ "$output" == *'"history"'* ]]
    [[ "$output" == *'"git_status"'* ]]
    
    # Validate context safety
    run _zsh_ai_validate_context_safety "$output"
    [ "$status" -eq 0 ]
}

@test "Complete workflow: AI suggestion request and response" {
    # Ensure daemon socket exists
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == "git commit -m 'AI suggestion'" ]]
}

@test "Complete workflow: Full AI strategy execution" {
    # Set up complete environment
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2
    
    run _zsh_autosuggest_strategy_ai "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == "git commit -m 'AI suggestion'" ]]
}

@test "Complete workflow: Fallback to existing strategies on AI failure" {
    # Simulate AI failure by removing socket
    rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
    
    run _zsh_autosuggest_strategy_ai "git"
    [ "$status" -eq 0 ]
    # Should get fallback suggestion
    [[ "$output" == "git status" ]]
}

@test "Complete workflow: Multi-source suggestion coordination" {
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    run _zsh_autosuggest_strategy_ai_multi_source "git"
    [ "$status" -eq 0 ]
    # Should get AI suggestion (highest priority)
    [[ "$output" == "git commit -m 'AI suggestion'" ]]
}

@test "Complete workflow: Cache key generation consistency" {
    # Test that same context generates same cache key
    key1=$(_zsh_ai_generate_context_hash "git commit" "/home/user" '["git status"]' '{"branch":"main"}')
    key2=$(_zsh_ai_generate_context_hash "git commit" "/home/user" '["git status"]' '{"branch":"main"}')
    
    [ "$key1" = "$key2" ]
}

@test "Complete workflow: Privacy filtering in context" {
    ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true
    
    # Test command with sensitive information
    result=$(_zsh_ai_sanitize_command "mysql -p secret123 --host=db.example.com")
    
    [[ "$result" != *"secret123"* ]]
    [[ "$result" == *"***"* ]]
}

@test "Complete workflow: Error handling and recovery" {
    # Simulate daemon failure
    rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    _ZSH_AI_ERROR_COUNT=0
    
    # First failure should increment error count
    run _zsh_autosuggest_strategy_ai "git"
    [ "$_ZSH_AI_ERROR_COUNT" -gt 0 ]
    
    # After max errors, should enter fallback mode
    _ZSH_AI_ERROR_COUNT=3
    _zsh_ai_handle_ai_failure "test_failure"
    [ "$_ZSH_AI_FALLBACK_MODE" = "true" ]
}

@test "Complete workflow: Performance metrics tracking" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Execute multiple requests to generate metrics
    _zsh_ai_get_suggestion "git status" >/dev/null 2>&1
    _zsh_ai_get_suggestion "git commit" >/dev/null 2>&1
    
    # Check that performance data is being tracked
    run _zsh_ai_get_multi_source_stats
    [ "$status" -eq 0 ]
    [[ "$output" == *"Multi-Source Statistics"* ]]
}

@test "Complete workflow: Configuration validation and defaults" {
    # Test with invalid configuration values
    ZSH_AUTOSUGGEST_AI_TIMEOUT="invalid"
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="not_a_number"
    ZSH_AUTOSUGGEST_AI_ENABLED="maybe"
    
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    
    # Should have been corrected to defaults
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "2" ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "10" ]
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
}

@test "Complete workflow: Strategy priority configuration" {
    # Test different priority configurations
    ZSH_AUTOSUGGEST_STRATEGY="history completion match_prev_cmd"
    
    # Test first position
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="first"
    _ZSH_AI_STRATEGY_REGISTERED=false
    _zsh_ai_register_strategy
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "ai "* ]]
    
    # Test last position
    ZSH_AUTOSUGGEST_STRATEGY="history completion match_prev_cmd"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="last"
    _ZSH_AI_STRATEGY_REGISTERED=false
    _zsh_ai_register_strategy
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *" ai" ]]
}

@test "Complete workflow: Cleanup and resource management" {
    # Set up resources
    _ZSH_AI_DAEMON_PID="12345"
    _ZSH_AI_ORIGINAL_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_AI_PRESERVE_EXISTING_STRATEGIES=true
    
    run _zsh_autosuggest_ai_cleanup
    [ "$status" -eq 0 ]
    
    # Check that resources were cleaned up
    [ "$_ZSH_AI_DAEMON_PID" = "" ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
    [ "$ZSH_AUTOSUGGEST_STRATEGY" = "history completion" ]
}

@test "Complete workflow: Integration with git repository context" {
    # Simulate being in a git repository
    export PWD="/home/user/project"
    
    # Build context should include git information
    run _zsh_ai_build_context "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *'"git_status"'* ]]
    [[ "$output" == *'"branch"'* ]]
    [[ "$output" == *'"main"'* ]]
}

@test "Complete workflow: Suggestion deduplication across sources" {
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
    ZSH_AUTOSUGGEST_AI_DEDUPLICATE=true
    
    # Mock sources that return similar suggestions
    _zsh_autosuggest_strategy_history() { echo "git commit -m 'message'"; }
    _zsh_autosuggest_strategy_completion() { echo "git commit -m 'message'"; }
    
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    run _zsh_autosuggest_strategy_ai_multi_source "git commit"
    [ "$status" -eq 0 ]
    # Should get deduplicated result
    [[ "$output" != "" ]]
}

@test "Complete workflow: Dynamic strategy enable/disable" {
    # Test enabling AI strategy
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    _zsh_ai_enable_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
    
    # Test disabling AI strategy
    _zsh_ai_disable_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "false" ]
    [ "$_ZSH_AI_FALLBACK_MODE" = "true" ]
}

@test "Complete workflow: Comprehensive status reporting" {
    # Set up various state
    _ZSH_AI_STRATEGY_REGISTERED=true
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=1
    ZSH_AUTOSUGGEST_STRATEGY="ai history completion"
    
    run _zsh_ai_get_strategy_status
    [ "$status" -eq 0 ]
    
    # Verify all status information is included
    [[ "$output" == *"Enabled: true"* ]]
    [[ "$output" == *"Registered: true"* ]]
    [[ "$output" == *"Fallback Mode: false"* ]]
    [[ "$output" == *"Error Count: 1"* ]]
    [[ "$output" == *"Current Strategy List: ai history completion"* ]]
}
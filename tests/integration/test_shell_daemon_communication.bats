#!/usr/bin/env bats

# Shell-Daemon IPC Communication Tests
# Tests the communication layer between shell script and Rust daemon

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-ipc-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test socket path
    export TEST_SOCKET_PATH="$BATS_TEST_TMPDIR/test-daemon.sock"
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$TEST_SOCKET_PATH"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock system dependencies
    setup_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_TIMEOUT=2
    _ZSH_AI_FALLBACK_MODE=false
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
    # Mock jq for JSON processing
    jq() {
        case "$*" in
            *"-R ."*) 
                # Quote input for JSON string
                echo "\"$(cat)\""
                ;;
            *"empty"*) 
                return 0
                ;;
            *".type"*)
                # Extract type field
                input=$(cat)
                if [[ "$input" == *'"type":"'* ]]; then
                    echo "$input" | sed 's/.*"type": *"\([^"]*\)".*/\1/'
                else
                    echo "null"
                fi
                ;;
            *".suggestion"*)
                # Extract suggestion field
                input=$(cat)
                if [[ "$input" == *'"suggestion":"'* ]]; then
                    echo "$input" | sed 's/.*"suggestion": *"\([^"]*\)".*/\1/'
                else
                    echo "null"
                fi
                ;;
            *".id"*)
                # Extract id field
                input=$(cat)
                if [[ "$input" == *'"id":"'* ]]; then
                    echo "$input" | sed 's/.*"id": *"\([^"]*\)".*/\1/'
                else
                    echo "null"
                fi
                ;;
            *".error"*)
                # Extract error field
                input=$(cat)
                if [[ "$input" == *'"error":"'* ]]; then
                    echo "$input" | sed 's/.*"error": *"\([^"]*\)".*/\1/'
                else
                    echo "null"
                fi
                ;;
            *) 
                # Default: return input as-is
                cat
                ;;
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
    
    # Mock uuidgen for request IDs
    uuidgen() {
        echo "test-uuid-$(date +%s)"
    }
}

# Mock netcat with different response scenarios
mock_nc_success() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test","timestamp":1640995200}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''AI suggestion'\''","confidence":0.8,"cached":false,"provider":"openai"}'
                    ;;
                *'"type":"GetStats"'*)
                    echo '{"type":"Stats","id":"stats","cache_size":5,"cache_hits":10,"cache_misses":3,"api_requests":8}'
                    ;;
                *'"type":"ListProviders"'*)
                    echo '{"type":"ProviderList","id":"providers","providers":["openai","ollama","anthropic","gemini"],"primary":"openai"}'
                    ;;
                *'"type":"CheckProviderHealth"'*)
                    echo '{"type":"ProviderHealth","id":"health","provider":"openai","status":"healthy","latency_ms":150}'
                    ;;
                *'"type":"SwitchProvider"'*)
                    echo '{"type":"ProviderSwitched","id":"switch","provider":"ollama","success":true}'
                    ;;
                *)
                    echo '{"type":"Error","id":"unknown","error":"Unknown request type"}'
                    return 1
                    ;;
            esac
        else
            return 1
        fi
    }
}

mock_nc_timeout() {
    nc() {
        # Simulate timeout by sleeping longer than expected
        sleep 5
        return 1
    }
}

mock_nc_connection_refused() {
    nc() {
        return 1
    }
}

mock_nc_invalid_json() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            echo "invalid json response"
        else
            return 1
        fi
    }
}

mock_nc_partial_response() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            echo '{"type":"Suggestion","id":"test"'
            # Incomplete JSON
        else
            return 1
        fi
    }
}

@test "IPC: Basic daemon ping-pong communication" {
    mock_nc_success
    
    run _zsh_ai_ping_daemon
    [ "$status" -eq 0 ]
}

@test "IPC: Request message format validation" {
    mock_nc_success
    
    # Test GetSuggestion request format
    local request=$(_zsh_ai_build_suggestion_request "git commit" "test-context")
    
    # Validate JSON structure
    [[ "$request" == *'"type":"GetSuggestion"'* ]]
    [[ "$request" == *'"id":'* ]]
    [[ "$request" == *'"prefix":"git commit"'* ]]
    [[ "$request" == *'"context":'* ]]
    [[ "$request" == *'"timestamp":'* ]]
}

@test "IPC: Response message format validation" {
    mock_nc_success
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == "git commit -m 'AI suggestion'" ]]
}

@test "IPC: JSON serialization of complex context" {
    mock_nc_success
    
    # Mock complex context data
    fc() {
        case "$3" in
            "-1") echo "  git status" ;;
            "-2") echo "  ls -la" ;;
            "-3") echo "  cd project" ;;
            *) echo "" ;;
        esac
    }
    
    git() {
        case "$1" in
            "rev-parse") return 0 ;;
            "branch") echo "feature/test" ;;
            "diff") return 1 ;;
        esac
    }
    
    local context=$(_zsh_ai_build_context "git commit")
    
    # Validate context JSON structure
    [[ "$context" == *'"prefix":"git commit"'* ]]
    [[ "$context" == *'"cwd":'* ]]
    [[ "$context" == *'"history":'* ]]
    [[ "$context" == *'"git_status":'* ]]
    [[ "$context" == *'"branch":"feature/test"'* ]]
}

@test "IPC: JSON deserialization of daemon responses" {
    mock_nc_success
    
    # Test suggestion response parsing
    local response='{"type":"Suggestion","id":"test","suggestion":"git add .","confidence":0.9,"cached":true,"provider":"openai"}'
    
    local suggestion=$(echo "$response" | jq -r '.suggestion')
    [ "$suggestion" = "git add ." ]
    
    local confidence=$(echo "$response" | jq -r '.confidence')
    [ "$confidence" = "0.9" ]
    
    local cached=$(echo "$response" | jq -r '.cached')
    [ "$cached" = "true" ]
}

@test "IPC: Connection establishment and cleanup" {
    mock_nc_success
    
    # Test connection establishment
    run _zsh_ai_test_daemon_connection
    [ "$status" -eq 0 ]
    
    # Test multiple consecutive connections
    for i in {1..5}; do
        run _zsh_ai_ping_daemon
        [ "$status" -eq 0 ]
    done
}

@test "IPC: Connection timeout handling" {
    mock_nc_timeout
    
    ZSH_AUTOSUGGEST_AI_TIMEOUT=1
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
}

@test "IPC: Connection refused error handling" {
    mock_nc_connection_refused
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
}

@test "IPC: Invalid JSON response handling" {
    mock_nc_invalid_json
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
}

@test "IPC: Partial response handling" {
    mock_nc_partial_response
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
}

@test "IPC: Request ID generation and tracking" {
    mock_nc_success
    
    # Test that request IDs are generated
    local request1=$(_zsh_ai_build_suggestion_request "git status" "context1")
    local request2=$(_zsh_ai_build_suggestion_request "git commit" "context2")
    
    local id1=$(echo "$request1" | jq -r '.id')
    local id2=$(echo "$request2" | jq -r '.id')
    
    # IDs should be different
    [ "$id1" != "$id2" ]
    
    # IDs should not be empty
    [ -n "$id1" ]
    [ -n "$id2" ]
}

@test "IPC: Provider-specific request routing" {
    mock_nc_success
    
    # Test provider specification in requests
    local request=$(_zsh_ai_build_provider_request "openai" "git commit" "context")
    
    [[ "$request" == *'"provider":"openai"'* ]]
    [[ "$request" == *'"type":"GetSuggestion"'* ]]
}

@test "IPC: Stats request and response" {
    mock_nc_success
    
    run _zsh_ai_get_daemon_stats
    [ "$status" -eq 0 ]
    [[ "$output" == *"cache_size"* ]]
    [[ "$output" == *"cache_hits"* ]]
    [[ "$output" == *"api_requests"* ]]
}

@test "IPC: Provider list request and response" {
    mock_nc_success
    
    run _zsh_ai_list_providers
    [ "$status" -eq 0 ]
    [[ "$output" == *"openai"* ]]
    [[ "$output" == *"ollama"* ]]
    [[ "$output" == *"anthropic"* ]]
    [[ "$output" == *"gemini"* ]]
}

@test "IPC: Provider health check request and response" {
    mock_nc_success
    
    run _zsh_ai_check_provider_health "openai"
    [ "$status" -eq 0 ]
    [[ "$output" == *"healthy"* ]]
    [[ "$output" == *"150"* ]]
}

@test "IPC: Provider switching request and response" {
    mock_nc_success
    
    run _zsh_ai_switch_provider "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"success"* ]]
}

@test "IPC: Error response handling" {
    # Mock error response
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            echo '{"type":"Error","id":"test","error":"Provider unavailable","code":500}'
        else
            return 1
        fi
    }
    
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -ne 0 ]
}

@test "IPC: Large context data handling" {
    mock_nc_success
    
    # Create large context data
    local large_history=""
    for i in {1..100}; do
        large_history="${large_history}command_${i}\\n"
    done
    
    # Mock history function to return large data
    fc() {
        echo "$large_history"
    }
    
    local context=$(_zsh_ai_build_context "git commit")
    
    # Should handle large context without errors
    [ -n "$context" ]
    [[ "$context" == *'"prefix":"git commit"'* ]]
}

@test "IPC: Concurrent request handling simulation" {
    mock_nc_success
    
    # Simulate multiple concurrent requests
    local pids=()
    
    for i in {1..5}; do
        (_zsh_ai_ping_daemon >/dev/null 2>&1) &
        pids+=($!)
    done
    
    # Wait for all requests to complete
    local all_success=true
    for pid in "${pids[@]}"; do
        if ! wait "$pid"; then
            all_success=false
        fi
    done
    
    [ "$all_success" = "true" ]
}

@test "IPC: Socket path validation" {
    # Test with invalid socket path
    ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/invalid/path/daemon.sock"
    mock_nc_connection_refused
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
    
    # Test with empty socket path
    ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET=""
    
    run _zsh_ai_ping_daemon
    [ "$status" -ne 0 ]
}

@test "IPC: Message size limits" {
    mock_nc_success
    
    # Test with very long prefix
    local long_prefix=$(printf 'a%.0s' {1..1000})
    
    run _zsh_ai_get_suggestion "$long_prefix"
    # Should either succeed or fail gracefully
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
}

@test "IPC: Special character handling in JSON" {
    mock_nc_success
    
    # Test with special characters that need JSON escaping
    local special_prefix='git commit -m "test with \"quotes\" and \backslashes"'
    
    local request=$(_zsh_ai_build_suggestion_request "$special_prefix" "context")
    
    # Should contain properly escaped JSON
    [[ "$request" == *'"prefix":'* ]]
    # Should not contain unescaped quotes that would break JSON
    [[ "$request" != *'""test with "quotes""'* ]]
}

@test "IPC: Unicode character handling" {
    mock_nc_success
    
    # Test with unicode characters
    local unicode_prefix="git commit -m 'Added 🚀 emoji and ñoño characters'"
    
    local request=$(_zsh_ai_build_suggestion_request "$unicode_prefix" "context")
    
    # Should handle unicode without errors
    [ -n "$request" ]
    [[ "$request" == *'"prefix":'* ]]
}

@test "IPC: Request retry mechanism" {
    # Mock intermittent failures
    local call_count=0
    nc() {
        call_count=$((call_count + 1))
        if [[ $call_count -lt 3 ]]; then
            return 1  # Fail first two attempts
        else
            echo '{"type":"Pong","id":"ping_test"}'
        fi
    }
    
    ZSH_AUTOSUGGEST_AI_MAX_RETRIES=3
    
    run _zsh_ai_ping_daemon_with_retry
    [ "$status" -eq 0 ]
    [ "$call_count" -eq 3 ]
}

@test "IPC: Connection pooling simulation" {
    mock_nc_success
    
    # Test rapid successive requests (simulating connection reuse)
    local start_time=$(date +%s)
    
    for i in {1..10}; do
        _zsh_ai_ping_daemon >/dev/null 2>&1
    done
    
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))
    
    # Should complete reasonably quickly (less than 5 seconds for 10 requests)
    [ "$duration" -lt 5 ]
}

@test "IPC: Graceful degradation on communication failure" {
    mock_nc_connection_refused
    
    ZSH_AUTOSUGGEST_AI_FALLBACK_ON_ERROR=true
    
    # Should not crash and should indicate failure
    run _zsh_autosuggest_strategy_ai "git commit"
    [ "$status" -ne 0 ]
    
    # Should not leave the shell in a broken state
    run echo "test"
    [ "$status" -eq 0 ]
    [ "$output" = "test" ]
}
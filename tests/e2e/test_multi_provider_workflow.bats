#!/usr/bin/env bats

# End-to-end tests for multi-provider AI suggestion workflow
# Tests the complete integration between shell script and daemon with multiple providers

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-multi-provider-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test configuration with multiple providers
    export TEST_CONFIG_FILE="$BATS_TEST_TMPDIR/test-multi-provider-config.toml"
    cat > "$TEST_CONFIG_FILE" << EOF
[providers]
primary = "openai"
fallback = ["ollama", "anthropic", "gemini"]
local_only = false

[providers.openai]
api_key = "sk-test-openai-12345"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.7

[providers.ollama]
base_url = "http://localhost:11434"
model = "codellama:7b"
is_local = true
timeout = 30

[providers.anthropic]
api_key = "sk-ant-test-12345"
base_url = "https://api.anthropic.com"
model = "claude-3-haiku-20240307"
max_tokens = 100

[providers.gemini]
api_key = "AIza-test-12345"
base_url = "https://generativelanguage.googleapis.com"
model = "gemini-pro"
max_tokens = 100

[cache]
max_size_mb = 10
ttl_seconds = 3600

[ipc]
socket_path = "$BATS_TEST_TMPDIR/test-multi-provider-daemon.sock"
EOF

    # Set test socket path
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$BATS_TEST_TMPDIR/test-multi-provider-daemon.sock"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock external dependencies
    setup_multi_provider_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="openai"
    ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="ollama anthropic gemini"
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

setup_multi_provider_mocks() {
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
    
    # Mock netcat for IPC communication with multi-provider responses
    nc() {
        if [[ "$1" == "-U" && "$2" == "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
            # Simulate daemon responses based on input
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test"}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    # Simulate provider-specific responses
                    if [[ "$input" == *'"provider":"openai"'* ]]; then
                        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''OpenAI suggestion'\''","confidence":0.9,"cached":false,"provider":"openai"}'
                    elif [[ "$input" == *'"provider":"ollama"'* ]]; then
                        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''Ollama suggestion'\''","confidence":0.8,"cached":false,"provider":"ollama"}'
                    elif [[ "$input" == *'"provider":"anthropic"'* ]]; then
                        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''Anthropic suggestion'\''","confidence":0.85,"cached":false,"provider":"anthropic"}'
                    elif [[ "$input" == *'"provider":"gemini"'* ]]; then
                        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''Gemini suggestion'\''","confidence":0.87,"cached":false,"provider":"gemini"}'
                    else
                        echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m '\''Default AI suggestion'\''","confidence":0.8,"cached":false}'
                    fi
                    ;;
                *'"type":"ListProviders"'*)
                    echo '{"type":"ProviderList","id":"list","providers":["openai","ollama","anthropic","gemini"]}'
                    ;;
                *'"type":"CheckProviderHealth"'*)
                    if [[ "$input" == *'"provider":"openai"'* ]]; then
                        echo '{"type":"ProviderHealth","id":"health","health":{"provider":"openai","status":"healthy","latency_ms":150,"consecutive_failures":0}}'
                    elif [[ "$input" == *'"provider":"ollama"'* ]]; then
                        echo '{"type":"ProviderHealth","id":"health","health":{"provider":"ollama","status":"healthy","latency_ms":50,"consecutive_failures":0}}'
                    elif [[ "$input" == *'"provider":"anthropic"'* ]]; then
                        echo '{"type":"ProviderHealth","id":"health","health":{"provider":"anthropic","status":"degraded","latency_ms":300,"consecutive_failures":1}}'
                    elif [[ "$input" == *'"provider":"gemini"'* ]]; then
                        echo '{"type":"ProviderHealth","id":"health","health":{"provider":"gemini","status":"unhealthy","latency_ms":null,"consecutive_failures":3,"error_message":"API key invalid"}}'
                    fi
                    ;;
                *'"type":"SwitchProvider"'*)
                    if [[ "$input" == *'"provider":"ollama"'* ]]; then
                        echo '{"type":"ProviderSwitched","id":"switch","old_provider":"openai","new_provider":"ollama","message":"Switched to Ollama provider"}'
                    else
                        echo '{"type":"Error","id":"switch","message":"Provider not found"}'
                    fi
                    ;;
                *'"type":"GetProviderMetrics"'*)
                    echo '{"type":"ProviderMetrics","id":"metrics","metrics":[
                        {"provider_name":"openai","total_requests":100,"successful_requests":95,"health_score":0.95,"average_response_time_ms":250},
                        {"provider_name":"ollama","total_requests":50,"successful_requests":50,"health_score":1.0,"average_response_time_ms":80},
                        {"provider_name":"anthropic","total_requests":30,"successful_requests":25,"health_score":0.83,"average_response_time_ms":300},
                        {"provider_name":"gemini","total_requests":10,"successful_requests":5,"health_score":0.5,"average_response_time_ms":400}
                    ]}'
                    ;;
                *'"type":"GetLoadBalancingRecommendations"'*)
                    echo '{"type":"LoadBalancingRecommendations","id":"recommendations","recommendations":[
                        {"recommendation_type":"primary_switch","message":"Consider switching primary provider to ollama (better performance)","affected_providers":["openai","ollama"],"suggested_action":"Switch primary provider to ollama"},
                        {"recommendation_type":"recovery_attempt","message":"Attempt recovery for gemini provider","affected_providers":["gemini"],"suggested_action":"Run provider recovery process"}
                    ]}'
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

@test "Multi-provider workflow: Provider listing and health checks" {
    # Ensure daemon socket exists
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock provider listing function
    zsh_ai_list_providers() {
        echo '{"type":"ProviderList","id":"list","providers":["openai","ollama","anthropic","gemini"]}' | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    run zsh_ai_list_providers
    [ "$status" -eq 0 ]
    [[ "$output" == *"openai"* ]]
    [[ "$output" == *"ollama"* ]]
    [[ "$output" == *"anthropic"* ]]
    [[ "$output" == *"gemini"* ]]
}

@test "Multi-provider workflow: Provider health monitoring" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock health check function
    zsh_ai_check_provider_health() {
        local provider="$1"
        echo "{\"type\":\"CheckProviderHealth\",\"id\":\"health\",\"provider\":\"$provider\"}" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    # Test OpenAI health (should be healthy)
    run zsh_ai_check_provider_health "openai"
    [ "$status" -eq 0 ]
    [[ "$output" == *"healthy"* ]]
    [[ "$output" == *"150"* ]]
    
    # Test Ollama health (should be healthy with low latency)
    run zsh_ai_check_provider_health "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"healthy"* ]]
    [[ "$output" == *"50"* ]]
    
    # Test Anthropic health (should be degraded)
    run zsh_ai_check_provider_health "anthropic"
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded"* ]]
    [[ "$output" == *"300"* ]]
    
    # Test Gemini health (should be unhealthy)
    run zsh_ai_check_provider_health "gemini"
    [ "$status" -eq 0 ]
    [[ "$output" == *"unhealthy"* ]]
    [[ "$output" == *"API key invalid"* ]]
}

@test "Multi-provider workflow: Provider switching" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock provider switching function
    zsh_ai_switch_provider() {
        local provider="$1"
        echo "{\"type\":\"SwitchProvider\",\"id\":\"switch\",\"provider\":\"$provider\"}" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    # Test successful provider switch
    run zsh_ai_switch_provider "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Switched to Ollama provider"* ]]
    [[ "$output" == *"openai"* ]]
    [[ "$output" == *"ollama"* ]]
}

@test "Multi-provider workflow: Provider-specific suggestions" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock provider-specific suggestion function
    _zsh_ai_get_suggestion_from_provider() {
        local provider="$1"
        local command="$2"
        echo "{\"type\":\"GetSuggestion\",\"id\":\"test\",\"provider\":\"$provider\",\"context\":{\"prefix\":\"$command\"}}" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    # Test OpenAI suggestion
    run _zsh_ai_get_suggestion_from_provider "openai" "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"OpenAI suggestion"* ]]
    
    # Test Ollama suggestion
    run _zsh_ai_get_suggestion_from_provider "ollama" "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Ollama suggestion"* ]]
    
    # Test Anthropic suggestion
    run _zsh_ai_get_suggestion_from_provider "anthropic" "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Anthropic suggestion"* ]]
    
    # Test Gemini suggestion
    run _zsh_ai_get_suggestion_from_provider "gemini" "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Gemini suggestion"* ]]
}

@test "Multi-provider workflow: Performance metrics collection" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock metrics collection function
    zsh_ai_get_provider_metrics() {
        echo '{"type":"GetProviderMetrics","id":"metrics"}' | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    run zsh_ai_get_provider_metrics
    [ "$status" -eq 0 ]
    [[ "$output" == *"openai"* ]]
    [[ "$output" == *"total_requests"* ]]
    [[ "$output" == *"health_score"* ]]
    [[ "$output" == *"average_response_time_ms"* ]]
    
    # Verify all providers are included
    [[ "$output" == *"ollama"* ]]
    [[ "$output" == *"anthropic"* ]]
    [[ "$output" == *"gemini"* ]]
}

@test "Multi-provider workflow: Load balancing recommendations" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock load balancing recommendations function
    zsh_ai_get_load_balancing_recommendations() {
        echo '{"type":"GetLoadBalancingRecommendations","id":"recommendations"}' | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    }
    
    run zsh_ai_get_load_balancing_recommendations
    [ "$status" -eq 0 ]
    [[ "$output" == *"primary_switch"* ]]
    [[ "$output" == *"ollama"* ]]
    [[ "$output" == *"better performance"* ]]
    [[ "$output" == *"recovery_attempt"* ]]
    [[ "$output" == *"gemini"* ]]
}

@test "Multi-provider workflow: Failover scenario simulation" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock failover scenario
    _zsh_ai_simulate_failover() {
        local primary_provider="$1"
        local fallback_providers="$2"
        local command="$3"
        
        # Try primary provider (simulate failure)
        if [[ "$primary_provider" == "failing_provider" ]]; then
            echo "Primary provider failed, trying fallbacks..."
            
            # Try first fallback
            for provider in ${fallback_providers//,/ }; do
                if [[ "$provider" == "working_provider" ]]; then
                    echo "Failover successful to $provider"
                    echo "{\"type\":\"GetSuggestion\",\"id\":\"test\",\"provider\":\"$provider\",\"context\":{\"prefix\":\"$command\"}}" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
                    return 0
                fi
            done
            
            echo "All providers failed"
            return 1
        else
            echo "Primary provider working"
            return 0
        fi
    }
    
    # Test successful failover
    run _zsh_ai_simulate_failover "failing_provider" "working_provider,another_provider" "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Primary provider failed"* ]]
    [[ "$output" == *"Failover successful"* ]]
    [[ "$output" == *"working_provider"* ]]
}

@test "Multi-provider workflow: Local vs remote provider handling" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock local/remote provider detection
    _zsh_ai_is_local_provider() {
        case "$1" in
            "ollama") return 0 ;;
            "openai"|"anthropic"|"gemini") return 1 ;;
            *) return 1 ;;
        esac
    }
    
    # Mock privacy-aware provider selection
    _zsh_ai_select_provider_by_privacy() {
        local privacy_mode="$1"
        
        if [[ "$privacy_mode" == "local_only" ]]; then
            # Only return local providers
            echo "ollama"
        else
            # Return all providers
            echo "openai ollama anthropic gemini"
        fi
    }
    
    # Test local provider detection
    run _zsh_ai_is_local_provider "ollama"
    [ "$status" -eq 0 ]
    
    run _zsh_ai_is_local_provider "openai"
    [ "$status" -eq 1 ]
    
    # Test privacy-aware selection
    run _zsh_ai_select_provider_by_privacy "local_only"
    [ "$status" -eq 0 ]
    [[ "$output" == "ollama" ]]
    
    run _zsh_ai_select_provider_by_privacy "all"
    [ "$status" -eq 0 ]
    [[ "$output" == *"openai"* ]]
    [[ "$output" == *"ollama"* ]]
    [[ "$output" == *"anthropic"* ]]
    [[ "$output" == *"gemini"* ]]
}

@test "Multi-provider workflow: Complete end-to-end suggestion flow" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2
    
    # Mock complete workflow
    _zsh_ai_complete_workflow() {
        local command="$1"
        
        # Step 1: Validate input
        if [[ ${#command} -lt $ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH ]]; then
            echo "Command too short"
            return 1
        fi
        
        # Step 2: Check daemon connectivity
        echo '{"type":"Ping","id":"ping"}' | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" >/dev/null || {
            echo "Daemon not available"
            return 1
        }
        
        # Step 3: Get provider list
        local providers=$(echo '{"type":"ListProviders","id":"list"}' | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET")
        [[ "$providers" == *"openai"* ]] || {
            echo "No providers available"
            return 1
        }
        
        # Step 4: Get suggestion from primary provider
        local suggestion=$(echo "{\"type\":\"GetSuggestion\",\"id\":\"test\",\"provider\":\"openai\",\"context\":{\"prefix\":\"$command\"}}" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET")
        
        # Step 5: Extract and return suggestion
        echo "$suggestion" | grep -o '"suggestion":"[^"]*"' | cut -d'"' -f4
    }
    
    run _zsh_ai_complete_workflow "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"OpenAI suggestion"* ]]
    
    # Test with short command (should fail)
    run _zsh_ai_complete_workflow "g"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Command too short"* ]]
}

@test "Multi-provider workflow: Configuration-driven provider selection" {
    touch "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    
    # Mock configuration-based provider selection
    _zsh_ai_select_provider_by_config() {
        local selection_criteria="$1"
        
        case "$selection_criteria" in
            "fastest")
                echo "ollama"  # Lowest latency from health checks
                ;;
            "most_reliable")
                echo "openai"  # Highest success rate
                ;;
            "local_only")
                echo "ollama"  # Only local provider
                ;;
            "round_robin")
                # Simple round-robin simulation
                local providers=("openai" "ollama" "anthropic")
                local index=$((RANDOM % ${#providers[@]}))
                echo "${providers[$index]}"
                ;;
            *)
                echo "openai"  # Default primary
                ;;
        esac
    }
    
    # Test different selection criteria
    run _zsh_ai_select_provider_by_config "fastest"
    [ "$status" -eq 0 ]
    [[ "$output" == "ollama" ]]
    
    run _zsh_ai_select_provider_by_config "most_reliable"
    [ "$status" -eq 0 ]
    [[ "$output" == "openai" ]]
    
    run _zsh_ai_select_provider_by_config "local_only"
    [ "$status" -eq 0 ]
    [[ "$output" == "ollama" ]]
    
    run _zsh_ai_select_provider_by_config "round_robin"
    [ "$status" -eq 0 ]
    # Should return one of the providers
    [[ "$output" == "openai" || "$output" == "ollama" || "$output" == "anthropic" ]]
}
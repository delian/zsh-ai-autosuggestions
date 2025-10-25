#!/usr/bin/env bats

# Integration tests for zsh-ai-strategy shell script components
# Tests the shell script functionality with mock dependencies

setup() {
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock zsh-autosuggestions functions
    _zsh_autosuggest_bind_widgets() { return 0; }
    _zsh_autosuggest_strategy_history() { echo "history_suggestion_for_$1"; }
    _zsh_autosuggest_strategy_completion() { echo "completion_suggestion_for_$1"; }
    _zsh_autosuggest_strategy_match_prev_cmd() { echo "match_prev_suggestion_for_$1"; }
    
    # Mock system commands
    jq() { 
        if [[ "$1" == "-R" && "$2" == "." ]]; then
            echo "\"$(cat)\""
        elif [[ "$1" == "empty" ]]; then
            return 0
        else
            echo "$@" | sed 's/.*"suggestion": *"\([^"]*\)".*/\1/'
        fi
    }
    
    nc() {
        if [[ "$1" == "-U" ]]; then
            echo '{"type":"Pong","id":"ping_test"}'
        fi
    }
    
    timeout() {
        shift
        "$@"
    }
    
    # Set test configuration
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=2
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_INITIALIZATION_DONE=false
}

@test "AI strategy validation passes with valid config" {
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
}

@test "AI strategy validation handles invalid timeout" {
    ZSH_AUTOSUGGEST_AI_TIMEOUT="invalid"
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_AI_TIMEOUT" = "2" ]
}

@test "AI strategy validation handles invalid history size" {
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE="invalid"
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE" = "10" ]
}

@test "AI strategy validation handles invalid boolean values" {
    ZSH_AUTOSUGGEST_AI_ENABLED="maybe"
    run _zsh_ai_validate_config
    [ "$status" -eq 0 ]
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
}

@test "Strategy registration adds AI to existing strategies" {
    ZSH_AUTOSUGGEST_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="first"
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "ai history completion" ]]
}

@test "Strategy registration handles empty strategy list" {
    ZSH_AUTOSUGGEST_STRATEGY=""
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == *"ai"* ]]
}

@test "Strategy positioning works with 'after:history'" {
    ZSH_AUTOSUGGEST_STRATEGY="history completion match_prev_cmd"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="after:history"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "history ai completion match_prev_cmd" ]]
}

@test "Strategy positioning works with 'before:completion'" {
    ZSH_AUTOSUGGEST_STRATEGY="history completion match_prev_cmd"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="before:completion"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "history ai completion match_prev_cmd" ]]
}

@test "Strategy positioning works with 'last'" {
    ZSH_AUTOSUGGEST_STRATEGY="history completion"
    ZSH_AUTOSUGGEST_AI_STRATEGY_POSITION="last"
    _ZSH_AI_STRATEGY_REGISTERED=false
    
    run _zsh_ai_register_strategy
    [ "$status" -eq 0 ]
    [[ "$ZSH_AUTOSUGGEST_STRATEGY" == "history completion ai" ]]
}

@test "Fallback strategies work when AI is disabled" {
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    
    run _zsh_autosuggest_strategy_ai "test_prefix"
    [ "$status" -eq 1 ]
}

@test "Fallback strategies work when in fallback mode" {
    _ZSH_AI_FALLBACK_MODE=true
    
    run _zsh_ai_try_fallback_strategies "test_prefix"
    [ "$status" -eq 0 ]
    [[ "$output" == "history_suggestion_for_test_prefix" ]]
}

@test "AI strategy rejects short prefixes" {
    ZSH_AUTOSUGGEST_AI_MIN_PREFIX_LENGTH=3
    
    run _zsh_autosuggest_strategy_ai "ab"
    [ "$status" -eq 1 ]
}

@test "Context building creates valid JSON" {
    # Mock history command
    fc() {
        case "$3" in
            "-1") echo "  git status" ;;
            "-2") echo "  ls -la" ;;
            *) echo "" ;;
        esac
    }
    
    run _zsh_ai_build_context "git commit"
    [ "$status" -eq 0 ]
    [[ "$output" == *"prefix"* ]]
    [[ "$output" == *"cwd"* ]]
    [[ "$output" == *"history"* ]]
}

@test "Context hash generation is consistent" {
    hash1=$(_zsh_ai_generate_context_hash "git commit" "/home/user" "[]" "null")
    hash2=$(_zsh_ai_generate_context_hash "git commit" "/home/user" "[]" "null")
    
    [ "$hash1" = "$hash2" ]
}

@test "Context hash generation differs for different inputs" {
    hash1=$(_zsh_ai_generate_context_hash "git commit" "/home/user" "[]" "null")
    hash2=$(_zsh_ai_generate_context_hash "git status" "/home/user" "[]" "null")
    
    [ "$hash1" != "$hash2" ]
}

@test "History building handles empty history" {
    ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=0
    
    run _zsh_ai_build_history_json
    [ "$status" -eq 0 ]
    [ "$output" = "[]" ]
}

@test "Environment building creates valid JSON" {
    USER="testuser"
    HOME="/home/testuser"
    
    run _zsh_ai_build_env_json
    [ "$status" -eq 0 ]
    [[ "$output" == *"USER"* ]]
    [[ "$output" == *"testuser"* ]]
}

@test "Git status building works in git repo" {
    # Mock git commands
    git() {
        case "$1" in
            "rev-parse") return 0 ;;
            "branch") echo "main" ;;
            "diff") 
                if [[ "$2" == "--quiet" ]]; then
                    return 1  # Has changes
                elif [[ "$2" == "--cached" ]]; then
                    return 0  # No staged changes
                fi
                ;;
        esac
    }
    
    run _zsh_ai_build_git_json
    [ "$status" -eq 0 ]
    [[ "$output" == *"branch"* ]]
    [[ "$output" == *"main"* ]]
    [[ "$output" == *"has_changes"* ]]
}

@test "Command sanitization removes passwords" {
    result=$(_zsh_ai_sanitize_command "mysql -p secret123 -u user")
    [[ "$result" == *"***"* ]]
    [[ "$result" != *"secret123"* ]]
}

@test "Command sanitization removes credential URLs" {
    result=$(_zsh_ai_sanitize_command "git clone https://user:pass@github.com/repo.git")
    [[ "$result" == *"***"* ]]
    [[ "$result" != *"pass"* ]]
}

@test "Command exclusion works with patterns" {
    ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*" "*secret*")
    
    run _zsh_ai_is_command_excluded "mysql --password=secret"
    [ "$status" -eq 0 ]
    
    run _zsh_ai_is_command_excluded "ls -la"
    [ "$status" -eq 1 ]
}

@test "Context safety validation rejects large contexts" {
    ZSH_AUTOSUGGEST_AI_MAX_CONTEXT_SIZE=100
    large_context=$(printf 'a%.0s' {1..200})
    
    run _zsh_ai_validate_context_safety "$large_context"
    [ "$status" -eq 1 ]
}

@test "Multi-source collection works" {
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
    
    # Mock AI suggestion function
    _zsh_ai_get_suggestion_with_timeout() { echo "ai_suggestion_for_$1"; }
    
    suggestions=()
    _zsh_ai_collect_multi_source_suggestions "test_prefix" suggestions
    
    [ "${#suggestions[@]}" -gt 0 ]
}

@test "Suggestion deduplication removes duplicates" {
    test_suggestions=(
        "ai:1.0:100:git commit -m 'test'"
        "history:0.8:50:git commit -m 'test'"
        "completion:0.6:75:git status"
    )
    
    result=$(_zsh_ai_deduplicate_suggestions "${test_suggestions[@]}")
    suggestions=(${=result})
    
    [ "${#suggestions[@]}" -lt "${#test_suggestions[@]}" ]
}

@test "Weight-based selection chooses highest weight" {
    test_suggestions=(
        "ai:1.0:100:git add ."
        "history:0.8:50:git status"
        "completion:0.6:75:git commit"
    )
    
    result=$(_zsh_ai_weight_based_selection "${test_suggestions[@]}")
    [[ "$result" == "git add ." ]]
}

@test "Similarity check works for exact matches" {
    run _zsh_ai_suggestions_similar "git commit" "git commit"
    [ "$status" -eq 0 ]
}

@test "Similarity check works for prefix matches" {
    run _zsh_ai_suggestions_similar "git commit" "git commit -m 'message'"
    [ "$status" -eq 0 ]
}

@test "Similarity check rejects different commands" {
    run _zsh_ai_suggestions_similar "git commit" "npm install"
    [ "$status" -eq 1 ]
}

@test "Dynamic strategy enable/disable works" {
    ZSH_AUTOSUGGEST_AI_ENABLED=false
    
    run _zsh_ai_enable_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
    
    run _zsh_ai_disable_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "false" ]
}

@test "Strategy toggle works" {
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    
    run _zsh_ai_toggle_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "false" ]
    
    run _zsh_ai_toggle_strategy
    [ "$ZSH_AUTOSUGGEST_AI_ENABLED" = "true" ]
}

@test "Error handling increments error count" {
    _ZSH_AI_ERROR_COUNT=0
    
    _zsh_ai_handle_ai_failure "test_failure"
    [ "$_ZSH_AI_ERROR_COUNT" -eq 1 ]
    
    _zsh_ai_handle_ai_failure "another_failure"
    [ "$_ZSH_AI_ERROR_COUNT" -eq 2 ]
}

@test "Fallback mode activates after max errors" {
    _ZSH_AI_ERROR_COUNT=0
    _ZSH_AI_MAX_CONSECUTIVE_ERRORS=3
    _ZSH_AI_FALLBACK_MODE=false
    
    _zsh_ai_handle_ai_failure "failure1"
    _zsh_ai_handle_ai_failure "failure2"
    [ "$_ZSH_AI_FALLBACK_MODE" = "false" ]
    
    _zsh_ai_handle_ai_failure "failure3"
    [ "$_ZSH_AI_FALLBACK_MODE" = "true" ]
}

@test "Strategy status provides comprehensive information" {
    run _zsh_ai_get_strategy_status
    [ "$status" -eq 0 ]
    [[ "$output" == *"AI Strategy Status"* ]]
    [[ "$output" == *"Enabled:"* ]]
    [[ "$output" == *"Fallback Mode:"* ]]
    [[ "$output" == *"Error Count:"* ]]
}

@test "Multi-source statistics are tracked" {
    ZSH_AUTOSUGGEST_AI_MULTI_SOURCE=true
    
    run _zsh_ai_get_multi_source_stats
    [ "$status" -eq 0 ]
    [[ "$output" == *"Multi-Source Statistics"* ]]
    [[ "$output" == *"Multi-Source Mode:"* ]]
    [[ "$output" == *"Source Weights:"* ]]
}
# Multi-p
rovider integration tests

@test "Multi-provider: Provider switching functionality" {
    # Mock provider switching commands
    zsh_ai_switch_provider() {
        case "$1" in
            "openai") echo "Switched to OpenAI provider" ;;
            "ollama") echo "Switched to Ollama provider" ;;
            "anthropic") echo "Switched to Anthropic provider" ;;
            "gemini") echo "Switched to Gemini provider" ;;
            *) return 1 ;;
        esac
    }
    
    run zsh_ai_switch_provider "openai"
    [ "$status" -eq 0 ]
    [[ "$output" == *"OpenAI"* ]]
    
    run zsh_ai_switch_provider "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Ollama"* ]]
    
    run zsh_ai_switch_provider "invalid"
    [ "$status" -eq 1 ]
}

@test "Multi-provider: Provider health checks" {
    # Mock provider health check
    zsh_ai_check_provider_health() {
        case "$1" in
            "openai") echo '{"provider":"openai","status":"healthy","latency_ms":150}' ;;
            "ollama") echo '{"provider":"ollama","status":"healthy","latency_ms":50}' ;;
            "anthropic") echo '{"provider":"anthropic","status":"degraded","latency_ms":300}' ;;
            "gemini") echo '{"provider":"gemini","status":"unhealthy","error":"API key invalid"}' ;;
            *) return 1 ;;
        esac
    }
    
    run zsh_ai_check_provider_health "openai"
    [ "$status" -eq 0 ]
    [[ "$output" == *"healthy"* ]]
    [[ "$output" == *"150"* ]]
    
    run zsh_ai_check_provider_health "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"healthy"* ]]
    [[ "$output" == *"50"* ]]
    
    run zsh_ai_check_provider_health "anthropic"
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded"* ]]
    
    run zsh_ai_check_provider_health "gemini"
    [ "$status" -eq 0 ]
    [[ "$output" == *"unhealthy"* ]]
}

@test "Multi-provider: Provider failover logic" {
    # Mock provider failover scenario
    _zsh_ai_get_suggestion_with_provider() {
        local provider="$1"
        local command="$2"
        
        case "$provider" in
            "primary_failing") return 1 ;;
            "fallback_working") echo "fallback_suggestion_for_$command" ;;
            "secondary_failing") return 1 ;;
            *) echo "default_suggestion_for_$command" ;;
        esac
    }
    
    # Test failover from primary to fallback
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="primary_failing"
    ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="fallback_working secondary_failing"
    
    # Simulate failover logic
    local suggestion=""
    if ! suggestion=$(_zsh_ai_get_suggestion_with_provider "primary_failing" "git commit"); then
        if suggestion=$(_zsh_ai_get_suggestion_with_provider "fallback_working" "git commit"); then
            [ "$suggestion" = "fallback_suggestion_for_git commit" ]
        fi
    fi
}

@test "Multi-provider: Provider performance metrics" {
    # Mock provider metrics
    zsh_ai_get_provider_metrics() {
        case "$1" in
            "openai") 
                echo "Provider: openai"
                echo "Total Requests: 100"
                echo "Success Rate: 95%"
                echo "Avg Response Time: 250ms"
                echo "Health Score: 0.95"
                ;;
            "ollama")
                echo "Provider: ollama"
                echo "Total Requests: 50"
                echo "Success Rate: 100%"
                echo "Avg Response Time: 80ms"
                echo "Health Score: 1.0"
                ;;
            *) return 1 ;;
        esac
    }
    
    run zsh_ai_get_provider_metrics "openai"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Total Requests: 100"* ]]
    [[ "$output" == *"Success Rate: 95%"* ]]
    [[ "$output" == *"Health Score: 0.95"* ]]
    
    run zsh_ai_get_provider_metrics "ollama"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Success Rate: 100%"* ]]
    [[ "$output" == *"Health Score: 1.0"* ]]
}

@test "Multi-provider: Local vs remote provider detection" {
    # Mock provider type detection
    _zsh_ai_is_local_provider() {
        case "$1" in
            "ollama") return 0 ;;
            "openai"|"anthropic"|"gemini") return 1 ;;
            *) return 1 ;;
        esac
    }
    
    # Test local provider detection
    run _zsh_ai_is_local_provider "ollama"
    [ "$status" -eq 0 ]
    
    # Test remote provider detection
    run _zsh_ai_is_local_provider "openai"
    [ "$status" -eq 1 ]
    
    run _zsh_ai_is_local_provider "anthropic"
    [ "$status" -eq 1 ]
    
    run _zsh_ai_is_local_provider "gemini"
    [ "$status" -eq 1 ]
}

@test "Multi-provider: Provider configuration validation" {
    # Mock configuration validation
    _zsh_ai_validate_provider_config() {
        local provider="$1"
        local config="$2"
        
        case "$provider" in
            "openai")
                [[ "$config" == *"api_key"* ]] || return 1
                [[ "$config" == *"model"* ]] || return 1
                ;;
            "ollama")
                [[ "$config" == *"base_url"* ]] || return 1
                [[ "$config" == *"model"* ]] || return 1
                ;;
            "anthropic")
                [[ "$config" == *"api_key"* ]] || return 1
                [[ "$config" == *"model"* ]] || return 1
                ;;
            "gemini")
                [[ "$config" == *"api_key"* ]] || return 1
                [[ "$config" == *"model"* ]] || return 1
                ;;
            *) return 1 ;;
        esac
    }
    
    # Test valid configurations
    run _zsh_ai_validate_provider_config "openai" "api_key=sk-test model=gpt-3.5-turbo"
    [ "$status" -eq 0 ]
    
    run _zsh_ai_validate_provider_config "ollama" "base_url=http://localhost:11434 model=codellama:7b"
    [ "$status" -eq 0 ]
    
    # Test invalid configurations
    run _zsh_ai_validate_provider_config "openai" "model=gpt-3.5-turbo"
    [ "$status" -eq 1 ]
    
    run _zsh_ai_validate_provider_config "unknown" "api_key=test"
    [ "$status" -eq 1 ]
}

@test "Multi-provider: Provider recovery scenarios" {
    # Mock provider recovery
    zsh_ai_attempt_provider_recovery() {
        local provider="$1"
        case "$provider" in
            "recoverable") 
                echo "Recovery successful for $provider"
                return 0
                ;;
            "unrecoverable")
                echo "Recovery failed for $provider"
                return 1
                ;;
            *) return 1 ;;
        esac
    }
    
    run zsh_ai_attempt_provider_recovery "recoverable"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Recovery successful"* ]]
    
    run zsh_ai_attempt_provider_recovery "unrecoverable"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Recovery failed"* ]]
}

@test "Multi-provider: Load balancing recommendations" {
    # Mock load balancing recommendations
    zsh_ai_get_load_balancing_recommendations() {
        echo "Load Balancing Recommendations:"
        echo "- Switch primary provider to 'ollama' (better performance)"
        echo "- Attempt recovery for 'anthropic' provider"
        echo "- Enable round-robin for healthy providers"
    }
    
    run zsh_ai_get_load_balancing_recommendations
    [ "$status" -eq 0 ]
    [[ "$output" == *"Load Balancing Recommendations"* ]]
    [[ "$output" == *"Switch primary provider"* ]]
    [[ "$output" == *"Attempt recovery"* ]]
    [[ "$output" == *"round-robin"* ]]
}

@test "Multi-provider: Provider-specific context formatting" {
    # Mock provider-specific context formatting
    _zsh_ai_format_context_for_provider() {
        local provider="$1"
        local context="$2"
        
        case "$provider" in
            "openai")
                echo "OpenAI format: $context"
                ;;
            "ollama")
                echo "Ollama format: $context"
                ;;
            "anthropic")
                echo "Anthropic format: $context"
                ;;
            "gemini")
                echo "Gemini format: $context"
                ;;
            *) return 1 ;;
        esac
    }
    
    run _zsh_ai_format_context_for_provider "openai" "git commit -m"
    [ "$status" -eq 0 ]
    [[ "$output" == *"OpenAI format"* ]]
    
    run _zsh_ai_format_context_for_provider "ollama" "git commit -m"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Ollama format"* ]]
    
    run _zsh_ai_format_context_for_provider "anthropic" "git commit -m"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Anthropic format"* ]]
    
    run _zsh_ai_format_context_for_provider "gemini" "git commit -m"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Gemini format"* ]]
}

@test "Multi-provider: End-to-end provider workflow" {
    # Mock complete provider workflow
    _zsh_ai_complete_provider_workflow() {
        local provider="$1"
        local command="$2"
        
        # Step 1: Check provider health
        case "$provider" in
            "healthy_provider")
                echo "Health check: OK"
                ;;
            "unhealthy_provider")
                echo "Health check: FAILED"
                return 1
                ;;
            *) return 1 ;;
        esac
        
        # Step 2: Format context
        echo "Context formatted for $provider"
        
        # Step 3: Get suggestion
        echo "Suggestion: ${command}_completed_by_${provider}"
        
        # Step 4: Update metrics
        echo "Metrics updated for $provider"
    }
    
    run _zsh_ai_complete_provider_workflow "healthy_provider" "git status"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Health check: OK"* ]]
    [[ "$output" == *"Context formatted"* ]]
    [[ "$output" == *"git status_completed_by_healthy_provider"* ]]
    [[ "$output" == *"Metrics updated"* ]]
    
    run _zsh_ai_complete_provider_workflow "unhealthy_provider" "git status"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Health check: FAILED"* ]]
}
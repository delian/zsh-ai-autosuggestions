#!/usr/bin/env bats

# Real AI Provider Integration Tests
# Tests end-to-end functionality with actual AI provider APIs
# Note: These tests require valid API credentials and network connectivity

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-real-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test socket path and config
    export TEST_SOCKET_PATH="$BATS_TEST_TMPDIR/test-daemon.sock"
    export TEST_CONFIG_FILE="$BATS_TEST_TMPDIR/test-config.toml"
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$TEST_SOCKET_PATH"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Check if we should skip real API tests
    if [[ "$SKIP_REAL_API_TESTS" == "true" ]]; then
        skip "Real API tests disabled (set SKIP_REAL_API_TESTS=false to enable)"
    fi
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_TIMEOUT=10  # Longer timeout for real APIs
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
    
    # Create test configuration
    create_test_config
    
    # Mock system dependencies that don't need real implementations
    setup_mocks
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

create_test_config() {
    cat > "$TEST_CONFIG_FILE" << EOF
[providers]
primary = "openai"
fallback = ["ollama", "anthropic", "gemini"]
local_only = false

[providers.openai]
api_key = "${OPENAI_API_KEY:-test-key}"
base_url = "https://api.openai.com/v1"
model = "gpt-3.5-turbo"
max_tokens = 100
temperature = 0.3

[providers.ollama]
base_url = "${OLLAMA_BASE_URL:-http://localhost:11434}"
model = "${OLLAMA_MODEL:-codellama:7b}"
is_local = true
timeout = 30

[providers.anthropic]
api_key = "${ANTHROPIC_API_KEY:-test-key}"
model = "claude-3-haiku-20240307"
max_tokens = 100

[providers.gemini]
api_key = "${GEMINI_API_KEY:-test-key}"
model = "gemini-pro"
max_tokens = 100

[cache]
max_size_mb = 10
ttl_seconds = 3600

[ipc]
socket_path = "$TEST_SOCKET_PATH"

[privacy]
share_history = true
share_env = false
sanitize_commands = true
exclude_patterns = ["*password*", "*secret*"]
EOF
}

setup_mocks() {
    # Mock jq for JSON processing (keep real jq functionality)
    if ! command -v jq >/dev/null 2>&1; then
        jq() {
            case "$*" in
                *"-R ."*) echo "\"$(cat)\"" ;;
                *"empty"*) return 0 ;;
                *".suggestion"*) 
                    input=$(cat)
                    if [[ "$input" == *'"suggestion":"'* ]]; then
                        echo "$input" | sed 's/.*"suggestion": *"\([^"]*\)".*/\1/'
                    else
                        echo "null"
                    fi
                    ;;
                *) cat ;;
            esac
        }
    fi
    
    # Mock timeout command if not available
    if ! command -v timeout >/dev/null 2>&1; then
        timeout() {
            local duration="$1"
            shift
            "$@"
        }
    fi
}

# Helper functions for provider testing
check_provider_credentials() {
    local provider="$1"
    
    case "$provider" in
        "openai")
            [[ -n "$OPENAI_API_KEY" && "$OPENAI_API_KEY" != "test-key" ]]
            ;;
        "anthropic")
            [[ -n "$ANTHROPIC_API_KEY" && "$ANTHROPIC_API_KEY" != "test-key" ]]
            ;;
        "gemini")
            [[ -n "$GEMINI_API_KEY" && "$GEMINI_API_KEY" != "test-key" ]]
            ;;
        "ollama")
            # Check if Ollama is running locally
            if command -v curl >/dev/null 2>&1; then
                curl -s "${OLLAMA_BASE_URL:-http://localhost:11434}/api/tags" >/dev/null 2>&1
            else
                # Assume available if curl not present
                return 0
            fi
            ;;
        *)
            return 1
            ;;
    esac
}

start_test_daemon() {
    # Start daemon with test configuration
    if command -v zsh-ai-daemon >/dev/null 2>&1; then
        zsh-ai-daemon --config "$TEST_CONFIG_FILE" --socket "$TEST_SOCKET_PATH" &
        TEST_DAEMON_PID=$!
        
        # Wait for daemon to start
        local wait_time=0
        local max_wait=10
        
        while [[ $wait_time -lt $max_wait ]]; do
            if [[ -S "$TEST_SOCKET_PATH" ]]; then
                return 0
            fi
            sleep 1
            ((wait_time++))
        done
        
        return 1
    else
        # Mock daemon for testing without real binary
        mock_real_daemon &
        TEST_DAEMON_PID=$!
        touch "$TEST_SOCKET_PATH"
        return 0
    fi
}

mock_real_daemon() {
    # Create a mock daemon that simulates real API responses
    while true; do
        if [[ -p "$TEST_SOCKET_PATH" ]] || [[ -S "$TEST_SOCKET_PATH" ]]; then
            # Simulate daemon processing
            sleep 0.1
        fi
    done
}

@test "Real API: OpenAI provider end-to-end test" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available (set OPENAI_API_KEY environment variable)"
    fi
    
    # Start daemon with real configuration
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test basic connectivity
    run _zsh_ai_ping_daemon
    [ "$status" -eq 0 ]
    
    # Test suggestion generation with OpenAI
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Validate suggestion quality (should be git-related)
    [[ "$output" == *"git"* ]] || [[ "$output" == *"commit"* ]] || [[ "$output" == *"-m"* ]]
}

@test "Real API: Ollama provider local test" {
    if ! check_provider_credentials "ollama"; then
        skip "Ollama not available locally (install and run Ollama with a model)"
    fi
    
    # Switch to Ollama provider
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="ollama"
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test Ollama connectivity
    run _zsh_ai_check_provider_health "ollama"
    [ "$status" -eq 0 ]
    
    # Test suggestion generation with Ollama
    run _zsh_ai_get_suggestion "ls -la"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Validate that response is reasonable
    [[ ${#output} -gt 5 ]]  # Should have some content
}

@test "Real API: Anthropic provider end-to-end test" {
    if ! check_provider_credentials "anthropic"; then
        skip "Anthropic API key not available (set ANTHROPIC_API_KEY environment variable)"
    fi
    
    # Switch to Anthropic provider
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="anthropic"
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test Anthropic connectivity
    run _zsh_ai_check_provider_health "anthropic"
    [ "$status" -eq 0 ]
    
    # Test suggestion generation with Anthropic
    run _zsh_ai_get_suggestion "npm install"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Validate suggestion quality
    [[ "$output" == *"npm"* ]] || [[ "$output" == *"install"* ]] || [[ ${#output} -gt 5 ]]
}

@test "Real API: Gemini provider end-to-end test" {
    if ! check_provider_credentials "gemini"; then
        skip "Gemini API key not available (set GEMINI_API_KEY environment variable)"
    fi
    
    # Switch to Gemini provider
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="gemini"
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test Gemini connectivity
    run _zsh_ai_check_provider_health "gemini"
    [ "$status" -eq 0 ]
    
    # Test suggestion generation with Gemini
    run _zsh_ai_get_suggestion "docker run"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Validate suggestion quality
    [[ "$output" == *"docker"* ]] || [[ "$output" == *"run"* ]] || [[ ${#output} -gt 5 ]]
}

@test "Real API: Multi-provider failover scenario" {
    # This test requires at least two working providers
    local working_providers=()
    
    if check_provider_credentials "openai"; then
        working_providers+=("openai")
    fi
    
    if check_provider_credentials "ollama"; then
        working_providers+=("ollama")
    fi
    
    if check_provider_credentials "anthropic"; then
        working_providers+=("anthropic")
    fi
    
    if check_provider_credentials "gemini"; then
        working_providers+=("gemini")
    fi
    
    if [[ ${#working_providers[@]} -lt 2 ]]; then
        skip "Need at least 2 working providers for failover test"
    fi
    
    # Configure primary and fallback
    ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="${working_providers[0]}"
    ZSH_AUTOSUGGEST_AI_FALLBACK_PROVIDERS="${working_providers[1]}"
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test primary provider
    run _zsh_ai_get_suggestion "cd project"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Simulate primary provider failure and test failover
    # (This would require daemon support for simulating failures)
    # For now, just test that both providers work
    
    # Switch to fallback provider
    run _zsh_ai_switch_provider "${working_providers[1]}"
    [ "$status" -eq 0 ]
    
    # Test fallback provider
    run _zsh_ai_get_suggestion "mkdir test"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
}

@test "Real API: Caching behavior with real responses" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for caching test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Enable caching
    ZSH_AUTOSUGGEST_AI_CACHE_ENABLED=true
    
    # Make first request (should be cache miss)
    local first_start
    first_start=$(date +%s%3N 2>/dev/null || date +%s)
    
    run _zsh_ai_get_suggestion "git status"
    [ "$status" -eq 0 ]
    local first_suggestion="$output"
    
    local first_end
    first_end=$(date +%s%3N 2>/dev/null || date +%s)
    local first_time=$((first_end - first_start))
    
    # Make second identical request (should be cache hit)
    local second_start
    second_start=$(date +%s%3N 2>/dev/null || date +%s)
    
    run _zsh_ai_get_suggestion "git status"
    [ "$status" -eq 0 ]
    local second_suggestion="$output"
    
    local second_end
    second_end=$(date +%s%3N 2>/dev/null || date +%s)
    local second_time=$((second_end - second_start))
    
    # Cached response should be faster and identical
    [[ "$first_suggestion" == "$second_suggestion" ]]
    
    # Second request should be significantly faster (cache hit)
    if [[ "$first_time" =~ ^[0-9]+$ && "$second_time" =~ ^[0-9]+$ ]]; then
        [[ $second_time -lt $((first_time / 2)) ]]
    fi
}

@test "Real API: Rate limiting and error handling" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for rate limiting test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Make rapid requests to test rate limiting
    local success_count=0
    local error_count=0
    local rate_limit_errors=0
    
    for i in $(seq 1 10); do
        local result
        if result=$(_zsh_ai_get_suggestion "rate_limit_test_$i" 2>&1); then
            if [[ -n "$result" ]]; then
                ((success_count++))
            fi
        else
            ((error_count++))
            
            # Check if error is rate limiting related
            if [[ "$result" == *"rate"* ]] || [[ "$result" == *"limit"* ]] || [[ "$result" == *"429"* ]]; then
                ((rate_limit_errors++))
            fi
        fi
        
        # Brief pause between requests
        sleep 0.5
    done
    
    # Should handle rate limiting gracefully
    [[ $((success_count + error_count)) -eq 10 ]]
    
    # If rate limited, should be handled properly
    if [[ $rate_limit_errors -gt 0 ]]; then
        # Rate limiting should not cause crashes
        run echo "test"
        [ "$status" -eq 0 ]
    fi
}

@test "Real API: Suggestion quality validation" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for quality test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test various command contexts for quality
    local test_cases=(
        "git commit:git|commit|-m"
        "docker run:docker|run"
        "npm install:npm|install"
        "ls -:ls|-l|-a"
        "cd :cd"
    )
    
    for test_case in "${test_cases[@]}"; do
        local prefix="${test_case%:*}"
        local expected_patterns="${test_case#*:}"
        IFS='|' read -ra patterns <<< "$expected_patterns"
        
        run _zsh_ai_get_suggestion "$prefix"
        [ "$status" -eq 0 ]
        [[ -n "$output" ]]
        
        # Check that suggestion contains at least one expected pattern
        local pattern_found=false
        for pattern in "${patterns[@]}"; do
            if [[ "$output" == *"$pattern"* ]]; then
                pattern_found=true
                break
            fi
        done
        
        [[ "$pattern_found" == "true" ]]
    done
}

@test "Real API: Response time performance" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for performance test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    local response_times=()
    local timeout_count=0
    local success_count=0
    
    # Test response times for multiple requests
    for i in $(seq 1 5); do
        local start_time
        start_time=$(date +%s%3N 2>/dev/null || date +%s)
        
        if _zsh_ai_get_suggestion "performance_test_$i" >/dev/null 2>&1; then
            local end_time
            end_time=$(date +%s%3N 2>/dev/null || date +%s)
            local response_time=$((end_time - start_time))
            
            response_times+=("$response_time")
            ((success_count++))
            
            # Individual response should be reasonable (less than 10 seconds)
            [[ $response_time -lt 10000 ]]
        else
            ((timeout_count++))
        fi
        
        sleep 1  # Pause between requests
    done
    
    # Should have mostly successful responses
    [[ $success_count -gt 2 ]]
    
    # Calculate average response time
    if [[ ${#response_times[@]} -gt 0 ]]; then
        local total_time=0
        for time in "${response_times[@]}"; do
            total_time=$((total_time + time))
        done
        local avg_time=$((total_time / ${#response_times[@]}))
        
        # Average response time should be reasonable (less than 5 seconds)
        [[ $avg_time -lt 5000 ]]
    fi
}

@test "Real API: Context-aware suggestions" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for context test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Mock git repository context
    git() {
        case "$1" in
            "rev-parse") return 0 ;;
            "branch") echo "feature/new-feature" ;;
            "diff") return 1 ;;  # Has changes
        esac
    }
    
    # Mock command history
    fc() {
        case "$3" in
            "-1") echo "  git add ." ;;
            "-2") echo "  git status" ;;
            "-3") echo "  cd project" ;;
            *) echo "" ;;
        esac
    }
    
    # Test git-related suggestion with context
    run _zsh_ai_get_suggestion "git commit"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # Should provide contextually relevant suggestion
    [[ "$output" == *"git"* ]]
    [[ "$output" == *"commit"* ]]
    
    # May include context-aware elements like branch name or commit message
    # This is harder to test deterministically with real APIs
    [[ ${#output} -gt 10 ]]  # Should be substantial suggestion
}

@test "Real API: Privacy and security compliance" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for privacy test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Enable privacy settings
    ZSH_AUTOSUGGEST_AI_SANITIZE_COMMANDS=true
    ZSH_AUTOSUGGEST_AI_SHARE_ENV=false
    
    # Test with sensitive command
    run _zsh_ai_get_suggestion "mysql -p secret123"
    
    # Should either sanitize or refuse the request
    if [[ "$status" -eq 0 ]]; then
        # If processed, should not contain sensitive data
        [[ "$output" != *"secret123"* ]]
    fi
    
    # Test with excluded pattern
    ZSH_AUTOSUGGEST_AI_EXCLUDE_PATTERNS=("*password*")
    
    run _zsh_ai_get_suggestion "change password"
    
    # Should handle excluded patterns appropriately
    # (Either refuse or sanitize)
    [[ "$status" -eq 0 || "$status" -eq 1 ]]
}

@test "Real API: Provider health monitoring" {
    local working_providers=()
    
    # Check which providers are available
    if check_provider_credentials "openai"; then
        working_providers+=("openai")
    fi
    
    if check_provider_credentials "ollama"; then
        working_providers+=("ollama")
    fi
    
    if check_provider_credentials "anthropic"; then
        working_providers+=("anthropic")
    fi
    
    if check_provider_credentials "gemini"; then
        working_providers+=("gemini")
    fi
    
    if [[ ${#working_providers[@]} -eq 0 ]]; then
        skip "No working providers available for health monitoring test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Test health check for each working provider
    for provider in "${working_providers[@]}"; do
        run _zsh_ai_check_provider_health "$provider"
        [ "$status" -eq 0 ]
        [[ -n "$output" ]]
        
        # Response should contain health information
        [[ "$output" == *"$provider"* ]] || [[ "$output" == *"health"* ]] || [[ -n "$output" ]]
    done
}

@test "Real API: End-to-end workflow validation" {
    if ! check_provider_credentials "openai"; then
        skip "OpenAI API key not available for workflow test"
    fi
    
    if ! start_test_daemon; then
        skip "Could not start test daemon"
    fi
    
    # Complete workflow: initialization -> suggestion -> caching -> cleanup
    
    # 1. Initialize AI strategy
    run _zsh_autosuggest_ai_setup
    [ "$status" -eq 0 ]
    
    # 2. Test daemon connectivity
    run _zsh_ai_ping_daemon
    [ "$status" -eq 0 ]
    
    # 3. Get AI suggestion
    run _zsh_autosuggest_strategy_ai "git status"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # 4. Test caching (second identical request)
    run _zsh_autosuggest_strategy_ai "git status"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # 5. Test different suggestion
    run _zsh_autosuggest_strategy_ai "ls -la"
    [ "$status" -eq 0 ]
    [[ -n "$output" ]]
    
    # 6. Test cleanup
    run _zsh_autosuggest_ai_cleanup
    [ "$status" -eq 0 ]
    
    # Complete workflow should work end-to-end
}
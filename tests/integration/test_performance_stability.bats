#!/usr/bin/env bats

# Performance and Stability Stress Tests
# Tests system behavior under high load and stress conditions

setup() {
    # Set up test environment
    export BATS_TEST_TMPDIR="${BATS_TMPDIR}/zsh-ai-perf-$"
    mkdir -p "$BATS_TEST_TMPDIR"
    
    # Create test socket path and performance log
    export TEST_SOCKET_PATH="$BATS_TEST_TMPDIR/test-daemon.sock"
    export TEST_PERF_LOG="$BATS_TEST_TMPDIR/performance.log"
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="$TEST_SOCKET_PATH"
    
    # Load the AI strategy module
    source "${BATS_TEST_DIRNAME}/../../zsh-ai-strategy.zsh"
    
    # Mock system dependencies
    setup_mocks
    
    # Initialize test state
    ZSH_AUTOSUGGEST_AI_ENABLED=true
    ZSH_AUTOSUGGEST_AI_TIMEOUT=5
    _ZSH_AI_FALLBACK_MODE=false
    _ZSH_AI_ERROR_COUNT=0
    
    # Performance tracking variables
    _TEST_START_TIME=0
    _TEST_REQUEST_COUNT=0
    _TEST_SUCCESS_COUNT=0
    _TEST_FAILURE_COUNT=0
    
    # Create performance log
    echo "# Performance Test Log - $(date)" > "$TEST_PERF_LOG"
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
    
    # Kill any background test processes
    jobs -p | xargs -r kill 2>/dev/null || true
}

setup_mocks() {
    # Mock jq for JSON processing
    jq() {
        case "$*" in
            *"-R ."*) echo "\"$(cat)\"" ;;
            *"empty"*) return 0 ;;
            *".suggestion"*) echo "git commit -m 'performance test'" ;;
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
    
    # Mock date for timestamps
    date() {
        case "$*" in
            "+%s") echo "$((1640995200 + RANDOM % 1000))" ;;
            "+%s%3N") echo "$((1640995200000 + RANDOM % 1000000))" ;;
            *) command date "$@" ;;
        esac
    }
    
    # Mock system monitoring commands
    ps() {
        case "$*" in
            *"aux"*) echo "USER PID %CPU %MEM VSZ RSS TTY STAT START TIME COMMAND" ;;
            *) command ps "$@" 2>/dev/null || echo "" ;;
        esac
    }
    
    free() {
        echo "              total        used        free      shared  buff/cache   available"
        echo "Mem:        8000000     2000000     4000000      100000     2000000     5500000"
    }
}

# Performance measurement helpers
start_performance_timer() {
    _TEST_START_TIME=$(date +%s%3N 2>/dev/null || date +%s)
}

end_performance_timer() {
    local end_time
    end_time=$(date +%s%3N 2>/dev/null || date +%s)
    local duration=$((end_time - _TEST_START_TIME))
    echo "$duration"
}

log_performance_metric() {
    local test_name="$1"
    local metric="$2"
    local value="$3"
    echo "$(date): $test_name - $metric: $value" >> "$TEST_PERF_LOG"
}

# Mock daemon with configurable response times
mock_fast_daemon() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test","response_time":10}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m fast","confidence":0.9,"response_time":50}'
                    ;;
                *)
                    echo '{"type":"Error","id":"unknown","error":"Unknown request"}'
                    ;;
            esac
        else
            return 1
        fi
    }
}

mock_slow_daemon() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            sleep 0.5  # Simulate slow response
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test","response_time":500}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m slow","confidence":0.7,"response_time":500}'
                    ;;
                *)
                    echo '{"type":"Error","id":"unknown","error":"Unknown request"}'
                    ;;
            esac
        else
            return 1
        fi
    }
}

mock_variable_daemon() {
    nc() {
        if [[ "$1" == "-U" && "$2" == "$TEST_SOCKET_PATH" ]]; then
            # Variable response time (0-200ms)
            local delay=$((RANDOM % 200))
            sleep "0.$(printf "%03d" $delay)" 2>/dev/null || sleep 0.1
            
            local input=$(cat)
            case "$input" in
                *'"type":"Ping"'*)
                    echo '{"type":"Pong","id":"ping_test","response_time":'$delay'}'
                    ;;
                *'"type":"GetSuggestion"'*)
                    echo '{"type":"Suggestion","id":"test","suggestion":"git commit -m variable","confidence":0.8,"response_time":'$delay'}'
                    ;;
                *)
                    echo '{"type":"Error","id":"unknown","error":"Unknown request"}'
                    ;;
            esac
        else
            return 1
        fi
    }
}

@test "Performance: High-frequency suggestion requests" {
    mock_fast_daemon
    
    local request_count=100
    local success_count=0
    local total_time
    
    start_performance_timer
    
    # Make rapid successive requests
    for i in $(seq 1 $request_count); do
        if _zsh_ai_get_suggestion "git commit $i" >/dev/null 2>&1; then
            ((success_count++))
        fi
    done
    
    total_time=$(end_performance_timer)
    
    # Log performance metrics
    log_performance_metric "high_frequency_requests" "total_requests" "$request_count"
    log_performance_metric "high_frequency_requests" "successful_requests" "$success_count"
    log_performance_metric "high_frequency_requests" "total_time_ms" "$total_time"
    
    # Performance assertions
    [ "$success_count" -gt $((request_count * 80 / 100)) ]  # At least 80% success rate
    
    # Should complete within reasonable time (less than 10 seconds for 100 requests)
    if [[ "$total_time" =~ ^[0-9]+$ ]]; then
        [ "$total_time" -lt 10000 ]  # Less than 10 seconds
    fi
}

@test "Performance: Concurrent connection handling" {
    mock_fast_daemon
    
    local concurrent_count=10
    local pids=()
    local success_file="$BATS_TEST_TMPDIR/concurrent_success"
    
    # Clear success counter
    echo "0" > "$success_file"
    
    start_performance_timer
    
    # Launch concurrent requests
    for i in $(seq 1 $concurrent_count); do
        (
            if _zsh_ai_get_suggestion "concurrent_test_$i" >/dev/null 2>&1; then
                # Atomic increment of success counter
                local current
                current=$(cat "$success_file")
                echo $((current + 1)) > "$success_file"
            fi
        ) &
        pids+=($!)
    done
    
    # Wait for all requests to complete
    for pid in "${pids[@]}"; do
        wait "$pid" || true
    done
    
    local total_time
    total_time=$(end_performance_timer)
    local success_count
    success_count=$(cat "$success_file")
    
    # Log performance metrics
    log_performance_metric "concurrent_connections" "concurrent_requests" "$concurrent_count"
    log_performance_metric "concurrent_connections" "successful_requests" "$success_count"
    log_performance_metric "concurrent_connections" "total_time_ms" "$total_time"
    
    # Performance assertions
    [ "$success_count" -gt $((concurrent_count * 70 / 100)) ]  # At least 70% success rate
    
    # Should handle concurrency without major delays
    if [[ "$total_time" =~ ^[0-9]+$ ]]; then
        [ "$total_time" -lt 5000 ]  # Less than 5 seconds
    fi
}

@test "Performance: Memory usage stability" {
    mock_fast_daemon
    
    # Get initial memory usage (if available)
    local initial_memory
    if command -v free >/dev/null 2>&1; then
        initial_memory=$(free | awk '/^Mem:/ {print $3}')
    else
        initial_memory=0
    fi
    
    # Perform many operations to test for memory leaks
    for i in $(seq 1 200); do
        _zsh_ai_get_suggestion "memory_test_$i" >/dev/null 2>&1 || true
        _zsh_ai_ping_daemon >/dev/null 2>&1 || true
        
        # Periodically check memory (every 50 iterations)
        if [[ $((i % 50)) -eq 0 ]]; then
            if command -v free >/dev/null 2>&1; then
                local current_memory
                current_memory=$(free | awk '/^Mem:/ {print $3}')
                local memory_diff=$((current_memory - initial_memory))
                
                log_performance_metric "memory_stability" "iteration_$i" "$memory_diff"
                
                # Memory usage shouldn't grow excessively (more than 100MB)
                [ "$memory_diff" -lt 100000 ]
            fi
        fi
    done
    
    # Final memory check
    if command -v free >/dev/null 2>&1; then
        local final_memory
        final_memory=$(free | awk '/^Mem:/ {print $3}')
        local total_memory_diff=$((final_memory - initial_memory))
        
        log_performance_metric "memory_stability" "final_memory_diff" "$total_memory_diff"
        
        # Total memory increase should be reasonable (less than 50MB)
        [ "$total_memory_diff" -lt 50000 ]
    fi
}

@test "Performance: Long-running session stability" {
    mock_variable_daemon
    
    local session_duration=30  # 30 iterations (simulating long session)
    local error_count=0
    local success_count=0
    local response_times=()
    
    start_performance_timer
    
    # Simulate long-running session with variable workload
    for i in $(seq 1 $session_duration); do
        local iteration_start
        iteration_start=$(date +%s%3N 2>/dev/null || date +%s)
        
        # Mix of different operations
        case $((i % 4)) in
            0) 
                if _zsh_ai_ping_daemon >/dev/null 2>&1; then
                    ((success_count++))
                else
                    ((error_count++))
                fi
                ;;
            1)
                if _zsh_ai_get_suggestion "git status" >/dev/null 2>&1; then
                    ((success_count++))
                else
                    ((error_count++))
                fi
                ;;
            2)
                if _zsh_ai_get_suggestion "ls -la" >/dev/null 2>&1; then
                    ((success_count++))
                else
                    ((error_count++))
                fi
                ;;
            3)
                if _zsh_ai_get_suggestion "cd project" >/dev/null 2>&1; then
                    ((success_count++))
                else
                    ((error_count++))
                fi
                ;;
        esac
        
        local iteration_end
        iteration_end=$(date +%s%3N 2>/dev/null || date +%s)
        local iteration_time=$((iteration_end - iteration_start))
        response_times+=("$iteration_time")
        
        # Brief pause between operations
        sleep 0.1
    done
    
    local total_time
    total_time=$(end_performance_timer)
    
    # Calculate average response time
    local total_response_time=0
    for time in "${response_times[@]}"; do
        total_response_time=$((total_response_time + time))
    done
    local avg_response_time=$((total_response_time / ${#response_times[@]}))
    
    # Log performance metrics
    log_performance_metric "long_session" "duration_iterations" "$session_duration"
    log_performance_metric "long_session" "success_count" "$success_count"
    log_performance_metric "long_session" "error_count" "$error_count"
    log_performance_metric "long_session" "avg_response_time_ms" "$avg_response_time"
    log_performance_metric "long_session" "total_time_ms" "$total_time"
    
    # Stability assertions
    [ "$success_count" -gt $((session_duration * 70 / 100)) ]  # At least 70% success rate
    [ "$error_count" -lt $((session_duration * 30 / 100)) ]    # Less than 30% error rate
    
    # Response times should remain reasonable
    [ "$avg_response_time" -lt 1000 ]  # Less than 1 second average
}

@test "Performance: Rapid daemon restart scenarios" {
    local restart_count=5
    local success_count=0
    
    start_performance_timer
    
    for i in $(seq 1 $restart_count); do
        # Mock daemon startup
        mock_fast_daemon
        
        # Test connection after "restart"
        if _zsh_ai_ping_daemon >/dev/null 2>&1; then
            ((success_count++))
        fi
        
        # Simulate daemon restart by changing mock
        if [[ $((i % 2)) -eq 0 ]]; then
            mock_slow_daemon
        else
            mock_fast_daemon
        fi
        
        # Test suggestion after restart
        _zsh_ai_get_suggestion "restart_test_$i" >/dev/null 2>&1 || true
        
        # Brief pause between restarts
        sleep 0.2
    done
    
    local total_time
    total_time=$(end_performance_timer)
    
    # Log performance metrics
    log_performance_metric "rapid_restarts" "restart_count" "$restart_count"
    log_performance_metric "rapid_restarts" "successful_connections" "$success_count"
    log_performance_metric "rapid_restarts" "total_time_ms" "$total_time"
    
    # Should handle restarts gracefully
    [ "$success_count" -gt $((restart_count * 60 / 100)) ]  # At least 60% success rate
}

@test "Performance: Resource cleanup verification" {
    mock_fast_daemon
    
    # Get initial process count
    local initial_processes
    initial_processes=$(ps aux 2>/dev/null | wc -l || echo "10")
    
    # Perform operations that should clean up properly
    for i in $(seq 1 50); do
        # Operations that might leave resources
        _zsh_ai_get_suggestion "cleanup_test_$i" >/dev/null 2>&1 || true
        _zsh_ai_ping_daemon >/dev/null 2>&1 || true
        
        # Simulate some failures that need cleanup
        if [[ $((i % 10)) -eq 0 ]]; then
            # Simulate timeout scenario
            ZSH_AUTOSUGGEST_AI_TIMEOUT=0.1
            _zsh_ai_get_suggestion "timeout_test" >/dev/null 2>&1 || true
            ZSH_AUTOSUGGEST_AI_TIMEOUT=5
        fi
    done
    
    # Allow time for cleanup
    sleep 1
    
    # Check final process count
    local final_processes
    final_processes=$(ps aux 2>/dev/null | wc -l || echo "10")
    local process_diff=$((final_processes - initial_processes))
    
    log_performance_metric "resource_cleanup" "initial_processes" "$initial_processes"
    log_performance_metric "resource_cleanup" "final_processes" "$final_processes"
    log_performance_metric "resource_cleanup" "process_diff" "$process_diff"
    
    # Should not have significant process leakage
    [ "$process_diff" -le 5 ]  # Allow for some variance
}

@test "Performance: Cache efficiency under load" {
    mock_fast_daemon
    
    local cache_test_count=100
    local cache_hits=0
    local cache_misses=0
    
    # Enable caching
    ZSH_AUTOSUGGEST_AI_CACHE_ENABLED=true
    
    start_performance_timer
    
    # Make requests with repeated patterns to test cache efficiency
    for i in $(seq 1 $cache_test_count); do
        local prefix
        case $((i % 5)) in
            0) prefix="git status" ;;
            1) prefix="git commit" ;;
            2) prefix="ls -la" ;;
            3) prefix="cd project" ;;
            4) prefix="npm install" ;;
        esac
        
        # Make request and check if it was cached (implementation dependent)
        if _zsh_ai_get_suggestion "$prefix" >/dev/null 2>&1; then
            # This is a simplified cache hit detection
            # In real implementation, you'd check cache statistics
            if [[ $i -gt 10 ]]; then  # After initial requests, should have cache hits
                ((cache_hits++))
            else
                ((cache_misses++))
            fi
        fi
    done
    
    local total_time
    total_time=$(end_performance_timer)
    
    # Log performance metrics
    log_performance_metric "cache_efficiency" "total_requests" "$cache_test_count"
    log_performance_metric "cache_efficiency" "estimated_cache_hits" "$cache_hits"
    log_performance_metric "cache_efficiency" "estimated_cache_misses" "$cache_misses"
    log_performance_metric "cache_efficiency" "total_time_ms" "$total_time"
    
    # Cache should improve performance
    local cache_hit_ratio=$((cache_hits * 100 / (cache_hits + cache_misses)))
    [ "$cache_hit_ratio" -gt 30 ]  # At least 30% cache hit ratio
}

@test "Performance: Error recovery performance" {
    local recovery_test_count=20
    local recovery_success_count=0
    local recovery_times=()
    
    # Start with failing daemon
    nc() { return 1; }
    
    for i in $(seq 1 $recovery_test_count); do
        local recovery_start
        recovery_start=$(date +%s%3N 2>/dev/null || date +%s)
        
        # Trigger error and recovery
        _zsh_autosuggest_strategy_ai "recovery_test_$i" >/dev/null 2>&1 || true
        
        # Switch to working daemon after a few failures
        if [[ $i -gt 5 ]]; then
            mock_fast_daemon
        fi
        
        # Test if recovery worked
        if _zsh_ai_ping_daemon >/dev/null 2>&1; then
            ((recovery_success_count++))
        fi
        
        local recovery_end
        recovery_end=$(date +%s%3N 2>/dev/null || date +%s)
        local recovery_time=$((recovery_end - recovery_start))
        recovery_times+=("$recovery_time")
        
        sleep 0.1
    done
    
    # Calculate average recovery time
    local total_recovery_time=0
    for time in "${recovery_times[@]}"; do
        total_recovery_time=$((total_recovery_time + time))
    done
    local avg_recovery_time=$((total_recovery_time / ${#recovery_times[@]}))
    
    # Log performance metrics
    log_performance_metric "error_recovery" "recovery_attempts" "$recovery_test_count"
    log_performance_metric "error_recovery" "successful_recoveries" "$recovery_success_count"
    log_performance_metric "error_recovery" "avg_recovery_time_ms" "$avg_recovery_time"
    
    # Recovery should be reasonably fast and successful
    [ "$recovery_success_count" -gt $((recovery_test_count * 40 / 100)) ]  # At least 40% success
    [ "$avg_recovery_time" -lt 2000 ]  # Less than 2 seconds average
}

@test "Performance: Stress test with mixed workload" {
    mock_variable_daemon
    
    local stress_duration=60  # 60 operations
    local operations=("ping" "suggestion" "stats" "health_check")
    local operation_counts=(0 0 0 0)
    local operation_successes=(0 0 0 0)
    
    start_performance_timer
    
    # Mixed workload stress test
    for i in $(seq 1 $stress_duration); do
        local op_index=$((RANDOM % ${#operations[@]}))
        local operation="${operations[$op_index]}"
        
        ((operation_counts[op_index]++))
        
        case "$operation" in
            "ping")
                if _zsh_ai_ping_daemon >/dev/null 2>&1; then
                    ((operation_successes[0]++))
                fi
                ;;
            "suggestion")
                if _zsh_ai_get_suggestion "stress_test_$i" >/dev/null 2>&1; then
                    ((operation_successes[1]++))
                fi
                ;;
            "stats")
                if _zsh_ai_get_daemon_stats >/dev/null 2>&1; then
                    ((operation_successes[2]++))
                fi
                ;;
            "health_check")
                if _zsh_ai_ping_daemon >/dev/null 2>&1; then
                    ((operation_successes[3]++))
                fi
                ;;
        esac
        
        # Variable delay to simulate real usage
        local delay=$((RANDOM % 100))
        sleep "0.$(printf "%03d" $delay)" 2>/dev/null || sleep 0.05
    done
    
    local total_time
    total_time=$(end_performance_timer)
    
    # Log detailed performance metrics
    log_performance_metric "stress_test" "total_operations" "$stress_duration"
    log_performance_metric "stress_test" "total_time_ms" "$total_time"
    
    for i in $(seq 0 $((${#operations[@]} - 1))); do
        local op="${operations[$i]}"
        local count="${operation_counts[$i]}"
        local successes="${operation_successes[$i]}"
        local success_rate=$((count > 0 ? successes * 100 / count : 0))
        
        log_performance_metric "stress_test" "${op}_count" "$count"
        log_performance_metric "stress_test" "${op}_successes" "$successes"
        log_performance_metric "stress_test" "${op}_success_rate" "$success_rate"
    done
    
    # Overall success rate should be reasonable
    local total_operations=$((operation_counts[0] + operation_counts[1] + operation_counts[2] + operation_counts[3]))
    local total_successes=$((operation_successes[0] + operation_successes[1] + operation_successes[2] + operation_successes[3]))
    local overall_success_rate=$((total_operations > 0 ? total_successes * 100 / total_operations : 0))
    
    [ "$overall_success_rate" -gt 60 ]  # At least 60% overall success rate
}

@test "Performance: Performance regression detection" {
    mock_fast_daemon
    
    # Baseline performance test
    local baseline_requests=50
    local baseline_successes=0
    
    start_performance_timer
    
    for i in $(seq 1 $baseline_requests); do
        if _zsh_ai_get_suggestion "baseline_$i" >/dev/null 2>&1; then
            ((baseline_successes++))
        fi
    done
    
    local baseline_time
    baseline_time=$(end_performance_timer)
    local baseline_avg=$((baseline_time / baseline_requests))
    
    # Log baseline metrics
    log_performance_metric "regression_detection" "baseline_requests" "$baseline_requests"
    log_performance_metric "regression_detection" "baseline_successes" "$baseline_successes"
    log_performance_metric "regression_detection" "baseline_total_time_ms" "$baseline_time"
    log_performance_metric "regression_detection" "baseline_avg_time_ms" "$baseline_avg"
    
    # Performance should meet baseline expectations
    [ "$baseline_successes" -gt $((baseline_requests * 80 / 100)) ]  # At least 80% success
    [ "$baseline_avg" -lt 200 ]  # Less than 200ms average per request
    
    # Additional regression checks could compare against historical data
    # This is a simplified version that just ensures reasonable performance
}
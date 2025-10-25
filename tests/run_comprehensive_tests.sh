#!/bin/bash

# Comprehensive Test Runner for Shell-Daemon Integration
# Runs all integration tests for task 17 verification

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TEST_RESULTS_DIR="${SCRIPT_DIR}/results"
INTEGRATION_TEST_DIR="${SCRIPT_DIR}/integration"

# Create test directories
mkdir -p "$TEST_RESULTS_DIR"

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# Function to check if bats is available
check_bats_availability() {
    if ! command -v bats >/dev/null 2>&1; then
        print_status "$RED" "❌ Bats testing framework not found"
        print_status "$YELLOW" "Please install bats-core: https://github.com/bats-core/bats-core"
        print_status "$YELLOW" "On Ubuntu/Debian: sudo apt-get install bats"
        print_status "$YELLOW" "On macOS: brew install bats-core"
        return 1
    fi
    return 0
}

# Function to run shell-daemon communication tests
run_communication_tests() {
    print_status "$BLUE" "Running shell-daemon communication tests..."
    
    local test_file="$INTEGRATION_TEST_DIR/test_shell_daemon_communication.bats"
    local result_file="$TEST_RESULTS_DIR/communication_results.tap"
    
    if [[ -f "$test_file" ]]; then
        if bats --tap "$test_file" > "$result_file" 2>&1; then
            print_status "$GREEN" "✓ Shell-daemon communication tests passed"
            return 0
        else
            print_status "$RED" "✗ Shell-daemon communication tests failed"
            print_status "$YELLOW" "Check results in: $result_file"
            return 1
        fi
    else
        print_status "$YELLOW" "⚠ Communication test file not found: $test_file"
        return 1
    fi
}

# Function to run error detection and reporting tests
run_error_detection_tests() {
    print_status "$BLUE" "Running error detection and reporting tests..."
    
    local test_file="$INTEGRATION_TEST_DIR/test_error_detection_reporting.bats"
    local result_file="$TEST_RESULTS_DIR/error_detection_results.tap"
    
    if [[ -f "$test_file" ]]; then
        if bats --tap "$test_file" > "$result_file" 2>&1; then
            print_status "$GREEN" "✓ Error detection and reporting tests passed"
            return 0
        else
            print_status "$RED" "✗ Error detection and reporting tests failed"
            print_status "$YELLOW" "Check results in: $result_file"
            return 1
        fi
    else
        print_status "$YELLOW" "⚠ Error detection test file not found: $test_file"
        return 1
    fi
}

# Function to run performance and stability tests
run_performance_tests() {
    print_status "$BLUE" "Running performance and stability tests..."
    
    local test_file="$INTEGRATION_TEST_DIR/test_performance_stability.bats"
    local result_file="$TEST_RESULTS_DIR/performance_results.tap"
    
    if [[ -f "$test_file" ]]; then
        if bats --tap "$test_file" > "$result_file" 2>&1; then
            print_status "$GREEN" "✓ Performance and stability tests passed"
            return 0
        else
            print_status "$RED" "✗ Performance and stability tests failed"
            print_status "$YELLOW" "Check results in: $result_file"
            return 1
        fi
    else
        print_status "$YELLOW" "⚠ Performance test file not found: $test_file"
        return 1
    fi
}

# Function to run real AI provider tests
run_real_provider_tests() {
    print_status "$BLUE" "Running real AI provider integration tests..."
    
    local test_file="$INTEGRATION_TEST_DIR/test_real_ai_providers.bats"
    local result_file="$TEST_RESULTS_DIR/real_providers_results.tap"
    
    # Check if real API tests should be skipped
    if [[ "$SKIP_REAL_API_TESTS" == "true" ]]; then
        print_status "$YELLOW" "⚠ Real API tests skipped (SKIP_REAL_API_TESTS=true)"
        return 0
    fi
    
    # Check for API credentials
    local has_credentials=false
    if [[ -n "$OPENAI_API_KEY" && "$OPENAI_API_KEY" != "test-key" ]]; then
        has_credentials=true
    elif [[ -n "$ANTHROPIC_API_KEY" && "$ANTHROPIC_API_KEY" != "test-key" ]]; then
        has_credentials=true
    elif [[ -n "$GEMINI_API_KEY" && "$GEMINI_API_KEY" != "test-key" ]]; then
        has_credentials=true
    elif command -v curl >/dev/null 2>&1 && curl -s "http://localhost:11434/api/tags" >/dev/null 2>&1; then
        has_credentials=true
    fi
    
    if [[ "$has_credentials" == "false" ]]; then
        print_status "$YELLOW" "⚠ No API credentials found, skipping real provider tests"
        print_status "$YELLOW" "  Set OPENAI_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY, or run local Ollama"
        return 0
    fi
    
    if [[ -f "$test_file" ]]; then
        if bats --tap "$test_file" > "$result_file" 2>&1; then
            print_status "$GREEN" "✓ Real AI provider tests passed"
            return 0
        else
            print_status "$RED" "✗ Real AI provider tests failed"
            print_status "$YELLOW" "Check results in: $result_file"
            return 1
        fi
    else
        print_status "$YELLOW" "⚠ Real provider test file not found: $test_file"
        return 1
    fi
}

# Function to run regression tests
run_regression_tests() {
    print_status "$BLUE" "Running regression tests for shell integration..."
    
    local test_file="$INTEGRATION_TEST_DIR/test_regression_shell_integration.bats"
    local result_file="$TEST_RESULTS_DIR/regression_results.tap"
    
    if [[ -f "$test_file" ]]; then
        if bats --tap "$test_file" > "$result_file" 2>&1; then
            print_status "$GREEN" "✓ Regression tests passed"
            return 0
        else
            print_status "$RED" "✗ Regression tests failed"
            print_status "$YELLOW" "Check results in: $result_file"
            return 1
        fi
    else
        print_status "$YELLOW" "⚠ Regression test file not found: $test_file"
        return 1
    fi
}

# Function to generate comprehensive test report
generate_comprehensive_report() {
    print_status "$BLUE" "Generating comprehensive test report..."
    
    local report_file="$TEST_RESULTS_DIR/comprehensive_test_report.html"
    local summary_file="$TEST_RESULTS_DIR/test_summary.txt"
    
    # Count results from TAP files
    local total_tests=0
    local passed_tests=0
    local failed_tests=0
    local skipped_tests=0
    
    for tap_file in "$TEST_RESULTS_DIR"/*.tap; do
        if [[ -f "$tap_file" ]]; then
            local file_total
            file_total=$(grep -c "^ok\|^not ok" "$tap_file" 2>/dev/null || echo "0")
            local file_passed
            file_passed=$(grep -c "^ok" "$tap_file" 2>/dev/null || echo "0")
            local file_failed
            file_failed=$(grep -c "^not ok" "$tap_file" 2>/dev/null || echo "0")
            local file_skipped
            file_skipped=$(grep -c "# SKIP" "$tap_file" 2>/dev/null || echo "0")
            
            total_tests=$((total_tests + file_total))
            passed_tests=$((passed_tests + file_passed))
            failed_tests=$((failed_tests + file_failed))
            skipped_tests=$((skipped_tests + file_skipped))
        fi
    done
    
    # Generate summary
    cat > "$summary_file" << EOF
Comprehensive Shell-Daemon Integration Test Summary
==================================================

Test Results:
  Total Tests: $total_tests
  Passed: $passed_tests
  Failed: $failed_tests
  Skipped: $skipped_tests
  Success Rate: $(( total_tests > 0 ? passed_tests * 100 / total_tests : 0 ))%

Test Categories:
  1. Shell-Daemon Communication: $(test -f "$TEST_RESULTS_DIR/communication_results.tap" && echo "✓ Completed" || echo "⚠ Not run")
  2. Error Detection & Reporting: $(test -f "$TEST_RESULTS_DIR/error_detection_results.tap" && echo "✓ Completed" || echo "⚠ Not run")
  3. Performance & Stability: $(test -f "$TEST_RESULTS_DIR/performance_results.tap" && echo "✓ Completed" || echo "⚠ Not run")
  4. Real AI Provider Integration: $(test -f "$TEST_RESULTS_DIR/real_providers_results.tap" && echo "✓ Completed" || echo "⚠ Skipped/Not run")
  5. Regression Testing: $(test -f "$TEST_RESULTS_DIR/regression_results.tap" && echo "✓ Completed" || echo "⚠ Not run")

Environment:
  Date: $(date)
  System: $(uname -s) $(uname -r)
  Shell: ${SHELL:-unknown}
  Bats Version: $(bats --version 2>/dev/null || echo "unknown")
  
Test Files Location: $TEST_RESULTS_DIR
EOF
    
    # Generate HTML report
    cat > "$report_file" << EOF
<!DOCTYPE html>
<html>
<head>
    <title>Comprehensive Shell-Daemon Integration Test Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .header { background-color: #f0f0f0; padding: 20px; border-radius: 5px; margin-bottom: 20px; }
        .section { margin: 20px 0; padding: 15px; border: 1px solid #ddd; border-radius: 5px; }
        .pass { color: green; font-weight: bold; }
        .fail { color: red; font-weight: bold; }
        .skip { color: orange; font-weight: bold; }
        .warn { color: orange; }
        pre { background-color: #f5f5f5; padding: 10px; border-radius: 3px; overflow-x: auto; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
    </style>
</head>
<body>
    <div class="header">
        <h1>Comprehensive Shell-Daemon Integration Test Report</h1>
        <p><strong>Generated:</strong> $(date)</p>
        <p><strong>Task:</strong> 17. Comprehensive shell-daemon integration testing and verification</p>
    </div>
    
    <div class="section">
        <h2>Test Summary</h2>
        <table>
            <tr><th>Metric</th><th>Value</th></tr>
            <tr><td>Total Tests</td><td>$total_tests</td></tr>
            <tr><td>Passed</td><td class="pass">$passed_tests</td></tr>
            <tr><td>Failed</td><td class="fail">$failed_tests</td></tr>
            <tr><td>Skipped</td><td class="skip">$skipped_tests</td></tr>
            <tr><td>Success Rate</td><td>$(( total_tests > 0 ? passed_tests * 100 / total_tests : 0 ))%</td></tr>
        </table>
    </div>
    
    <div class="section">
        <h2>Test Categories</h2>
        <ul>
            <li><strong>17.1 Shell-Daemon Communication:</strong> $(test -f "$TEST_RESULTS_DIR/communication_results.tap" && echo '<span class="pass">✓ Completed</span>' || echo '<span class="warn">⚠ Not run</span>')</li>
            <li><strong>17.2 Error Detection & Reporting:</strong> $(test -f "$TEST_RESULTS_DIR/error_detection_results.tap" && echo '<span class="pass">✓ Completed</span>' || echo '<span class="warn">⚠ Not run</span>')</li>
            <li><strong>17.3 Performance & Stability:</strong> $(test -f "$TEST_RESULTS_DIR/performance_results.tap" && echo '<span class="pass">✓ Completed</span>' || echo '<span class="warn">⚠ Not run</span>')</li>
            <li><strong>17.4 Real AI Provider Integration:</strong> $(test -f "$TEST_RESULTS_DIR/real_providers_results.tap" && echo '<span class="pass">✓ Completed</span>' || echo '<span class="skip">⚠ Skipped/Not run</span>')</li>
            <li><strong>17.5 Regression Testing:</strong> $(test -f "$TEST_RESULTS_DIR/regression_results.tap" && echo '<span class="pass">✓ Completed</span>' || echo '<span class="warn">⚠ Not run</span>')</li>
        </ul>
    </div>
    
    <div class="section">
        <h2>Detailed Results</h2>
EOF
    
    # Add detailed results for each test file
    for tap_file in "$TEST_RESULTS_DIR"/*.tap; do
        if [[ -f "$tap_file" ]]; then
            local test_name
            test_name=$(basename "$tap_file" .tap)
            cat >> "$report_file" << EOF
        <h3>$test_name</h3>
        <pre>$(cat "$tap_file")</pre>
EOF
        fi
    done
    
    cat >> "$report_file" << EOF
    </div>
    
    <div class="section">
        <h2>Environment Information</h2>
        <ul>
            <li><strong>System:</strong> $(uname -s) $(uname -r)</li>
            <li><strong>Shell:</strong> ${SHELL:-unknown}</li>
            <li><strong>Bats Version:</strong> $(bats --version 2>/dev/null || echo "unknown")</li>
            <li><strong>Test Directory:</strong> $TEST_RESULTS_DIR</li>
        </ul>
    </div>
    
    <div class="section">
        <h2>Recommendations</h2>
        <ul>
            <li>Review failed tests and address any issues</li>
            <li>Ensure all test dependencies are installed</li>
            <li>Run tests regularly during development</li>
            <li>Update tests when adding new features</li>
        </ul>
    </div>
</body>
</html>
EOF
    
    print_status "$GREEN" "✓ Comprehensive test report generated:"
    print_status "$BLUE" "  Summary: $summary_file"
    print_status "$BLUE" "  HTML Report: $report_file"
    
    # Display summary
    cat "$summary_file"
}

# Main execution function
main() {
    local test_category="${1:-all}"
    local exit_code=0
    
    print_status "$BLUE" "Starting comprehensive shell-daemon integration tests..."
    print_status "$YELLOW" "Test results will be saved to: $TEST_RESULTS_DIR"
    
    # Check prerequisites
    if ! check_bats_availability; then
        exit 1
    fi
    
    # Run tests based on category
    case "$test_category" in
        "communication"|"17.1")
            run_communication_tests || exit_code=1
            ;;
        "error"|"17.2")
            run_error_detection_tests || exit_code=1
            ;;
        "performance"|"17.3")
            run_performance_tests || exit_code=1
            ;;
        "providers"|"17.4")
            run_real_provider_tests || exit_code=1
            ;;
        "regression"|"17.5")
            run_regression_tests || exit_code=1
            ;;
        "all"|*)
            run_communication_tests || exit_code=1
            run_error_detection_tests || exit_code=1
            run_performance_tests || exit_code=1
            run_real_provider_tests || exit_code=1
            run_regression_tests || exit_code=1
            ;;
    esac
    
    # Always generate comprehensive report
    generate_comprehensive_report
    
    if [[ $exit_code -eq 0 ]]; then
        print_status "$GREEN" "🎉 All comprehensive integration tests completed successfully!"
    else
        print_status "$RED" "❌ Some tests failed. Check the detailed results above."
    fi
    
    exit $exit_code
}

# Show usage if help requested
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    echo "Usage: $0 [test_category]"
    echo ""
    echo "Test categories:"
    echo "  all                Run all comprehensive tests (default)"
    echo "  communication|17.1 Run shell-daemon communication tests"
    echo "  error|17.2         Run error detection and reporting tests"
    echo "  performance|17.3   Run performance and stability tests"
    echo "  providers|17.4     Run real AI provider integration tests"
    echo "  regression|17.5    Run regression tests"
    echo ""
    echo "Environment variables:"
    echo "  SKIP_REAL_API_TESTS=true    Skip tests requiring real API credentials"
    echo "  OPENAI_API_KEY              OpenAI API key for real API tests"
    echo "  ANTHROPIC_API_KEY           Anthropic API key for real API tests"
    echo "  GEMINI_API_KEY              Google Gemini API key for real API tests"
    echo "  OLLAMA_BASE_URL             Ollama base URL (default: http://localhost:11434)"
    echo ""
    echo "Examples:"
    echo "  $0                          # Run all tests"
    echo "  $0 communication            # Run only communication tests"
    echo "  $0 17.1                     # Run subtask 17.1 tests"
    echo "  SKIP_REAL_API_TESTS=true $0 # Skip real API tests"
    exit 0
fi

# Run main function
main "$@"
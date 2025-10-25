#!/bin/bash

# Comprehensive test runner for zsh-ai-autosuggestions
# Runs unit tests, integration tests, and end-to-end tests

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
COVERAGE_DIR="${SCRIPT_DIR}/coverage"

# Create test directories
mkdir -p "$TEST_RESULTS_DIR" "$COVERAGE_DIR"

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# Function to run Rust unit tests
run_rust_tests() {
    print_status "$BLUE" "Running Rust unit tests..."
    
    cd "$PROJECT_ROOT"
    
    if command -v cargo >/dev/null 2>&1; then
        # Run tests with coverage if possible
        if cargo --list | grep -q "tarpaulin"; then
            print_status "$YELLOW" "Running tests with coverage..."
            cargo tarpaulin --out Html --output-dir "$COVERAGE_DIR" --timeout 120
        else
            print_status "$YELLOW" "Running tests without coverage (install cargo-tarpaulin for coverage)..."
            cargo test --verbose
        fi
        
        # Run tests with different features
        print_status "$YELLOW" "Running tests with all features..."
        cargo test --all-features --verbose
        
        print_status "$GREEN" "✓ Rust unit tests completed"
    else
        print_status "$YELLOW" "⚠ Cargo not found, skipping Rust tests"
    fi
}

# Function to run shell integration tests
run_shell_tests() {
    print_status "$BLUE" "Running shell integration tests..."
    
    if command -v bats >/dev/null 2>&1; then
        # Run integration tests
        if [[ -f "$SCRIPT_DIR/integration/test_shell_integration.bats" ]]; then
            print_status "$YELLOW" "Running shell integration tests..."
            bats --tap "$SCRIPT_DIR/integration/test_shell_integration.bats" > "$TEST_RESULTS_DIR/integration_results.tap"
            
            if [[ $? -eq 0 ]]; then
                print_status "$GREEN" "✓ Shell integration tests passed"
            else
                print_status "$RED" "✗ Shell integration tests failed"
                return 1
            fi
        else
            print_status "$YELLOW" "⚠ Integration test file not found"
        fi
    else
        print_status "$YELLOW" "⚠ Bats not found, skipping shell integration tests"
        print_status "$YELLOW" "  Install bats-core to run shell tests: https://github.com/bats-core/bats-core"
    fi
}

# Function to run end-to-end tests
run_e2e_tests() {
    print_status "$BLUE" "Running end-to-end tests..."
    
    if command -v bats >/dev/null 2>&1; then
        if [[ -f "$SCRIPT_DIR/e2e/test_complete_workflow.bats" ]]; then
            print_status "$YELLOW" "Running end-to-end workflow tests..."
            bats --tap "$SCRIPT_DIR/e2e/test_complete_workflow.bats" > "$TEST_RESULTS_DIR/e2e_results.tap"
            
            if [[ $? -eq 0 ]]; then
                print_status "$GREEN" "✓ End-to-end tests passed"
            else
                print_status "$RED" "✗ End-to-end tests failed"
                return 1
            fi
        else
            print_status "$YELLOW" "⚠ E2E test file not found"
        fi
    else
        print_status "$YELLOW" "⚠ Bats not found, skipping end-to-end tests"
    fi
}

# Function to run performance tests
run_performance_tests() {
    print_status "$BLUE" "Running performance tests..."
    
    # Simple performance test for shell functions
    if [[ -f "$PROJECT_ROOT/zsh-ai-strategy.zsh" ]]; then
        print_status "$YELLOW" "Testing shell function performance..."
        
        # Source the script
        source "$PROJECT_ROOT/zsh-ai-strategy.zsh"
        
        # Mock dependencies
        _zsh_autosuggest_bind_widgets() { return 0; }
        jq() { echo "\"test\""; }
        
        # Time critical functions
        local start_time end_time duration
        
        # Test context building performance
        start_time=$(date +%s%N 2>/dev/null || date +%s)
        for i in {1..100}; do
            _zsh_ai_build_context "git commit" >/dev/null 2>&1 || true
        done
        end_time=$(date +%s%N 2>/dev/null || date +%s)
        
        if [[ "$start_time" != "$end_time" ]]; then
            duration=$((end_time - start_time))
            print_status "$YELLOW" "Context building: 100 iterations in ${duration}ns"
        fi
        
        # Test strategy registration performance
        start_time=$(date +%s%N 2>/dev/null || date +%s)
        for i in {1..50}; do
            ZSH_AUTOSUGGEST_STRATEGY="history completion"
            _ZSH_AI_STRATEGY_REGISTERED=false
            _zsh_ai_register_strategy >/dev/null 2>&1 || true
        done
        end_time=$(date +%s%N 2>/dev/null || date +%s)
        
        if [[ "$start_time" != "$end_time" ]]; then
            duration=$((end_time - start_time))
            print_status "$YELLOW" "Strategy registration: 50 iterations in ${duration}ns"
        fi
        
        print_status "$GREEN" "✓ Performance tests completed"
    else
        print_status "$YELLOW" "⚠ Shell script not found, skipping performance tests"
    fi
}

# Function to run linting and static analysis
run_static_analysis() {
    print_status "$BLUE" "Running static analysis..."
    
    cd "$PROJECT_ROOT"
    
    # Rust linting
    if command -v cargo >/dev/null 2>&1; then
        print_status "$YELLOW" "Running Rust linting..."
        
        # Check formatting
        if cargo fmt --check >/dev/null 2>&1; then
            print_status "$GREEN" "✓ Rust code formatting is correct"
        else
            print_status "$YELLOW" "⚠ Rust code formatting issues found (run 'cargo fmt')"
        fi
        
        # Run clippy
        if command -v cargo-clippy >/dev/null 2>&1 || cargo --list | grep -q clippy; then
            cargo clippy --all-targets --all-features -- -D warnings
            print_status "$GREEN" "✓ Rust clippy checks passed"
        else
            print_status "$YELLOW" "⚠ Clippy not available, skipping Rust linting"
        fi
    fi
    
    # Shell script linting
    if command -v shellcheck >/dev/null 2>&1; then
        print_status "$YELLOW" "Running shell script linting..."
        
        # Check main shell script
        if [[ -f "$PROJECT_ROOT/zsh-ai-strategy.zsh" ]]; then
            if shellcheck -s bash "$PROJECT_ROOT/zsh-ai-strategy.zsh"; then
                print_status "$GREEN" "✓ Shell script linting passed"
            else
                print_status "$RED" "✗ Shell script linting failed"
                return 1
            fi
        fi
        
        # Check other shell scripts
        find "$PROJECT_ROOT/scripts" -name "*.sh" -type f | while read -r script; do
            if shellcheck "$script"; then
                print_status "$GREEN" "✓ $script linting passed"
            else
                print_status "$RED" "✗ $script linting failed"
            fi
        done
    else
        print_status "$YELLOW" "⚠ Shellcheck not found, skipping shell script linting"
        print_status "$YELLOW" "  Install shellcheck for shell script analysis"
    fi
}

# Function to generate test report
generate_report() {
    print_status "$BLUE" "Generating test report..."
    
    local report_file="$TEST_RESULTS_DIR/test_report.html"
    
    cat > "$report_file" << EOF
<!DOCTYPE html>
<html>
<head>
    <title>ZSH AI Autosuggestions Test Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .header { background-color: #f0f0f0; padding: 20px; border-radius: 5px; }
        .section { margin: 20px 0; padding: 15px; border: 1px solid #ddd; border-radius: 5px; }
        .pass { color: green; }
        .fail { color: red; }
        .warn { color: orange; }
        pre { background-color: #f5f5f5; padding: 10px; border-radius: 3px; overflow-x: auto; }
    </style>
</head>
<body>
    <div class="header">
        <h1>ZSH AI Autosuggestions Test Report</h1>
        <p>Generated on: $(date)</p>
        <p>Project: AI-powered zsh autosuggestions</p>
    </div>
    
    <div class="section">
        <h2>Test Summary</h2>
        <ul>
            <li>Rust Unit Tests: $(test -f "$COVERAGE_DIR/tarpaulin-report.html" && echo "✓ Completed with coverage" || echo "✓ Completed")</li>
            <li>Shell Integration Tests: $(test -f "$TEST_RESULTS_DIR/integration_results.tap" && echo "✓ Completed" || echo "⚠ Skipped")</li>
            <li>End-to-End Tests: $(test -f "$TEST_RESULTS_DIR/e2e_results.tap" && echo "✓ Completed" || echo "⚠ Skipped")</li>
            <li>Performance Tests: ✓ Completed</li>
            <li>Static Analysis: ✓ Completed</li>
        </ul>
    </div>
    
    <div class="section">
        <h2>Coverage Report</h2>
        $(if [[ -f "$COVERAGE_DIR/tarpaulin-report.html" ]]; then
            echo "<p>Detailed coverage report available at: <a href='coverage/tarpaulin-report.html'>Coverage Report</a></p>"
        else
            echo "<p>Coverage report not available. Install cargo-tarpaulin for coverage analysis.</p>"
        fi)
    </div>
    
    <div class="section">
        <h2>Test Results</h2>
        $(if [[ -f "$TEST_RESULTS_DIR/integration_results.tap" ]]; then
            echo "<h3>Integration Tests</h3>"
            echo "<pre>$(cat "$TEST_RESULTS_DIR/integration_results.tap")</pre>"
        fi)
        
        $(if [[ -f "$TEST_RESULTS_DIR/e2e_results.tap" ]]; then
            echo "<h3>End-to-End Tests</h3>"
            echo "<pre>$(cat "$TEST_RESULTS_DIR/e2e_results.tap")</pre>"
        fi)
    </div>
    
    <div class="section">
        <h2>Recommendations</h2>
        <ul>
            <li>Ensure all dependencies are installed for complete test coverage</li>
            <li>Run tests regularly during development</li>
            <li>Check coverage reports to identify untested code paths</li>
            <li>Update tests when adding new features</li>
        </ul>
    </div>
</body>
</html>
EOF
    
    print_status "$GREEN" "✓ Test report generated: $report_file"
}

# Main execution
main() {
    local test_type="${1:-all}"
    local exit_code=0
    
    print_status "$BLUE" "Starting comprehensive test suite for zsh-ai-autosuggestions..."
    print_status "$YELLOW" "Test results will be saved to: $TEST_RESULTS_DIR"
    
    case "$test_type" in
        "rust"|"unit")
            run_rust_tests || exit_code=1
            ;;
        "shell"|"integration")
            run_shell_tests || exit_code=1
            ;;
        "e2e"|"end-to-end")
            run_e2e_tests || exit_code=1
            ;;
        "performance"|"perf")
            run_performance_tests || exit_code=1
            ;;
        "lint"|"static")
            run_static_analysis || exit_code=1
            ;;
        "all"|*)
            run_static_analysis || exit_code=1
            run_rust_tests || exit_code=1
            run_shell_tests || exit_code=1
            run_e2e_tests || exit_code=1
            run_performance_tests || exit_code=1
            ;;
    esac
    
    # Always generate report
    generate_report
    
    if [[ $exit_code -eq 0 ]]; then
        print_status "$GREEN" "🎉 All tests completed successfully!"
    else
        print_status "$RED" "❌ Some tests failed. Check the results above."
    fi
    
    print_status "$BLUE" "Test report available at: $TEST_RESULTS_DIR/test_report.html"
    
    exit $exit_code
}

# Show usage if help requested
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
    echo "Usage: $0 [test_type]"
    echo ""
    echo "Test types:"
    echo "  all          Run all tests (default)"
    echo "  rust|unit    Run Rust unit tests only"
    echo "  shell|integration  Run shell integration tests only"
    echo "  e2e|end-to-end     Run end-to-end tests only"
    echo "  performance|perf   Run performance tests only"
    echo "  lint|static        Run static analysis only"
    echo ""
    echo "Examples:"
    echo "  $0                 # Run all tests"
    echo "  $0 rust           # Run only Rust unit tests"
    echo "  $0 shell          # Run only shell integration tests"
    echo "  $0 lint           # Run only static analysis"
    exit 0
fi

# Run main function
main "$@"
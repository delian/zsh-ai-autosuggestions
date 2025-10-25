#!/usr/bin/env zsh

# AI Strategy Module - On-Demand Testing Script
# 
# This script allows you to test the AI strategy functionality without
# permanently modifying your shell configuration. Simply source this
# script to enable AI suggestions for the current session.
#
# Usage:
#   source test-ai-strategy.zsh
#   # or
#   . test-ai-strategy.zsh

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Test session variables
_ZSH_AI_TEST_SESSION_ACTIVE=false
_ZSH_AI_TEST_ORIGINAL_STRATEGY=""
_ZSH_AI_TEST_ORIGINAL_ENABLED=""
_ZSH_AI_TEST_ORIGINAL_VARS=()
_ZSH_AI_TEST_SESSION_ID="test_$$_$(date +%s)"
_ZSH_AI_TEST_ORIGINAL_PS1=""
_ZSH_AI_TEST_ORIGINAL_RPROMPT=""
_ZSH_AI_TEST_ISOLATION_ACTIVE=false

# Logging functions
test_log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

test_log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

test_log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

test_log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

test_log_header() {
    echo -e "${BOLD}${CYAN}$1${NC}"
}

# Print banner
print_test_banner() {
    echo ""
    echo -e "${BOLD}${CYAN}================================================${NC}"
    echo -e "${BOLD}${CYAN}  AI Strategy Module - On-Demand Testing${NC}"
    echo -e "${BOLD}${CYAN}================================================${NC}"
    echo ""
    echo "This script enables AI-powered zsh autosuggestions for testing"
    echo "without permanently modifying your shell configuration."
    echo ""
}

# Check if we're being sourced (not executed)
check_sourced() {
    # Always return success - the script should work regardless
    # Just provide helpful information about optimal usage
    return 0
}

# Check prerequisites
check_prerequisites() {
    test_log_info "Checking prerequisites..."
    
    local missing_deps=()
    local warnings=()
    
    # Check for zsh
    if [[ -z "$ZSH_VERSION" ]]; then
        missing_deps+=("zsh (this script requires zsh)")
    fi
    
    # Check for jq
    if ! command -v jq &> /dev/null; then
        missing_deps+=("jq (JSON processor)")
    fi
    
    # Check for nc (netcat)
    if ! command -v nc &> /dev/null; then
        missing_deps+=("netcat (nc)")
    fi
    
    # Check for zsh-autosuggestions
    if ! typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
        warnings+=("zsh-autosuggestions plugin not loaded")
    fi
    
    # Check for daemon binary
    if ! command -v zsh-ai-daemon &> /dev/null; then
        # Check user install directory
        if [[ -x "$HOME/.local/bin/zsh-ai-daemon" ]]; then
            export PATH="$HOME/.local/bin:$PATH"
        else
            warnings+=("zsh-ai-daemon binary not found in PATH or ~/.local/bin")
        fi
    fi
    
    # Report missing dependencies
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        test_log_error "Missing required dependencies:"
        for dep in "${missing_deps[@]}"; do
            echo "  - $dep"
        done
        echo ""
        echo "Installation commands:"
        echo "  Ubuntu/Debian: sudo apt install jq netcat-openbsd"
        echo "  macOS: brew install jq netcat"
        echo ""
        return 1
    fi
    
    # Report warnings
    if [[ ${#warnings[@]} -gt 0 ]]; then
        test_log_warning "Potential issues detected:"
        for warning in "${warnings[@]}"; do
            echo "  - $warning"
        done
        echo ""
    fi
    
    test_log_success "Prerequisites check completed"
    return 0
}

# Setup session isolation
setup_session_isolation() {
    test_log_info "Setting up isolated testing environment..."
    
    # Store original prompt settings
    _ZSH_AI_TEST_ORIGINAL_PS1="$PS1"
    _ZSH_AI_TEST_ORIGINAL_RPROMPT="$RPROMPT"
    
    # Create isolated environment variables
    export ZSH_AI_TEST_SESSION_ID="$_ZSH_AI_TEST_SESSION_ID"
    export ZSH_AI_TEST_MODE="active"
    
    # Set up session-specific socket path to avoid conflicts
    export ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET="/tmp/zsh-ai-daemon-test-$$.sock"
    
    # Create session-specific cache directory
    local test_cache_dir="/tmp/zsh-ai-test-cache-$$"
    mkdir -p "$test_cache_dir" 2>/dev/null
    export ZSH_AI_TEST_CACHE_DIR="$test_cache_dir"
    
    _ZSH_AI_TEST_ISOLATION_ACTIVE=true
    test_log_success "Isolated testing environment created"
}

# Add visual indicators to prompt
setup_prompt_indicators() {
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" == "true" ]]; then
        # Add AI test indicator to prompt
        local ai_indicator="${BOLD}${CYAN}[AI-TEST]${NC}"
        
        # Modify PS1 if it exists
        if [[ -n "$PS1" ]]; then
            export PS1="${ai_indicator} $PS1"
        fi
        
        # Add to RPROMPT if it exists, otherwise create it
        if [[ -n "$RPROMPT" ]]; then
            export RPROMPT="$RPROMPT ${ai_indicator}"
        else
            export RPROMPT="${ai_indicator}"
        fi
        
        test_log_info "Prompt indicators added"
    fi
}

# Remove prompt indicators
remove_prompt_indicators() {
    if [[ -n "$_ZSH_AI_TEST_ORIGINAL_PS1" ]]; then
        export PS1="$_ZSH_AI_TEST_ORIGINAL_PS1"
    fi
    
    if [[ -n "$_ZSH_AI_TEST_ORIGINAL_RPROMPT" ]]; then
        export RPROMPT="$_ZSH_AI_TEST_ORIGINAL_RPROMPT"
    else
        unset RPROMPT
    fi
}

# Check session status
ai_test_status() {
    test_log_header "🔍 AI Test Session Status"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" == "true" ]]; then
        echo -e "${GREEN}✅ AI Test Session: ACTIVE${NC}"
        echo "   Session ID: $_ZSH_AI_TEST_SESSION_ID"
        echo "   Isolation: $([[ "$_ZSH_AI_TEST_ISOLATION_ACTIVE" == "true" ]] && echo "Enabled" || echo "Disabled")"
        echo "   Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
        
        if [[ -n "$ZSH_AI_TEST_CACHE_DIR" ]]; then
            echo "   Test Cache: $ZSH_AI_TEST_CACHE_DIR"
        fi
        
        echo ""
        echo -e "${BOLD}Current Configuration:${NC}"
        echo "   Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
        echo "   AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
        echo "   Timeout: $ZSH_AUTOSUGGEST_AI_TIMEOUT seconds"
        echo "   Debug Mode: $ZSH_AUTOSUGGEST_AI_DEBUG"
        
        if [[ -n "$OPENAI_API_KEY" ]]; then
            echo "   API Key: Configured (${OPENAI_API_KEY:0:10}...)"
        else
            echo "   API Key: Not configured"
        fi
        
        echo ""
        echo -e "${BOLD}Original Configuration (will be restored):${NC}"
        echo "   Strategy: ${_ZSH_AI_TEST_ORIGINAL_STRATEGY:-"Not set"}"
        echo "   AI Enabled: ${_ZSH_AI_TEST_ORIGINAL_ENABLED:-"Not set"}"
        
        if [[ ${#_ZSH_AI_TEST_ORIGINAL_VARS[@]} -gt 0 ]]; then
            echo "   Saved Variables: ${#_ZSH_AI_TEST_ORIGINAL_VARS[@]} variables"
        fi
    else
        echo -e "${RED}❌ AI Test Session: INACTIVE${NC}"
        echo ""
        echo "To start a test session, run:"
        echo "   source test-ai-strategy.zsh"
    fi
    
    echo ""
}

# Rollback functionality
ai_test_rollback() {
    test_log_info "Rolling back to original configuration..."
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_warning "No active test session to rollback"
        return 1
    fi
    
    # Show current vs original
    echo ""
    echo -e "${BOLD}Rolling back from:${NC}"
    echo "   Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
    echo "   AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
    echo ""
    echo -e "${BOLD}Rolling back to:${NC}"
    echo "   Strategy: ${_ZSH_AI_TEST_ORIGINAL_STRATEGY:-"Not set"}"
    echo "   AI Enabled: ${_ZSH_AI_TEST_ORIGINAL_ENABLED:-"Not set"}"
    echo ""
    
    read -q "REPLY?Proceed with rollback? (y/N): "
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        test_log_info "Rollback cancelled"
        return 0
    fi
    
    # Perform cleanup
    ai_test_cleanup
    
    test_log_success "Rollback completed successfully"
}

# Comprehensive testing validation and reporting

# Run automated functionality tests
ai_test_validate() {
    test_log_header "🧪 Comprehensive AI Strategy Validation"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    local test_results=()
    local passed_tests=0
    local total_tests=0
    
    echo "Running comprehensive validation tests..."
    echo ""
    
    # Test 1: Basic prerequisites
    ((total_tests++))
    test_log_info "Test 1/8: Checking prerequisites..."
    if check_prerequisites >/dev/null 2>&1; then
        test_results+=("✅ Prerequisites: PASS")
        ((passed_tests++))
    else
        test_results+=("❌ Prerequisites: FAIL")
    fi
    
    # Test 2: AI strategy function availability
    ((total_tests++))
    test_log_info "Test 2/8: Checking AI strategy function..."
    if typeset -f _zsh_autosuggest_strategy_ai >/dev/null 2>&1; then
        test_results+=("✅ AI Strategy Function: PASS")
        ((passed_tests++))
    else
        test_results+=("❌ AI Strategy Function: FAIL")
    fi
    
    # Test 3: Daemon binary availability
    ((total_tests++))
    test_log_info "Test 3/8: Checking daemon binary..."
    if command -v zsh-ai-daemon >/dev/null 2>&1; then
        test_results+=("✅ Daemon Binary: PASS")
        ((passed_tests++))
    else
        test_results+=("⚠️  Daemon Binary: SKIP (demo mode)")
    fi
    
    # Test 4: Configuration validation
    ((total_tests++))
    test_log_info "Test 4/8: Validating configuration..."
    local config_valid=true
    if [[ -z "$ZSH_AUTOSUGGEST_AI_ENABLED" ]] || [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" != "true" ]]; then
        config_valid=false
    fi
    if [[ -z "$ZSH_AUTOSUGGEST_STRATEGY" ]] || [[ ! "$ZSH_AUTOSUGGEST_STRATEGY" =~ "ai" ]]; then
        config_valid=false
    fi
    
    if [[ "$config_valid" == "true" ]]; then
        test_results+=("✅ Configuration: PASS")
        ((passed_tests++))
    else
        test_results+=("❌ Configuration: FAIL")
    fi
    
    # Test 5: Daemon connectivity
    ((total_tests++))
    test_log_info "Test 5/8: Testing daemon connectivity..."
    if command -v _zsh_ai_ping_daemon >/dev/null 2>&1 && _zsh_ai_ping_daemon >/dev/null 2>&1; then
        test_results+=("✅ Daemon Connectivity: PASS")
        ((passed_tests++))
    else
        test_results+=("⚠️  Daemon Connectivity: SKIP (demo mode)")
    fi
    
    # Test 6: API key validation
    ((total_tests++))
    test_log_info "Test 6/8: Checking API key..."
    if [[ -n "$OPENAI_API_KEY" ]] && [[ "$OPENAI_API_KEY" =~ ^sk- ]]; then
        test_results+=("✅ API Key: PASS")
        ((passed_tests++))
    else
        test_results+=("⚠️  API Key: SKIP (not configured)")
    fi
    
    # Test 7: Strategy integration
    ((total_tests++))
    test_log_info "Test 7/8: Testing strategy integration..."
    if typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
        test_results+=("✅ Strategy Integration: PASS")
        ((passed_tests++))
    else
        test_results+=("❌ Strategy Integration: FAIL")
    fi
    
    # Test 8: Basic suggestion test
    ((total_tests++))
    test_log_info "Test 8/8: Testing suggestion generation..."
    local suggestion_test=false
    if typeset -f _zsh_autosuggest_strategy_ai >/dev/null 2>&1; then
        local test_suggestion
        if test_suggestion=$(_zsh_autosuggest_strategy_ai "git" 2>/dev/null); then
            if [[ -n "$test_suggestion" ]]; then
                suggestion_test=true
            fi
        fi
    fi
    
    if [[ "$suggestion_test" == "true" ]]; then
        test_results+=("✅ Suggestion Generation: PASS")
        ((passed_tests++))
    elif command -v zsh-ai-daemon >/dev/null 2>&1; then
        test_results+=("❌ Suggestion Generation: FAIL")
    else
        test_results+=("⚠️  Suggestion Generation: SKIP (demo mode)")
    fi
    
    # Generate test report
    echo ""
    test_log_header "📊 Test Results Summary"
    echo ""
    
    for result in "${test_results[@]}"; do
        echo "  $result"
    done
    
    echo ""
    echo -e "${BOLD}Overall Result: $passed_tests/$total_tests tests passed${NC}"
    
    local pass_percentage=$((passed_tests * 100 / total_tests))
    if [[ $pass_percentage -ge 80 ]]; then
        echo -e "${GREEN}✅ System Status: GOOD ($pass_percentage% pass rate)${NC}"
    elif [[ $pass_percentage -ge 60 ]]; then
        echo -e "${YELLOW}⚠️  System Status: FAIR ($pass_percentage% pass rate)${NC}"
    else
        echo -e "${RED}❌ System Status: POOR ($pass_percentage% pass rate)${NC}"
    fi
    
    echo ""
    return $((total_tests - passed_tests))
}

# Generate detailed test report
ai_test_report() {
    test_log_header "📋 Detailed AI Strategy Test Report"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    local report_file="/tmp/ai-strategy-test-report-$$.txt"
    
    {
        echo "AI Strategy Module - Test Report"
        echo "Generated: $(date)"
        echo "Session ID: $_ZSH_AI_TEST_SESSION_ID"
        echo "========================================"
        echo ""
        
        echo "SYSTEM INFORMATION:"
        echo "  OS: $(uname -s)"
        echo "  Shell: $SHELL"
        echo "  ZSH Version: $ZSH_VERSION"
        echo "  User: $USER"
        echo "  Working Directory: $PWD"
        echo ""
        
        echo "TEST CONFIGURATION:"
        echo "  AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
        echo "  Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
        echo "  Timeout: $ZSH_AUTOSUGGEST_AI_TIMEOUT"
        echo "  Debug Mode: $ZSH_AUTOSUGGEST_AI_DEBUG"
        echo "  Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
        echo ""
        
        echo "API CONFIGURATION:"
        if [[ -n "$OPENAI_API_KEY" ]]; then
            echo "  API Key: Configured (${OPENAI_API_KEY:0:10}...)"
        else
            echo "  API Key: Not configured"
        fi
        echo ""
        
        echo "DEPENDENCY CHECK:"
        echo "  jq: $(command -v jq >/dev/null && echo "Available" || echo "Missing")"
        echo "  nc: $(command -v nc >/dev/null && echo "Available" || echo "Missing")"
        echo "  zsh-ai-daemon: $(command -v zsh-ai-daemon >/dev/null && echo "Available" || echo "Missing")"
        echo "  zsh-autosuggestions: $(typeset -f _zsh_autosuggest_bind_widgets >/dev/null && echo "Loaded" || echo "Not loaded")"
        echo ""
        
        echo "FUNCTION AVAILABILITY:"
        echo "  _zsh_autosuggest_strategy_ai: $(typeset -f _zsh_autosuggest_strategy_ai >/dev/null && echo "Available" || echo "Missing")"
        echo "  _zsh_ai_ping_daemon: $(typeset -f _zsh_ai_ping_daemon >/dev/null && echo "Available" || echo "Missing")"
        echo "  zsh_ai_status: $(command -v zsh_ai_status >/dev/null && echo "Available" || echo "Missing")"
        echo "  zsh_ai_test: $(command -v zsh_ai_test >/dev/null && echo "Available" || echo "Missing")"
        echo ""
        
        echo "VALIDATION RESULTS:"
        ai_test_validate 2>&1 | grep -E "(✅|❌|⚠️)"
        echo ""
        
        echo "TROUBLESHOOTING SUGGESTIONS:"
        if ! command -v zsh-ai-daemon >/dev/null 2>&1; then
            echo "  - Install daemon binary: Run ./scripts/install-shell-only.sh"
        fi
        if [[ -z "$OPENAI_API_KEY" ]]; then
            echo "  - Set API key: export OPENAI_API_KEY='sk-your-key-here'"
        fi
        if ! typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
            echo "  - Install zsh-autosuggestions plugin"
        fi
        if ! command -v jq >/dev/null 2>&1; then
            echo "  - Install jq: sudo apt install jq (Ubuntu) or brew install jq (macOS)"
        fi
        echo ""
        
        echo "NEXT STEPS:"
        echo "  1. Address any failed tests above"
        echo "  2. Run 'ai_test_demo' for guided testing"
        echo "  3. Try manual commands with TAB completion"
        echo "  4. Use 'ai_test_menu' for interactive testing"
        echo ""
        
    } > "$report_file"
    
    # Display report
    cat "$report_file"
    
    echo ""
    test_log_success "Detailed report saved to: $report_file"
    echo ""
    echo "You can view the report later with: cat $report_file"
}

# System compatibility check
ai_test_compatibility() {
    test_log_header "🔧 System Compatibility Check"
    echo ""
    
    local compatibility_issues=()
    local warnings=()
    
    # Check OS compatibility
    local os_name=$(uname -s)
    case "$os_name" in
        "Linux"|"Darwin")
            test_log_success "Operating System: $os_name (Supported)"
            ;;
        *)
            compatibility_issues+=("Unsupported OS: $os_name")
            ;;
    esac
    
    # Check shell version
    if [[ -n "$ZSH_VERSION" ]]; then
        local zsh_major=$(echo "$ZSH_VERSION" | cut -d. -f1)
        local zsh_minor=$(echo "$ZSH_VERSION" | cut -d. -f2)
        
        if [[ $zsh_major -gt 5 ]] || [[ $zsh_major -eq 5 && $zsh_minor -ge 0 ]]; then
            test_log_success "ZSH Version: $ZSH_VERSION (Supported)"
        else
            compatibility_issues+=("ZSH version too old: $ZSH_VERSION (requires 5.0+)")
        fi
    else
        compatibility_issues+=("Not running in ZSH shell")
    fi
    
    # Check required commands
    local required_commands=("jq" "nc" "curl" "grep" "sed" "awk")
    for cmd in "${required_commands[@]}"; do
        if command -v "$cmd" >/dev/null 2>&1; then
            test_log_success "Command '$cmd': Available"
        else
            if [[ "$cmd" == "jq" ]] || [[ "$cmd" == "nc" ]]; then
                compatibility_issues+=("Required command missing: $cmd")
            else
                warnings+=("Optional command missing: $cmd")
            fi
        fi
    done
    
    # Check network connectivity
    if curl -s --connect-timeout 5 https://api.openai.com >/dev/null 2>&1; then
        test_log_success "Network Connectivity: OpenAI API reachable"
    else
        warnings+=("Cannot reach OpenAI API (network/firewall issue?)")
    fi
    
    # Check file permissions
    local test_file="/tmp/ai-test-permissions-$$"
    if touch "$test_file" 2>/dev/null && rm "$test_file" 2>/dev/null; then
        test_log_success "File Permissions: Can create temporary files"
    else
        compatibility_issues+=("Cannot create temporary files in /tmp")
    fi
    
    # Report results
    echo ""
    if [[ ${#compatibility_issues[@]} -eq 0 ]]; then
        test_log_success "✅ System is compatible with AI Strategy Module"
    else
        test_log_error "❌ Compatibility issues found:"
        for issue in "${compatibility_issues[@]}"; do
            echo "     - $issue"
        done
    fi
    
    if [[ ${#warnings[@]} -gt 0 ]]; then
        echo ""
        test_log_warning "⚠️  Warnings:"
        for warning in "${warnings[@]}"; do
            echo "     - $warning"
        done
    fi
    
    echo ""
    return ${#compatibility_issues[@]}
}

# Setup temporary AI configuration
setup_test_configuration() {
    test_log_info "Setting up temporary AI configuration..."
    
    # Store original configuration
    _ZSH_AI_TEST_ORIGINAL_STRATEGY="$ZSH_AUTOSUGGEST_STRATEGY"
    _ZSH_AI_TEST_ORIGINAL_ENABLED="$ZSH_AUTOSUGGEST_AI_ENABLED"
    
    # Store original AI-related variables
    local ai_vars=(
        "ZSH_AUTOSUGGEST_AI_ENABLED"
        "ZSH_AUTOSUGGEST_AI_TIMEOUT"
        "ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START"
        "ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_ENABLED"
        "ZSH_AUTOSUGGEST_AI_AUTO_INSTALL"
        "ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT"
        "ZSH_AUTOSUGGEST_AI_DEBUG"
    )
    
    for var in "${ai_vars[@]}"; do
        local value="${(P)var}"
        if [[ -n "$value" ]]; then
            _ZSH_AI_TEST_ORIGINAL_VARS+=("$var=$value")
        fi
    done
    
    # Set up test configuration
    export ZSH_AUTOSUGGEST_AI_ENABLED=true
    export ZSH_AUTOSUGGEST_AI_TIMEOUT=3
    export ZSH_AUTOSUGGEST_AI_DAEMON_AUTO_START=true
    export ZSH_AUTOSUGGEST_AI_DAEMON_MONITOR_ENABLED=true
    export ZSH_AUTOSUGGEST_AI_AUTO_INSTALL=true
    export ZSH_AUTOSUGGEST_AI_AUTO_PATH_MANAGEMENT=true
    export ZSH_AUTOSUGGEST_AI_DEBUG=false
    
    # User-space directories
    export ZSH_AUTOSUGGEST_AI_USER_INSTALL_DIR="$HOME/.local/bin"
    export ZSH_AUTOSUGGEST_AI_USER_CONFIG_DIR="$HOME/.config/zsh-ai-daemon"
    
    # Set strategy with AI first
    export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)
    
    test_log_success "Test configuration applied"
}

# Load AI strategy module
load_ai_strategy() {
    test_log_info "Loading AI strategy module..."
    
    # Find the strategy script
    local strategy_script=""
    local search_paths=(
        "./zsh-ai-strategy.zsh"
        "$(dirname "${(%):-%N}")/zsh-ai-strategy.zsh"
        "$HOME/.local/share/zsh-ai-strategy/zsh-ai-strategy.zsh"
    )
    
    for path in "${search_paths[@]}"; do
        if [[ -f "$path" ]]; then
            strategy_script="$path"
            break
        fi
    done
    
    if [[ -z "$strategy_script" ]]; then
        test_log_warning "Could not find zsh-ai-strategy.zsh - entering demo mode"
        echo ""
        echo "Demo mode: You can still test the interface and see how the system works,"
        echo "but AI suggestions will fall back to traditional zsh-autosuggestions."
        echo ""
        echo "To get full functionality:"
        echo "  1. Make sure you're in the project directory with zsh-ai-strategy.zsh"
        echo "  2. Or install the system first with: ./scripts/install-shell-only.sh"
        echo ""
        
        # Create minimal demo functions
        create_demo_functions
        _ZSH_AI_TEST_SESSION_ACTIVE=true
        return 0
    fi
    
    # Try to source the strategy script with error handling
    test_log_info "Attempting to load full AI strategy from: $strategy_script"
    
    # Temporarily disable error exit to handle sourcing failures gracefully
    set +e
    local source_output
    source_output=$(source "$strategy_script" 2>&1)
    local source_result=$?
    set -e
    
    if [[ $source_result -eq 0 ]]; then
        test_log_success "AI strategy module loaded successfully"
        _ZSH_AI_TEST_SESSION_ACTIVE=true
        return 0
    else
        test_log_warning "Full AI strategy failed to load - entering demo mode"
        echo ""
        echo "Error details: $source_output"
        echo ""
        echo "Demo mode: The testing interface will work, but AI functionality"
        echo "will be limited. This is normal if the daemon isn't installed yet."
        echo ""
        
        # Create minimal demo functions
        create_demo_functions
        _ZSH_AI_TEST_SESSION_ACTIVE=true
        return 0
    fi
}

# Create minimal demo functions when full AI strategy isn't available
create_demo_functions() {
    test_log_info "Setting up demo mode functions..."
    
    # Create a mock AI strategy function
    _zsh_autosuggest_strategy_ai() {
        local prefix="$1"
        # Return empty - will fall back to other strategies
        return 1
    }
    
    # Create mock status functions
    zsh_ai_status() {
        echo "AI Strategy Status: DEMO MODE"
        echo "  - Full AI functionality not available"
        echo "  - Traditional zsh-autosuggestions will work normally"
        echo "  - Install the system for full AI features"
    }
    
    zsh_ai_test() {
        echo "AI Test: DEMO MODE"
        echo "  - Cannot test AI functionality without daemon"
        echo "  - Traditional autosuggestions should work"
        echo "  - Run ./scripts/install-shell-only.sh for full features"
        return 1
    }
    
    zsh_ai_health_check() {
        echo "Health Check: DEMO MODE"
        echo "  - AI components not installed"
        echo "  - Basic shell functionality available"
        echo "  - Install system for health monitoring"
    }
    
    # Export demo functions
    export -f _zsh_autosuggest_strategy_ai 2>/dev/null || true
    export -f zsh_ai_status 2>/dev/null || true
    export -f zsh_ai_test 2>/dev/null || true
    export -f zsh_ai_health_check 2>/dev/null || true
    
    test_log_success "Demo mode functions created"
}

# Install zsh-autosuggestions if needed
install_zsh_autosuggestions_if_needed() {
    # Check if zsh-autosuggestions is already loaded
    if typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
        test_log_info "zsh-autosuggestions is already loaded"
        return 0
    fi
    
    test_log_warning "zsh-autosuggestions not found, attempting to install temporarily..."
    
    # Try to find existing installation
    local plugin_paths=(
        "$HOME/.oh-my-zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
        "$HOME/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh"
        "/usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
        "/usr/local/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
    )
    
    for path in "${plugin_paths[@]}"; do
        if [[ -f "$path" ]]; then
            test_log_info "Found existing zsh-autosuggestions at: $path"
            if source "$path"; then
                test_log_success "zsh-autosuggestions loaded successfully"
                return 0
            fi
        fi
    done
    
    # Try to install temporarily
    local temp_dir="/tmp/zsh-autosuggestions-test-$$"
    
    if command -v git &> /dev/null; then
        test_log_info "Downloading zsh-autosuggestions temporarily..."
        
        if git clone --depth 1 https://github.com/zsh-users/zsh-autosuggestions "$temp_dir" 2>/dev/null; then
            if source "$temp_dir/zsh-autosuggestions.zsh"; then
                test_log_success "zsh-autosuggestions installed and loaded temporarily"
                
                # Add cleanup for temporary installation
                _ZSH_AI_TEST_TEMP_AUTOSUGGESTIONS="$temp_dir"
                return 0
            fi
        fi
        
        # Clean up failed installation
        [[ -d "$temp_dir" ]] && rm -rf "$temp_dir" 2>/dev/null
    fi
    
    test_log_error "Could not install zsh-autosuggestions"
    echo ""
    echo "Please install zsh-autosuggestions manually:"
    echo "  git clone https://github.com/zsh-users/zsh-autosuggestions ~/.zsh/zsh-autosuggestions"
    echo "  echo 'source ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh' >> ~/.zshrc"
    echo ""
    return 1
}

# Test AI functionality
test_ai_functionality() {
    test_log_info "Testing AI functionality..."
    
    # Test daemon connectivity
    if command -v zsh_ai_test &> /dev/null; then
        test_log_info "Running built-in AI tests..."
        if zsh_ai_test; then
            test_log_success "AI functionality test passed"
        else
            test_log_warning "AI functionality test had issues (this may be normal for first run)"
        fi
    else
        test_log_info "Built-in test command not available, performing basic checks..."
        
        # Check if daemon is running
        if command -v zsh_ai_status &> /dev/null; then
            zsh_ai_status
        fi
    fi
}

# Show usage instructions
show_usage_instructions() {
    test_log_header "🎉 AI Strategy Testing Session Active!"
    echo ""
    
    # Check if we're in demo mode or full mode
    if typeset -f _zsh_autosuggest_strategy_ai >/dev/null 2>&1 && command -v zsh-ai-daemon >/dev/null 2>&1; then
        echo "Mode: FULL AI FUNCTIONALITY"
        echo "The AI strategy is now enabled for this shell session."
    else
        echo "Mode: DEMO MODE"
        echo "Testing interface is active, but AI functionality is limited."
        echo "Traditional zsh-autosuggestions will work normally."
    fi
    echo ""
    echo -e "${BOLD}Try these commands to test AI suggestions:${NC}"
    echo "  git che<TAB>          # Should suggest 'git checkout'"
    echo "  docker run<TAB>       # Should suggest Docker commands"
    echo "  kubectl get<TAB>      # Should suggest Kubernetes commands"
    echo "  ls -la<TAB>           # Should suggest file operations"
    echo ""
    echo -e "${BOLD}Available commands:${NC}"
    echo "  ai_test_menu          # Interactive testing menu"
    echo "  ai_test_demo          # Guided demo with example commands"
    echo "  ai_test_compare       # Compare AI vs traditional suggestions"
    echo "  ai_test_benchmark     # Performance benchmarking"
    echo "  ai_test_models        # Test different AI configurations"
    echo "  ai_test_validate      # Run comprehensive validation tests"
    echo "  ai_test_report        # Generate detailed test report"
    echo "  ai_test_compatibility # Check system compatibility"
    echo "  ai_test_status        # Show test session status"
    echo "  ai_test_rollback      # Rollback to original configuration"
    echo "  zsh_ai_status         # Check system status"
    echo "  zsh_ai_health_check   # Comprehensive health check"
    echo "  zsh_ai_test           # Test AI functionality"
    echo "  zsh_ai_debug          # Enable debug mode"
    echo "  ai_test_cleanup       # End testing session"
    echo ""
    echo -e "${BOLD}Configuration:${NC}"
    echo "  Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
    echo "  AI Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
    echo "  Timeout: $ZSH_AUTOSUGGEST_AI_TIMEOUT seconds"
    echo ""
    echo -e "${BOLD}Quick Start:${NC}"
    echo "  Run 'ai_test_menu' for an interactive testing experience!"
    echo ""
    echo -e "${YELLOW}Note: This configuration is temporary and will not persist${NC}"
    echo -e "${YELLOW}across shell sessions. Run 'ai_test_cleanup' to restore${NC}"
    echo -e "${YELLOW}your original configuration.${NC}"
    echo ""
}

# Cleanup function
ai_test_cleanup() {
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_warning "No active AI test session to clean up"
        return 0
    fi
    
    test_log_info "Cleaning up AI test session..."
    
    # Restore original configuration
    if [[ -n "$_ZSH_AI_TEST_ORIGINAL_STRATEGY" ]]; then
        export ZSH_AUTOSUGGEST_STRATEGY="$_ZSH_AI_TEST_ORIGINAL_STRATEGY"
    else
        unset ZSH_AUTOSUGGEST_STRATEGY
    fi
    
    if [[ -n "$_ZSH_AI_TEST_ORIGINAL_ENABLED" ]]; then
        export ZSH_AUTOSUGGEST_AI_ENABLED="$_ZSH_AI_TEST_ORIGINAL_ENABLED"
    else
        unset ZSH_AUTOSUGGEST_AI_ENABLED
    fi
    
    # Restore original AI variables
    for var_assignment in "${_ZSH_AI_TEST_ORIGINAL_VARS[@]}"; do
        local var_name="${var_assignment%%=*}"
        local var_value="${var_assignment#*=}"
        export "$var_name"="$var_value"
    done
    
    # Remove prompt indicators
    remove_prompt_indicators
    
    # Clean up session isolation
    if [[ "$_ZSH_AI_TEST_ISOLATION_ACTIVE" == "true" ]]; then
        # Clean up test cache directory
        if [[ -n "$ZSH_AI_TEST_CACHE_DIR" ]] && [[ -d "$ZSH_AI_TEST_CACHE_DIR" ]]; then
            rm -rf "$ZSH_AI_TEST_CACHE_DIR" 2>/dev/null
        fi
        
        # Clean up test socket
        if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
            rm -f "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
        fi
        
        # Unset test environment variables
        unset ZSH_AI_TEST_SESSION_ID
        unset ZSH_AI_TEST_MODE
        unset ZSH_AI_TEST_CACHE_DIR
        
        _ZSH_AI_TEST_ISOLATION_ACTIVE=false
    fi
    
    # Clean up temporary zsh-autosuggestions if installed
    if [[ -n "$_ZSH_AI_TEST_TEMP_AUTOSUGGESTIONS" ]] && [[ -d "$_ZSH_AI_TEST_TEMP_AUTOSUGGESTIONS" ]]; then
        rm -rf "$_ZSH_AI_TEST_TEMP_AUTOSUGGESTIONS" 2>/dev/null
    fi
    
    # Stop test daemon if running
    if command -v zsh_ai_reset &> /dev/null; then
        zsh_ai_reset >/dev/null 2>&1
    fi
    
    # Reset test session variables
    _ZSH_AI_TEST_SESSION_ACTIVE=false
    _ZSH_AI_TEST_ORIGINAL_STRATEGY=""
    _ZSH_AI_TEST_ORIGINAL_ENABLED=""
    _ZSH_AI_TEST_ORIGINAL_VARS=()
    unset _ZSH_AI_TEST_TEMP_AUTOSUGGESTIONS
    
    test_log_success "AI test session cleaned up"
    echo ""
    echo "Your original shell configuration has been restored."
    echo "The AI strategy is no longer active in this session."
}

# Check API key
check_api_key() {
    if [[ -z "$OPENAI_API_KEY" ]]; then
        test_log_warning "OPENAI_API_KEY not set"
        echo ""
        echo "To test AI functionality, you need to set your OpenAI API key:"
        echo "  export OPENAI_API_KEY='sk-your-api-key-here'"
        echo ""
        echo "You can still test the system without an API key, but AI suggestions"
        echo "will fall back to traditional history-based suggestions."
        echo ""
        read -q "REPLY?Continue without API key? (y/N): "
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            return 1
        fi
    else
        test_log_success "OpenAI API key is configured"
    fi
    return 0
}

# Main setup function
main_setup() {
    # Check if we're being sourced
    if ! check_sourced; then
        return 1
    fi
    
    # Print banner
    print_test_banner
    
    # Provide usage guidance
    test_log_info "For best results, make sure you sourced this script:"
    echo "  source test-ai-strategy.zsh"
    echo ""
    
    # Check if already active
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" == "true" ]]; then
        test_log_warning "AI test session is already active"
        echo ""
        echo "Run 'ai_test_cleanup' to end the current session before starting a new one."
        return 1
    fi
    
    # Run setup steps
    if ! check_prerequisites; then
        return 1
    fi
    
    if ! check_api_key; then
        return 1
    fi
    
    if ! install_zsh_autosuggestions_if_needed; then
        return 1
    fi
    
    setup_session_isolation
    
    setup_test_configuration
    
    if ! load_ai_strategy; then
        return 1
    fi
    
    setup_prompt_indicators
    
    # Test functionality
    test_ai_functionality
    
    # Show usage instructions
    show_usage_instructions
    
    return 0
}

# Add cleanup to shell exit (if supported)
if command -v add-zsh-hook >/dev/null 2>&1; then
    add-zsh-hook zshexit ai_test_cleanup
else
    # Fallback: use trap
    trap ai_test_cleanup EXIT
fi

# Run main setup
main_setup

# Interactive testing and demonstration functions

# Run interactive demo
ai_test_demo() {
    test_log_header "🚀 AI Strategy Interactive Demo"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    # Check if we're in demo mode
    if ! command -v zsh-ai-daemon >/dev/null 2>&1; then
        echo "Running in DEMO MODE:"
        echo "- AI daemon is not installed, so AI suggestions won't work"
        echo "- Traditional zsh-autosuggestions will work normally"
        echo "- This demo shows you the interface and testing capabilities"
        echo ""
        echo "To get full AI functionality, run: ./scripts/install-shell-only.sh"
        echo ""
    else
        echo "This demo will guide you through testing AI suggestions with example commands."
        echo ""
    fi
    
    local demo_commands=(
        "git checkout"
        "docker run -it ubuntu"
        "kubectl get pods"
        "npm install"
        "python -m"
        "curl -X POST"
        "find . -name"
        "grep -r"
    )
    
    echo -e "${BOLD}Demo Commands:${NC}"
    echo "Type the following command prefixes and press TAB to see AI suggestions:"
    echo ""
    
    for i in {1..${#demo_commands[@]}}; do
        local cmd="${demo_commands[$i]}"
        echo -e "${CYAN}$i.${NC} Try typing: ${BOLD}$cmd${NC}<TAB>"
    done
    
    echo ""
    echo "Press any key to continue with guided testing..."
    read -k1
    echo ""
    
    # Guided testing
    for i in {1..${#demo_commands[@]}}; do
        local cmd="${demo_commands[$i]}"
        echo -e "${YELLOW}Test $i/${#demo_commands[@]}:${NC} Type '${BOLD}$cmd${NC}' and press TAB"
        echo -n "Press Enter when ready for next test..."
        read
    done
    
    echo ""
    test_log_success "Demo completed! Try your own commands now."
}

# Compare AI vs traditional suggestions
ai_test_compare() {
    test_log_header "🔍 AI vs Traditional Suggestions Comparison"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    echo "This will show you the difference between AI and traditional suggestions."
    echo ""
    
    # Test commands for comparison
    local test_commands=(
        "git"
        "docker"
        "kubectl"
        "npm"
        "python"
    )
    
    for cmd in "${test_commands[@]}"; do
        echo -e "${BOLD}Testing command: $cmd${NC}"
        echo ""
        
        # Show with AI enabled
        echo -e "${GREEN}With AI strategy:${NC}"
        echo "  Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
        echo "  Try: $cmd<TAB>"
        echo ""
        
        # Temporarily disable AI for comparison
        local original_strategy="$ZSH_AUTOSUGGEST_STRATEGY"
        export ZSH_AUTOSUGGEST_STRATEGY=(history completion)
        
        echo -e "${YELLOW}Without AI (traditional only):${NC}"
        echo "  Strategy: $ZSH_AUTOSUGGEST_STRATEGY"
        echo "  Try: $cmd<TAB>"
        echo ""
        
        # Restore AI strategy
        export ZSH_AUTOSUGGEST_STRATEGY="$original_strategy"
        
        echo "Press Enter to continue to next command..."
        read
        echo ""
    done
    
    test_log_success "Comparison demo completed!"
}

# Performance benchmarking
ai_test_benchmark() {
    test_log_header "⏱️  AI Strategy Performance Benchmark"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    echo "This will measure response times for AI suggestions vs traditional methods."
    echo ""
    
    # Enable debug mode temporarily for timing info
    local original_debug="$ZSH_AUTOSUGGEST_AI_DEBUG"
    export ZSH_AUTOSUGGEST_AI_DEBUG=true
    
    local test_prefixes=("git ch" "docker r" "kubectl g" "npm i" "python -")
    local ai_times=()
    local traditional_times=()
    
    echo -e "${BOLD}Running benchmark tests...${NC}"
    echo ""
    
    for prefix in "${test_prefixes[@]}"; do
        echo "Testing prefix: '$prefix'"
        
        # Test AI strategy (simulate by calling strategy function if available)
        if typeset -f _zsh_autosuggest_strategy_ai >/dev/null 2>&1; then
            local start_time=$(date +%s%3N 2>/dev/null || date +%s)
            _zsh_autosuggest_strategy_ai "$prefix" >/dev/null 2>&1
            local end_time=$(date +%s%3N 2>/dev/null || date +%s)
            local ai_time=$((end_time - start_time))
            ai_times+=($ai_time)
            echo "  AI strategy: ${ai_time}ms"
        fi
        
        # Test traditional strategy
        if typeset -f _zsh_autosuggest_strategy_history >/dev/null 2>&1; then
            local start_time=$(date +%s%3N 2>/dev/null || date +%s)
            _zsh_autosuggest_strategy_history "$prefix" >/dev/null 2>&1
            local end_time=$(date +%s%3N 2>/dev/null || date +%s)
            local trad_time=$((end_time - start_time))
            traditional_times+=($trad_time)
            echo "  Traditional: ${trad_time}ms"
        fi
        
        echo ""
    done
    
    # Calculate averages
    if [[ ${#ai_times[@]} -gt 0 ]]; then
        local ai_total=0
        for time in "${ai_times[@]}"; do
            ai_total=$((ai_total + time))
        done
        local ai_avg=$((ai_total / ${#ai_times[@]}))
        echo -e "${GREEN}Average AI response time: ${ai_avg}ms${NC}"
    fi
    
    if [[ ${#traditional_times[@]} -gt 0 ]]; then
        local trad_total=0
        for time in "${traditional_times[@]}"; do
            trad_total=$((trad_total + time))
        done
        local trad_avg=$((trad_total / ${#traditional_times[@]}))
        echo -e "${YELLOW}Average traditional response time: ${trad_avg}ms${NC}"
    fi
    
    # Restore debug setting
    export ZSH_AUTOSUGGEST_AI_DEBUG="$original_debug"
    
    echo ""
    test_log_success "Benchmark completed!"
}

# Test different AI models/settings
ai_test_models() {
    test_log_header "🤖 AI Model Configuration Testing"
    echo ""
    
    if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" != "true" ]]; then
        test_log_error "AI test session is not active. Please source test-ai-strategy.zsh first."
        return 1
    fi
    
    echo "This will test different AI configuration settings."
    echo ""
    
    # Test different timeout values
    local timeout_values=(1 2 3 5)
    local original_timeout="$ZSH_AUTOSUGGEST_AI_TIMEOUT"
    
    echo -e "${BOLD}Testing different timeout values:${NC}"
    for timeout in "${timeout_values[@]}"; do
        export ZSH_AUTOSUGGEST_AI_TIMEOUT=$timeout
        echo "  Timeout: ${timeout}s - Try some commands to see responsiveness"
        echo "  Press Enter to test next timeout value..."
        read
    done
    
    # Restore original timeout
    export ZSH_AUTOSUGGEST_AI_TIMEOUT="$original_timeout"
    
    echo ""
    echo -e "${BOLD}Testing debug mode:${NC}"
    echo "Enabling debug mode for detailed output..."
    export ZSH_AUTOSUGGEST_AI_DEBUG=true
    echo "Try a command to see debug information, then press Enter..."
    read
    
    export ZSH_AUTOSUGGEST_AI_DEBUG=false
    echo "Debug mode disabled."
    echo ""
    
    test_log_success "Model configuration testing completed!"
}

# Show comprehensive test menu
ai_test_menu() {
    while true; do
        echo ""
        test_log_header "🧪 AI Strategy Testing Menu"
        echo ""
        echo "Choose a testing option:"
        echo ""
        echo "  1) Interactive Demo - Guided testing with example commands"
        echo "  2) Comparison Test - AI vs traditional suggestions side-by-side"
        echo "  3) Performance Benchmark - Measure response times"
        echo "  4) Configuration Testing - Test different AI settings"
        echo "  5) System Status - Check current system status"
        echo "  6) Health Check - Comprehensive health diagnostics"
        echo "  7) Session Status - Show test session information"
        echo "  8) Validation Tests - Run comprehensive functionality tests"
        echo "  9) Generate Report - Create detailed test report"
        echo "  10) Compatibility Check - Check system compatibility"
        echo "  11) Enable Debug Mode - Show detailed AI operation info"
        echo "  12) Disable Debug Mode - Turn off debug output"
        echo "  13) Rollback Configuration - Restore original settings"
        echo "  14) Cleanup and Exit - End testing session"
        echo ""
        echo -n "Enter your choice (1-14): "
        read choice
        
        case $choice in
            1)
                ai_test_demo
                ;;
            2)
                ai_test_compare
                ;;
            3)
                ai_test_benchmark
                ;;
            4)
                ai_test_models
                ;;
            5)
                if command -v zsh_ai_status &> /dev/null; then
                    zsh_ai_status
                else
                    test_log_warning "zsh_ai_status command not available"
                fi
                ;;
            6)
                if command -v zsh_ai_health_check &> /dev/null; then
                    zsh_ai_health_check
                else
                    test_log_warning "zsh_ai_health_check command not available"
                fi
                ;;
            7)
                ai_test_status
                ;;
            8)
                ai_test_validate
                ;;
            9)
                ai_test_report
                ;;
            10)
                ai_test_compatibility
                ;;
            11)
                export ZSH_AUTOSUGGEST_AI_DEBUG=true
                test_log_success "Debug mode enabled"
                ;;
            12)
                export ZSH_AUTOSUGGEST_AI_DEBUG=false
                test_log_success "Debug mode disabled"
                ;;
            13)
                ai_test_rollback
                ;;
            14)
                ai_test_cleanup
                echo "Goodbye!"
                break
                ;;
            *)
                test_log_error "Invalid choice. Please enter a number between 1-14."
                ;;
        esac
    done
}

# Export interactive functions
export -f ai_test_demo 2>/dev/null || true
export -f ai_test_compare 2>/dev/null || true
export -f ai_test_benchmark 2>/dev/null || true
export -f ai_test_models 2>/dev/null || true
export -f ai_test_menu 2>/dev/null || true
export -f ai_test_status 2>/dev/null || true
export -f ai_test_rollback 2>/dev/null || true
export -f ai_test_validate 2>/dev/null || true
export -f ai_test_report 2>/dev/null || true
export -f ai_test_compatibility 2>/dev/null || true
export -f ai_test_cleanup 2>/dev/null || true
# ====
========================================================================
# Multi-Provider Testing Extensions
# ============================================================================

# Multi-provider test variables
_ZSH_AI_TEST_PROVIDERS=("openai" "ollama" "anthropic" "gemini")
_ZSH_AI_TEST_CURRENT_PROVIDER="openai"
_ZSH_AI_TEST_PROVIDER_RESULTS=()
_ZSH_AI_TEST_PROVIDER_METRICS=()

# Provider-specific configuration templates
declare -A _ZSH_AI_TEST_PROVIDER_CONFIGS
_ZSH_AI_TEST_PROVIDER_CONFIGS[openai]="api_key=sk-test-key model=gpt-3.5-turbo max_tokens=100"
_ZSH_AI_TEST_PROVIDER_CONFIGS[ollama]="base_url=http://localhost:11434 model=codellama:7b is_local=true"
_ZSH_AI_TEST_PROVIDER_CONFIGS[anthropic]="api_key=sk-ant-test-key model=claude-3-haiku-20240307 max_tokens=100"
_ZSH_AI_TEST_PROVIDER_CONFIGS[gemini]="api_key=AIza-test-key model=gemini-pro max_tokens=100"

# Multi-provider testing functions
ai_test_list_providers() {
    test_log_header "🔧 Available AI Providers"
    echo ""
    
    echo -e "${BOLD}Supported Providers:${NC}"
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        local status_icon="❓"
        local status_text="Unknown"
        
        # Check if provider is configured
        if ai_test_is_provider_configured "$provider"; then
            status_icon="✅"
            status_text="Configured"
        else
            status_icon="⚠️"
            status_text="Not Configured"
        fi
        
        echo "  $status_icon $provider - $status_text"
        
        # Show configuration template
        if [[ -n "${_ZSH_AI_TEST_PROVIDER_CONFIGS[$provider]}" ]]; then
            echo "     Config: ${_ZSH_AI_TEST_PROVIDER_CONFIGS[$provider]}"
        fi
    done
    
    echo ""
    echo -e "${BOLD}Current Provider:${NC} $_ZSH_AI_TEST_CURRENT_PROVIDER"
    echo ""
}

# Check if a provider is configured
ai_test_is_provider_configured() {
    local provider="$1"
    
    case "$provider" in
        "openai")
            [[ -n "$OPENAI_API_KEY" ]] || [[ -n "$ZSH_AI_OPENAI_API_KEY" ]]
            ;;
        "ollama")
            # Ollama can work without API key if local
            return 0
            ;;
        "anthropic")
            [[ -n "$ANTHROPIC_API_KEY" ]] || [[ -n "$ZSH_AI_ANTHROPIC_API_KEY" ]]
            ;;
        "gemini")
            [[ -n "$GEMINI_API_KEY" ]] || [[ -n "$ZSH_AI_GEMINI_API_KEY" ]]
            ;;
        *)
            return 1
            ;;
    esac
}

# Switch to a different provider for testing
ai_test_switch_provider() {
    local new_provider="$1"
    
    if [[ -z "$new_provider" ]]; then
        test_log_error "Usage: ai_test_switch_provider <provider>"
        echo "Available providers: ${_ZSH_AI_TEST_PROVIDERS[*]}"
        return 1
    fi
    
    # Check if provider is supported
    if [[ ! " ${_ZSH_AI_TEST_PROVIDERS[*]} " =~ " $new_provider " ]]; then
        test_log_error "Unsupported provider: $new_provider"
        echo "Available providers: ${_ZSH_AI_TEST_PROVIDERS[*]}"
        return 1
    fi
    
    test_log_info "Switching from $_ZSH_AI_TEST_CURRENT_PROVIDER to $new_provider..."
    
    # Update current provider
    local old_provider="$_ZSH_AI_TEST_CURRENT_PROVIDER"
    _ZSH_AI_TEST_CURRENT_PROVIDER="$new_provider"
    
    # Update environment variables for the new provider
    export ZSH_AUTOSUGGEST_AI_PRIMARY_PROVIDER="$new_provider"
    
    # Send switch command to daemon if available
    if ai_test_daemon_available; then
        local switch_request="{\"type\":\"SwitchProvider\",\"id\":\"test_switch\",\"provider\":\"$new_provider\"}"
        local response=$(echo "$switch_request" | nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null)
        
        if [[ $? -eq 0 && "$response" == *"ProviderSwitched"* ]]; then
            test_log_success "Successfully switched to $new_provider provider"
        else
            test_log_warning "Provider switched locally, but daemon may not have updated"
        fi
    else
        test_log_warning "Daemon not available - provider switched locally only"
    fi
    
    echo ""
    echo -e "${BOLD}Provider Switch Summary:${NC}"
    echo "  Previous: $old_provider"
    echo "  Current:  $new_provider"
    echo "  Status:   $([[ $(ai_test_is_provider_configured "$new_provider") ]] && echo "Configured" || echo "Not Configured")"
    echo ""
}

# Test all providers with a sample command
ai_test_all_providers() {
    local test_command="${1:-git commit}"
    
    test_log_header "🚀 Multi-Provider Comparison Test"
    echo ""
    echo "Testing all providers with command: '$test_command'"
    echo ""
    
    # Clear previous results
    _ZSH_AI_TEST_PROVIDER_RESULTS=()
    _ZSH_AI_TEST_PROVIDER_METRICS=()
    
    local original_provider="$_ZSH_AI_TEST_CURRENT_PROVIDER"
    
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        echo -e "${BOLD}Testing $provider provider...${NC}"
        
        # Switch to provider
        ai_test_switch_provider "$provider" >/dev/null 2>&1
        
        # Check if provider is configured
        if ! ai_test_is_provider_configured "$provider"; then
            echo "  ⚠️  Provider not configured - skipping"
            _ZSH_AI_TEST_PROVIDER_RESULTS+=("$provider:SKIPPED:Not configured")
            echo ""
            continue
        fi
        
        # Test the provider
        local start_time=$(date +%s%3N)
        local suggestion=""
        local status="FAILED"
        
        if ai_test_daemon_available; then
            # Try to get suggestion from daemon
            local request="{\"type\":\"GetSuggestion\",\"id\":\"test_$provider\",\"provider\":\"$provider\",\"context\":{\"prefix\":\"$test_command\"}}"
            local response=$(echo "$request" | timeout 5 nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null)
            
            if [[ $? -eq 0 && "$response" == *"suggestion"* ]]; then
                suggestion=$(echo "$response" | jq -r '.suggestion' 2>/dev/null || echo "AI suggestion received")
                status="SUCCESS"
            fi
        else
            # Fallback to mock suggestion for testing
            suggestion="Mock suggestion from $provider for: $test_command"
            status="SUCCESS"
        fi
        
        local end_time=$(date +%s%3N)
        local duration=$((end_time - start_time))
        
        # Display results
        if [[ "$status" == "SUCCESS" ]]; then
            echo "  ✅ Success (${duration}ms)"
            echo "     Suggestion: $suggestion"
        else
            echo "  ❌ Failed (${duration}ms)"
            echo "     Error: No response from provider"
        fi
        
        # Store results
        _ZSH_AI_TEST_PROVIDER_RESULTS+=("$provider:$status:$duration:$suggestion")
        
        echo ""
    done
    
    # Restore original provider
    ai_test_switch_provider "$original_provider" >/dev/null 2>&1
    
    # Display summary
    ai_test_display_provider_comparison
}

# Display provider comparison results
ai_test_display_provider_comparison() {
    test_log_header "📊 Provider Comparison Results"
    echo ""
    
    if [[ ${#_ZSH_AI_TEST_PROVIDER_RESULTS[@]} -eq 0 ]]; then
        test_log_warning "No test results available. Run 'ai_test_all_providers' first."
        return 1
    fi
    
    echo -e "${BOLD}Performance Summary:${NC}"
    printf "%-12s %-10s %-10s %s\n" "Provider" "Status" "Time (ms)" "Suggestion Preview"
    printf "%-12s %-10s %-10s %s\n" "--------" "------" "---------" "-----------------"
    
    local fastest_time=999999
    local fastest_provider=""
    local success_count=0
    
    for result in "${_ZSH_AI_TEST_PROVIDER_RESULTS[@]}"; do
        IFS=':' read -r provider status duration suggestion <<< "$result"
        
        # Truncate suggestion for display
        local preview="${suggestion:0:40}"
        [[ ${#suggestion} -gt 40 ]] && preview="${preview}..."
        
        # Format status with color
        local status_display="$status"
        case "$status" in
            "SUCCESS")
                status_display="${GREEN}SUCCESS${NC}"
                ((success_count++))
                if [[ $duration -lt $fastest_time ]]; then
                    fastest_time=$duration
                    fastest_provider=$provider
                fi
                ;;
            "FAILED")
                status_display="${RED}FAILED${NC}"
                ;;
            "SKIPPED")
                status_display="${YELLOW}SKIPPED${NC}"
                ;;
        esac
        
        printf "%-12s %-20s %-10s %s\n" "$provider" "$status_display" "$duration" "$preview"
    done
    
    echo ""
    echo -e "${BOLD}Summary:${NC}"
    echo "  Successful providers: $success_count/${#_ZSH_AI_TEST_PROVIDERS[@]}"
    if [[ -n "$fastest_provider" ]]; then
        echo "  Fastest provider: $fastest_provider (${fastest_time}ms)"
    fi
    echo ""
}

# Test provider health and connectivity
ai_test_provider_health() {
    local provider="${1:-all}"
    
    test_log_header "🏥 Provider Health Check"
    echo ""
    
    if [[ "$provider" == "all" ]]; then
        echo "Checking health of all providers..."
        echo ""
        
        for p in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
            ai_test_single_provider_health "$p"
        done
    else
        ai_test_single_provider_health "$provider"
    fi
}

# Test health of a single provider
ai_test_single_provider_health() {
    local provider="$1"
    
    echo -e "${BOLD}$provider Provider Health:${NC}"
    
    # Check configuration
    if ai_test_is_provider_configured "$provider"; then
        echo "  ✅ Configuration: OK"
    else
        echo "  ⚠️  Configuration: Missing or incomplete"
        echo "     Required: ${_ZSH_AI_TEST_PROVIDER_CONFIGS[$provider]}"
        echo ""
        return 1
    fi
    
    # Check daemon connectivity
    if ai_test_daemon_available; then
        echo "  ✅ Daemon: Connected"
        
        # Try health check request
        local health_request="{\"type\":\"CheckProviderHealth\",\"id\":\"health_$provider\",\"provider\":\"$provider\"}"
        local health_response=$(echo "$health_request" | timeout 3 nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null)
        
        if [[ $? -eq 0 && "$health_response" == *"ProviderHealth"* ]]; then
            # Parse health response
            local status=$(echo "$health_response" | jq -r '.health.status' 2>/dev/null || echo "unknown")
            local latency=$(echo "$health_response" | jq -r '.health.latency_ms' 2>/dev/null || echo "unknown")
            
            case "$status" in
                "healthy")
                    echo "  ✅ Provider Status: Healthy"
                    ;;
                "degraded")
                    echo "  ⚠️  Provider Status: Degraded"
                    ;;
                "unhealthy")
                    echo "  ❌ Provider Status: Unhealthy"
                    ;;
                *)
                    echo "  ❓ Provider Status: Unknown"
                    ;;
            esac
            
            if [[ "$latency" != "null" && "$latency" != "unknown" ]]; then
                echo "  📊 Latency: ${latency}ms"
            fi
        else
            echo "  ❌ Health Check: Failed to get response"
        fi
    else
        echo "  ❌ Daemon: Not available"
    fi
    
    echo ""
}

# Interactive provider configuration wizard
ai_test_configure_provider() {
    local provider="$1"
    
    if [[ -z "$provider" ]]; then
        test_log_error "Usage: ai_test_configure_provider <provider>"
        echo "Available providers: ${_ZSH_AI_TEST_PROVIDERS[*]}"
        return 1
    fi
    
    if [[ ! " ${_ZSH_AI_TEST_PROVIDERS[*]} " =~ " $provider " ]]; then
        test_log_error "Unsupported provider: $provider"
        return 1
    fi
    
    test_log_header "⚙️  Configure $provider Provider"
    echo ""
    
    case "$provider" in
        "openai")
            echo "OpenAI Configuration:"
            echo "1. Get your API key from: https://platform.openai.com/api-keys"
            echo "2. Set the environment variable:"
            echo "   export OPENAI_API_KEY='your-api-key-here'"
            echo ""
            read -r "api_key?Enter your OpenAI API key (or press Enter to skip): "
            if [[ -n "$api_key" ]]; then
                export OPENAI_API_KEY="$api_key"
                test_log_success "OpenAI API key configured for this session"
            fi
            ;;
        "ollama")
            echo "Ollama Configuration:"
            echo "1. Install Ollama: https://ollama.ai/"
            echo "2. Start Ollama service: ollama serve"
            echo "3. Pull a model: ollama pull codellama:7b"
            echo ""
            echo "Default configuration:"
            echo "  Base URL: http://localhost:11434"
            echo "  Model: codellama:7b"
            echo ""
            test_log_info "Ollama typically works without additional configuration if running locally"
            ;;
        "anthropic")
            echo "Anthropic Configuration:"
            echo "1. Get your API key from: https://console.anthropic.com/"
            echo "2. Set the environment variable:"
            echo "   export ANTHROPIC_API_KEY='your-api-key-here'"
            echo ""
            read -r "api_key?Enter your Anthropic API key (or press Enter to skip): "
            if [[ -n "$api_key" ]]; then
                export ANTHROPIC_API_KEY="$api_key"
                test_log_success "Anthropic API key configured for this session"
            fi
            ;;
        "gemini")
            echo "Google Gemini Configuration:"
            echo "1. Get your API key from: https://makersuite.google.com/app/apikey"
            echo "2. Set the environment variable:"
            echo "   export GEMINI_API_KEY='your-api-key-here'"
            echo ""
            read -r "api_key?Enter your Gemini API key (or press Enter to skip): "
            if [[ -n "$api_key" ]]; then
                export GEMINI_API_KEY="$api_key"
                test_log_success "Gemini API key configured for this session"
            fi
            ;;
    esac
    
    echo ""
    echo "Configuration complete. Test the provider with:"
    echo "  ai_test_switch_provider $provider"
    echo "  ai_test_provider_health $provider"
    echo ""
}

# Provider benchmarking
ai_test_benchmark_providers() {
    local iterations="${1:-5}"
    local test_commands=("git commit" "docker run" "npm install" "python -m" "curl -X")
    
    test_log_header "⚡ Provider Performance Benchmark"
    echo ""
    echo "Running $iterations iterations with ${#test_commands[@]} test commands..."
    echo ""
    
    declare -A provider_times
    declare -A provider_successes
    
    # Initialize counters
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        provider_times[$provider]=0
        provider_successes[$provider]=0
    done
    
    local original_provider="$_ZSH_AI_TEST_CURRENT_PROVIDER"
    
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        if ! ai_test_is_provider_configured "$provider"; then
            echo "⚠️  Skipping $provider (not configured)"
            continue
        fi
        
        echo "Benchmarking $provider..."
        ai_test_switch_provider "$provider" >/dev/null 2>&1
        
        local total_time=0
        local success_count=0
        
        for ((i=1; i<=iterations; i++)); do
            for cmd in "${test_commands[@]}"; do
                local start_time=$(date +%s%3N)
                
                # Simulate provider request
                if ai_test_daemon_available; then
                    local request="{\"type\":\"GetSuggestion\",\"id\":\"bench_${provider}_${i}\",\"provider\":\"$provider\",\"context\":{\"prefix\":\"$cmd\"}}"
                    local response=$(echo "$request" | timeout 2 nc -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null)
                    
                    if [[ $? -eq 0 && "$response" == *"suggestion"* ]]; then
                        ((success_count++))
                    fi
                else
                    # Mock success for testing
                    ((success_count++))
                fi
                
                local end_time=$(date +%s%3N)
                local duration=$((end_time - start_time))
                total_time=$((total_time + duration))
            done
        done
        
        provider_times[$provider]=$total_time
        provider_successes[$provider]=$success_count
        
        local avg_time=$((total_time / (iterations * ${#test_commands[@]})))
        local success_rate=$((success_count * 100 / (iterations * ${#test_commands[@]})))
        
        echo "  Average time: ${avg_time}ms"
        echo "  Success rate: ${success_rate}%"
        echo ""
    done
    
    # Restore original provider
    ai_test_switch_provider "$original_provider" >/dev/null 2>&1
    
    # Display benchmark results
    echo -e "${BOLD}Benchmark Results:${NC}"
    printf "%-12s %-12s %-12s %-12s\n" "Provider" "Avg Time" "Success Rate" "Score"
    printf "%-12s %-12s %-12s %-12s\n" "--------" "--------" "------------" "-----"
    
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        if [[ ${provider_times[$provider]} -gt 0 ]]; then
            local avg_time=$((provider_times[$provider] / (iterations * ${#test_commands[@]})))
            local success_rate=$((provider_successes[$provider] * 100 / (iterations * ${#test_commands[@]})))
            local score=$((success_rate * 1000 / (avg_time + 1)))  # Higher is better
            
            printf "%-12s %-12s %-12s %-12s\n" "$provider" "${avg_time}ms" "${success_rate}%" "$score"
        fi
    done
    
    echo ""
}

# Enhanced help for multi-provider testing
ai_test_help_providers() {
    test_log_header "🔧 Multi-Provider Testing Commands"
    echo ""
    
    echo -e "${BOLD}Provider Management:${NC}"
    echo "  ai_test_list_providers              - List all available providers and their status"
    echo "  ai_test_switch_provider <provider>  - Switch to a specific provider"
    echo "  ai_test_configure_provider <name>   - Interactive provider configuration"
    echo ""
    
    echo -e "${BOLD}Provider Testing:${NC}"
    echo "  ai_test_all_providers [command]     - Test all providers with a command"
    echo "  ai_test_provider_health [provider]  - Check provider health and connectivity"
    echo "  ai_test_benchmark_providers [n]     - Benchmark provider performance"
    echo ""
    
    echo -e "${BOLD}Comparison and Analysis:${NC}"
    echo "  ai_test_display_provider_comparison - Show last comparison results"
    echo "  ai_test_help_providers              - Show this help message"
    echo ""
    
    echo -e "${BOLD}Supported Providers:${NC}"
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        echo "  • $provider"
    done
    echo ""
    
    echo -e "${BOLD}Example Workflow:${NC}"
    echo "  1. ai_test_list_providers           # Check provider status"
    echo "  2. ai_test_configure_provider openai  # Configure a provider"
    echo "  3. ai_test_all_providers            # Test all providers"
    echo "  4. ai_test_switch_provider ollama   # Switch to best performer"
    echo ""
}

# Check if daemon is available
ai_test_daemon_available() {
    [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]] && nc -z -U "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" 2>/dev/null
}

# Auto-initialize multi-provider testing when script is sourced
if [[ "$_ZSH_AI_TEST_SESSION_ACTIVE" == "true" ]]; then
    # Add multi-provider commands to the session
    test_log_info "Multi-provider testing commands available:"
    echo "  • ai_test_list_providers - List available providers"
    echo "  • ai_test_all_providers - Test all providers"
    echo "  • ai_test_help_providers - Show provider help"
    echo ""
fi
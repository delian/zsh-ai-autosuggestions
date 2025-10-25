#!/usr/bin/env zsh

# Simple test script for multi-provider functionality
# This script tests the multi-provider functions without the full test framework

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Multi-provider test variables
_ZSH_AI_TEST_PROVIDERS=("openai" "ollama" "anthropic" "gemini")
_ZSH_AI_TEST_CURRENT_PROVIDER="openai"
_ZSH_AI_TEST_PROVIDER_RESULTS=()

# Provider-specific configuration templates
declare -A _ZSH_AI_TEST_PROVIDER_CONFIGS
_ZSH_AI_TEST_PROVIDER_CONFIGS[openai]="api_key=sk-test-key model=gpt-3.5-turbo max_tokens=100"
_ZSH_AI_TEST_PROVIDER_CONFIGS[ollama]="base_url=http://localhost:11434 model=codellama:7b is_local=true"
_ZSH_AI_TEST_PROVIDER_CONFIGS[anthropic]="api_key=sk-ant-test-key model=claude-3-haiku-20240307 max_tokens=100"
_ZSH_AI_TEST_PROVIDER_CONFIGS[gemini]="api_key=AIza-test-key model=gemini-pro max_tokens=100"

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

# List available providers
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
    
    test_log_success "Successfully switched to $new_provider provider"
    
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
    
    local original_provider="$_ZSH_AI_TEST_CURRENT_PROVIDER"
    
    for provider in "${_ZSH_AI_TEST_PROVIDERS[@]}"; do
        echo -e "${BOLD}Testing $provider provider...${NC}"
        
        # Check if provider is configured
        if ! ai_test_is_provider_configured "$provider"; then
            echo "  ⚠️  Provider not configured - skipping"
            _ZSH_AI_TEST_PROVIDER_RESULTS+=("$provider:SKIPPED:Not configured")
            echo ""
            continue
        fi
        
        # Simulate provider test
        local start_time=$(date +%s%3N)
        local suggestion="Mock suggestion from $provider for: $test_command"
        local test_status="SUCCESS"
        local end_time=$(date +%s%3N)
        local duration=$((end_time - start_time))
        
        # Display results
        echo "  ✅ Success (${duration}ms)"
        echo "     Suggestion: $suggestion"
        
        # Store results
        _ZSH_AI_TEST_PROVIDER_RESULTS+=("$provider:$test_status:$duration:$suggestion")
        
        echo ""
    done
    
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
        IFS=':' read -r provider test_status duration suggestion <<< "$result"
        
        # Truncate suggestion for display
        local preview="${suggestion:0:40}"
        [[ ${#suggestion} -gt 40 ]] && preview="${preview}..."
        
        # Format status with color
        local status_display="$test_status"
        case "$test_status" in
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

# Enhanced help for multi-provider testing
ai_test_help_providers() {
    test_log_header "🔧 Multi-Provider Testing Commands"
    echo ""
    
    echo -e "${BOLD}Provider Management:${NC}"
    echo "  ai_test_list_providers              - List all available providers and their status"
    echo "  ai_test_switch_provider <provider>  - Switch to a specific provider"
    echo ""
    
    echo -e "${BOLD}Provider Testing:${NC}"
    echo "  ai_test_all_providers [command]     - Test all providers with a command"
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
    echo "  2. ai_test_all_providers            # Test all providers"
    echo "  3. ai_test_switch_provider ollama   # Switch to best performer"
    echo ""
}

# Main execution
main() {
    test_log_header "🧪 Multi-Provider Testing Demo"
    echo ""
    
    # Demo the functionality
    echo "1. Listing available providers:"
    ai_test_list_providers
    
    echo "2. Testing all providers:"
    ai_test_all_providers "git commit -m"
    
    echo "3. Switching providers:"
    ai_test_switch_provider "ollama"
    ai_test_switch_provider "anthropic"
    
    echo "4. Help information:"
    ai_test_help_providers
}

# If script is executed directly, run demo
if [[ "${BASH_SOURCE[0]}" == "${0}" ]] || [[ "${(%):-%x}" == "${0}" ]]; then
    main "$@"
fi
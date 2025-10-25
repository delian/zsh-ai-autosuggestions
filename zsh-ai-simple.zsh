#!/usr/bin/env zsh

# Simple AI autosuggestions integration for zsh
# Requires manually starting the daemon first

# Configuration
ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET=${ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET:-"/tmp/zsh-ai-daemon.sock"}
ZSH_AUTOSUGGEST_AI_TIMEOUT=${ZSH_AUTOSUGGEST_AI_TIMEOUT:-2}
ZSH_AUTOSUGGEST_AI_ENABLED=${ZSH_AUTOSUGGEST_AI_ENABLED:-true}

# Simple function to send requests to daemon
_zsh_ai_simple_request() {
    local request="$1"
    local socket="$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    local timeout="$ZSH_AUTOSUGGEST_AI_TIMEOUT"
    
    # Check if socket exists
    [[ -S "$socket" ]] || return 1
    
    # Send request with timeout
    echo "$request" | timeout "$timeout" nc -U "$socket" 2>/dev/null
}

# Simple AI suggestion function
_zsh_autosuggest_strategy_ai_simple() {
    local prefix="$1"
    
    # Skip if AI is disabled
    [[ "$ZSH_AUTOSUGGEST_AI_ENABLED" == "true" ]] || return 1
    
    # Skip empty prefixes
    [[ -n "$prefix" ]] || return 1
    
    # Create request with proper structure
    local timestamp=$(date +%s)
    local request="{\"type\":\"GetSuggestion\",\"id\":\"$timestamp\",\"context\":{\"prefix\":\"$prefix\",\"cwd\":\"$PWD\",\"history\":[],\"env_vars\":{},\"git_status\":null,\"timestamp\":{\"secs_since_epoch\":$timestamp,\"nanos_since_epoch\":0}}}"
    
    # Send request and get response
    local response
    response=$(_zsh_ai_simple_request "$request")
    
    # Parse response and extract suggestion
    if [[ -n "$response" ]]; then
        # Simple extraction - look for "suggestion" field
        echo "$response" | grep -o '"suggestion":"[^"]*"' | sed 's/"suggestion":"//' | sed 's/"$//'
    fi
}

# Test function
zsh_ai_simple_test() {
    echo "Testing simple AI integration..."
    
    if [[ ! -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        echo "❌ Daemon socket not found: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
        echo "Please start the daemon first:"
        echo "  OPENAI_API_KEY='your-key' zsh-ai-daemon --socket $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET --config ~/.config/zsh-ai-daemon/config.toml &"
        return 1
    fi
    
    # Test ping
    local ping_response
    ping_response=$(_zsh_ai_simple_request '{"type":"Ping","id":"test"}')
    if [[ -n "$ping_response" ]]; then
        echo "✅ Daemon ping successful: $ping_response"
    else
        echo "❌ Daemon not responding"
        return 1
    fi
    
    # Test suggestion
    echo "Testing suggestion for 'git '..."
    local suggestion
    suggestion=$(_zsh_autosuggest_strategy_ai_simple "git ")
    if [[ -n "$suggestion" ]]; then
        echo "✅ AI suggestion: $suggestion"
    else
        echo "⚠️  No suggestion received (might be normal)"
    fi
    
    echo "✅ Simple integration test complete"
}

# Status function
zsh_ai_simple_status() {
    echo "=== Simple AI Integration Status ==="
    echo "Enabled: $ZSH_AUTOSUGGEST_AI_ENABLED"
    echo "Socket: $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET"
    echo "Timeout: $ZSH_AUTOSUGGEST_AI_TIMEOUT"
    
    if [[ -S "$ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET" ]]; then
        echo "Socket exists: ✅"
        local ping_response
        ping_response=$(_zsh_ai_simple_request '{"type":"Ping","id":"status"}')
        if [[ -n "$ping_response" ]]; then
            echo "Daemon responding: ✅"
        else
            echo "Daemon responding: ❌"
        fi
    else
        echo "Socket exists: ❌"
    fi
}

# Register with zsh-autosuggestions if available
if [[ -n "$ZSH_AUTOSUGGEST_STRATEGY_AI" ]]; then
    echo "Warning: zsh-autosuggestions AI strategy already registered. Using simple version."
fi

# Only register if zsh-autosuggestions is loaded
if (( $+functions[_zsh_autosuggest_bind_widgets] )); then
    # Add our strategy to the list
    ZSH_AUTOSUGGEST_STRATEGY=(ai_simple history completion)
    
    echo "✅ Simple AI strategy registered with zsh-autosuggestions"
    echo "To test: zsh_ai_simple_test"
    echo "To check status: zsh_ai_simple_status"
    echo ""
    echo "To start daemon manually:"
    echo "  OPENAI_API_KEY='your-key' zsh-ai-daemon --socket $ZSH_AUTOSUGGEST_AI_DAEMON_SOCKET --config ~/.config/zsh-ai-daemon/config.toml &"
else
    echo "⚠️  zsh-autosuggestions not loaded. Simple AI functions available but not integrated."
    echo "Available functions: zsh_ai_simple_test, zsh_ai_simple_status"
fi
#!/usr/bin/env zsh

# Test script to verify the debug output fix

echo "Testing AI strategy debug output fix..."

# Disable any existing debug modes
export ZSH_AUTOSUGGEST_AI_DEBUG=false
unset DEBUG
unset VERBOSE

# Source the fixed script
source zsh-ai-strategy.zsh

echo "Script loaded. Debug mode: $ZSH_AUTOSUGGEST_AI_DEBUG"

# Test the AI strategy function directly
echo "Testing AI strategy function..."

# Mock the required functions for testing
_zsh_autosuggest_bind_widgets() { return 0; }

# Test with a simple prefix
echo "Calling _zsh_autosuggest_strategy_ai with 'echo'..."
result=$(_zsh_autosuggest_strategy_ai "echo" 2>&1)
echo "Result: '$result'"

if [[ "$result" == *"suggestion="* ]]; then
    echo "❌ Still seeing debug output: $result"
else
    echo "✅ No debug output detected"
fi

echo "Test complete."
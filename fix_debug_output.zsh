#!/usr/bin/env zsh

# Quick fix for debug output issue
# This script disables debug output that might be causing the "suggestion=''" text

# Disable debug mode if it's enabled
export ZSH_AUTOSUGGEST_AI_DEBUG=false

# Check if there are any debug variables set
if [[ -n "$ZSH_AUTOSUGGEST_AI_DEBUG" && "$ZSH_AUTOSUGGEST_AI_DEBUG" == "true" ]]; then
    echo "Debug mode was enabled, disabling it..."
    export ZSH_AUTOSUGGEST_AI_DEBUG=false
fi

# Check for any other debug-related variables
unset ZSH_AI_DEBUG
unset DEBUG
unset VERBOSE

# Source the main script with debug disabled
source zsh-ai-strategy.zsh

echo "Debug output should now be disabled."
echo "Try typing a command to see if the 'suggestion=' output is gone."
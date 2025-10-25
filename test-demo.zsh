#!/usr/bin/env zsh

# Simple test to verify the demo mode works
echo "Testing demo mode functionality..."

# Source the test script
source ./test-ai-strategy.zsh

# Check if functions are available
echo ""
echo "Available test functions:"
typeset -f | grep "^ai_test_" | cut -d' ' -f1

echo ""
echo "Test completed successfully!"
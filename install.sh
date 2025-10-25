#!/bin/bash

# Legacy installation script - redirects to enhanced installer
# This maintains backward compatibility while using the new installer

echo "AI Strategy Module Installation"
echo "=============================="
echo ""
echo "This script has been updated. Redirecting to the enhanced installer..."
echo ""

# Check if enhanced installer exists
if [[ -f "scripts/install.sh" ]]; then
    exec ./scripts/install.sh "$@"
else
    echo "Error: Enhanced installer not found at scripts/install.sh"
    echo "Please ensure you have the complete package or use the manual installation method."
    exit 1
fi
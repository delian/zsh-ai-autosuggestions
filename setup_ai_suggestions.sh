#!/bin/bash

# Setup script for AI-powered zsh autosuggestions
# This script configures everything needed to use the AI suggestions

set -e

echo "🚀 Setting up AI-powered zsh autosuggestions..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

print_status() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# 1. Install daemon binary
print_status "$YELLOW" "📦 Installing daemon binary..."
mkdir -p ~/.local/bin
if [[ -f "target/release/zsh-ai-daemon" ]]; then
    cp target/release/zsh-ai-daemon ~/.local/bin/
    chmod +x ~/.local/bin/zsh-ai-daemon
    print_status "$GREEN" "✅ Daemon binary installed to ~/.local/bin/"
else
    print_status "$RED" "❌ Daemon binary not found. Run 'cargo build --release' first."
    exit 1
fi

# 2. Create configuration directory and file
print_status "$YELLOW" "⚙️  Setting up configuration..."
mkdir -p ~/.config/zsh-ai-daemon
cp config_complete.toml ~/.config/zsh-ai-daemon/config.toml
print_status "$GREEN" "✅ Configuration file created at ~/.config/zsh-ai-daemon/config.toml"

# 3. Check PATH
if echo "$PATH" | grep -q "$HOME/.local/bin"; then
    print_status "$GREEN" "✅ ~/.local/bin is already in PATH"
else
    print_status "$YELLOW" "📝 Adding ~/.local/bin to PATH..."
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
    export PATH="$HOME/.local/bin:$PATH"
    print_status "$GREEN" "✅ Added ~/.local/bin to PATH and ~/.zshrc"
fi

# 4. Test daemon binary
print_status "$YELLOW" "🔍 Testing daemon binary..."
if command -v zsh-ai-daemon >/dev/null 2>&1; then
    print_status "$GREEN" "✅ Daemon binary is accessible"
    zsh-ai-daemon --help | head -3
else
    print_status "$RED" "❌ Daemon binary not found in PATH"
    exit 1
fi

# 5. Test configuration
print_status "$YELLOW" "🧪 Testing configuration..."
if OPENAI_API_KEY="test-key" zsh-ai-daemon --config ~/.config/zsh-ai-daemon/config.toml --socket /tmp/setup-test.sock &>/dev/null &; then
    local test_pid=$!
    sleep 2
    if kill -0 $test_pid 2>/dev/null; then
        print_status "$GREEN" "✅ Configuration is valid"
        kill $test_pid 2>/dev/null || true
    else
        print_status "$RED" "❌ Configuration test failed"
        exit 1
    fi
else
    print_status "$RED" "❌ Failed to start daemon with test configuration"
    exit 1
fi

# 6. Setup instructions
print_status "$GREEN" "🎉 Setup complete!"
echo ""
print_status "$YELLOW" "📋 Next steps:"
echo "1. Set your OpenAI API key:"
echo "   export OPENAI_API_KEY='your-openai-api-key-here'"
echo ""
echo "2. Add to your ~/.zshrc for persistence:"
echo "   echo 'export OPENAI_API_KEY=\"your-key\"' >> ~/.zshrc"
echo ""
echo "3. Source the AI strategy (or restart your shell):"
echo "   source zsh-ai-strategy.zsh"
echo ""
echo "4. Enable AI in your zsh-autosuggestions:"
echo "   export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)"
echo ""
echo "5. Test it by typing a command prefix like 'git ' and pressing TAB"
echo ""
print_status "$GREEN" "✨ Enjoy AI-powered autosuggestions!"

# Clean up test socket
rm -f /tmp/setup-test.sock
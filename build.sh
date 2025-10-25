#!/bin/bash

# Build script for zsh-ai-daemon

set -e

echo "Building zsh-ai-daemon..."

# Check if Rust is installed
if ! command -v cargo &> /dev/null; then
    echo "Error: Rust/Cargo not found. Please install Rust first."
    echo "Visit: https://rustup.rs/"
    exit 1
fi

# Build the daemon
echo "Compiling Rust daemon..."
cargo build --release

# Check if build was successful
if [ -f "target/release/zsh-ai-daemon" ]; then
    echo "✓ Daemon built successfully"
    echo "Binary location: target/release/zsh-ai-daemon"
else
    echo "✗ Build failed"
    exit 1
fi

# Make shell script executable
chmod +x zsh-ai-strategy.zsh
echo "✓ Shell script made executable"

echo ""
echo "Build complete! Next steps:"
echo "1. Install the daemon: sudo cp target/release/zsh-ai-daemon /usr/local/bin/"
echo "2. Set your OpenAI API key: export OPENAI_API_KEY='your-key-here'"
echo "3. Source the shell script in your .zshrc: source $(pwd)/zsh-ai-strategy.zsh"
echo "4. Add AI strategy to zsh-autosuggestions: ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)"
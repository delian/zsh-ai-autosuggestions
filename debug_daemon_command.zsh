#!/usr/bin/env zsh

# Debug script to see what daemon command is being constructed

echo "=== Debug: Daemon Command Construction ==="

# Set up environment
export PATH="$HOME/.local/bin:$PATH"
export OPENAI_API_KEY="test-key"
export ZSH_AUTOSUGGEST_AI_DEBUG=true

# Source the functions we need
source zsh-ai-strategy.zsh

# Test the daemon binary path function
echo "Testing _zsh_ai_get_daemon_binary_path:"
if daemon_binary=$(_zsh_ai_get_daemon_binary_path); then
    echo "✅ Daemon binary found: $daemon_binary"
else
    echo "❌ Daemon binary not found"
    exit 1
fi

# Test config path function
echo "Testing _zsh_ai_get_user_config_path:"
if config_file=$(_zsh_ai_get_user_config_path); then
    echo "✅ Config file found: $config_file"
else
    echo "❌ Config file not found"
fi

# Construct the daemon command manually (like the script does)
echo "Constructing daemon command:"
local daemon_cmd="'$daemon_binary' --socket '/tmp/debug-daemon.sock'"
if [[ -n "$config_file" ]]; then
    daemon_cmd="$daemon_cmd --config '$config_file'"
fi

echo "Base daemon command: $daemon_cmd"

# Add environment variables
local env_vars=""
[[ -n "$OPENAI_API_KEY" ]] && env_vars="OPENAI_API_KEY='$OPENAI_API_KEY' "
[[ -n "$ANTHROPIC_API_KEY" ]] && env_vars="${env_vars}ANTHROPIC_API_KEY='$ANTHROPIC_API_KEY' "
[[ -n "$GEMINI_API_KEY" ]] && env_vars="${env_vars}GEMINI_API_KEY='$GEMINI_API_KEY' "

local full_cmd="${env_vars}${daemon_cmd}"
echo "Full command with env vars: $full_cmd"

# Test the command
echo "Testing command execution:"
if eval "$full_cmd" &
then
    local daemon_pid=$!
    echo "✅ Daemon started with PID: $daemon_pid"
    sleep 2
    if kill -0 $daemon_pid 2>/dev/null; then
        echo "✅ Daemon is running"
        kill $daemon_pid
        echo "✅ Daemon stopped"
    else
        echo "❌ Daemon died"
    fi
else
    echo "❌ Failed to start daemon"
fi

echo "=== Debug Complete ==="
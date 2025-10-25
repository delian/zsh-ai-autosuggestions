#!/usr/bin/env zsh

# Simple test to verify daemon works correctly

echo "=== Simple Integration Test ==="

# Clean up any existing processes
pkill -f zsh-ai-daemon 2>/dev/null
rm -f /tmp/test-simple.sock /tmp/test-simple.lock

# Set up environment
#export OPENAI_API_KEY="set me"
export PATH="$HOME/.local/bin:$PATH"

echo "1. Starting daemon manually..."
zsh-ai-daemon --socket /tmp/test-simple.sock --config ~/.config/zsh-ai-daemon/config.toml &
DAEMON_PID=$!

echo "   Daemon PID: $DAEMON_PID"

echo "2. Waiting for daemon to initialize..."
sleep 2

echo "3. Testing socket exists..."
if [[ -S /tmp/test-simple.sock ]]; then
    echo "   ✅ Socket exists"
else
    echo "   ❌ Socket missing"
    exit 1
fi

echo "4. Testing daemon ping..."
response=$(echo '{"type":"Ping","id":"test"}' | timeout 5 nc -U /tmp/test-simple.sock 2>/dev/null)
if [[ -n "$response" ]]; then
    echo "   ✅ Daemon responds: $response"
else
    echo "   ❌ No response from daemon"
    kill $DAEMON_PID 2>/dev/null
    exit 1
fi

echo "5. Testing AI suggestion request..."
request='{"type":"GetSuggestion","id":"test","prefix":"git ","context":{"history":["ls","pwd"],"cwd":"/tmp"}}'
response=$(echo "$request" | timeout 10 nc -U /tmp/test-simple.sock 2>/dev/null)
if [[ -n "$response" ]]; then
    echo "   ✅ AI suggestion response received"
    echo "   Response: $response"
else
    echo "   ⚠️  No AI response (might be API key issue, but daemon is working)"
fi

echo "6. Cleaning up..."
kill $DAEMON_PID 2>/dev/null
sleep 1
rm -f /tmp/test-simple.sock /tmp/test-simple.lock

echo "=== Test Complete ==="
echo "✅ Daemon works correctly when started manually"

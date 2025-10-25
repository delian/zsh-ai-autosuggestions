# Test for the core logic of the OpenAI strategy.

# Mock the curl command.
curl() {
  echo -n '{"choices":[{"message":{"content":"test-suggestion"}}]}'
}

# Source the script to be tested.
source "/home/delian/src/kircho/zsh-ai-autosuggestions/src/strategies/openai/init.zsh"

# Run the test.
_zsh_autosuggest_strategy_openai "git "

# Check the result.
if [[ $ZSH_AUTOSUGGEST_SUGGESTION == "test-suggestion" ]]; then
  echo "Test passed!"
else
  echo "Test failed!"
  exit 1
fi

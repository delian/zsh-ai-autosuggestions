# This script implements the core logic for the OpenAI suggestion strategy.

# Function to fetch a suggestion from the OpenAI API.
_zsh_autosuggest_strategy_openai() {
  local suggestion
  suggestion=$(curl -s -f -X POST https://api.openai.com/v1/chat/completions \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $OPENAI_API_KEY" \
    -d '{"model": "gpt-3.5-turbo", "messages": [{"role": "user", "content": "Complete the following zsh command: '$1'"}]}}')

  suggestion=${suggestion#*'"content":"'}
  suggestion=${suggestion%%'"'*}

  if [[ -n $suggestion ]]; then
    ZSH_AUTOSUGGEST_SUGGESTION=$suggestion
  fi
}

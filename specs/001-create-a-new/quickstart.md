# Quickstart: AI Strategy Module

This guide provides instructions on how to use the new AI strategy module for `zsh-autosuggestions`.

## Enabling the OpenAI Strategy

To enable the OpenAI strategy, add the following line to your `.zshrc` file:

```sh
ZSH_AUTOSUGGEST_STRATEGY=(openai history)
```

## Configuring the API Key

To configure your OpenAI API key, set the `OPENAI_API_KEY` environment variable in your `.zshrc` file:

```sh
export OPENAI_API_KEY="your-api-key"
```

## Example Usage

Once the strategy is enabled and the API key is configured, you can start typing commands in your terminal. The AI strategy will automatically provide suggestions as you type.

```sh
$ git comm
# Suggestion: git commit -m "Initial commit"
```

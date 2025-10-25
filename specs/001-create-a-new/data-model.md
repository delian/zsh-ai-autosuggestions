# Data Model: AI Strategy Module

This document outlines the key data entities for the new AI strategy module.

## Configuration

Represents the user-defined settings for the AI strategy.

- **`OPENAI_API_KEY`**: The user's OpenAI API key.
  - **Type**: `string`
  - **Storage**: System environment variable.

## Suggestion

Represents a single command completion returned from a strategy.

- **`text`**: The text of the suggested command.
  - **Type**: `string`

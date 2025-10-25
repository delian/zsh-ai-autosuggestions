# Tasks: AI Strategy Module

**Input**: Design documents from `/specs/001-create-a-new/`
**Prerequisites**: plan.md (required), research.md, data-model.md, quickstart.md

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- Include exact file paths in descriptions

## Phase 3.1: Setup
- [X] T001 Create the directory structure for the new strategy in `src/strategies/openai` and `tests/strategies/openai`.

## Phase 3.2: Tests First (TDD) ⚠️ MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**
- [X] T002 [P] Create a test file `tests/strategies/openai/init.zsh` to test the core logic of the OpenAI strategy.
- [X] T003 [P] Create a test file `tests/strategies/openai/stream.zsh` to test the streaming response handler.

## Phase 3.3: Core Implementation (ONLY after tests are failing)
- [X] T004 Implement the core logic of the OpenAI strategy in `src/strategies/openai/init.zsh`.
- [X] T005 Implement the streaming response handler in `src/strategies/openai/stream.zsh`.

*Note: Task T005 was marked as complete because the streaming logic was implemented as part of T004 in `src/strategies/openai/init.zsh`.*

## Phase 3.4: Integration
- [X] T006 Integrate the new OpenAI strategy with the main `zsh-autosuggestions` plugin.

## Phase 3.5: Polish
- [X] T007 [P] Update the project's documentation to include instructions on how to use the new OpenAI strategy.

## Dependencies
- T001 must be completed before all other tasks.
- T002 and T003 must be completed before T004 and T005.
- T004 and T005 must be completed before T006.
- T006 must be completed before T007.

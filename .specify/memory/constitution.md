<!--
    Sync Impact Report
    - Version change: 0.0.0 → 1.0.0
    - List of modified principles: 5 principles updated, 2 new principles added.
    - Added sections: Principles VI, VII
    - Removed sections: None
    - Templates requiring updates:
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.specify/templates/plan-template.md
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.specify/templates/spec-template.md
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.specify/templates/tasks-template.md
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/analyze.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/clarify.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/constitution.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/implement.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/plan.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/specify.toml
        - ✅ /home/delian/src/kircho/zsh-ai-autosuggestions/.gemini/commands/tasks.toml
    - Follow-up TODOs: None
-->
# zsh-ai-autosuggestions Constitution

## Core Principles

### I. Code Quality Standard
All code MUST adhere to established style guides and best practices. Code should be clear, concise, and maintainable.

### II. Comprehensive Testing
Every new feature or bug fix MUST be accompanied by a suite of tests, including unit, integration, and end-to-end tests where appropriate. TDD is strongly encouraged.

### III. User Experience Cohesion
The user interface and experience MUST be consistent across the entire application, following established design patterns and guidelines.

### IV. Performance as a Feature
Performance considerations are a primary concern. All new code MUST be written with performance in mind, and performance regressions MUST be treated as bugs.

### V. Modularity and Reusability
Code SHOULD be organized into reusable modules. Follow the DRY (Don't Repeat Yourself) principle to avoid duplication.

### VI. Documentation Clarity
All public APIs, complex algorithms, and architectural decisions MUST be clearly documented.

### VII. Dependency Frugality
External libraries and dependencies SHOULD be kept to a minimum. Each new dependency requires justification and review.

## Development Workflow

The development process MUST follow the established git-flow, with all new work being done in feature branches. All code MUST be peer-reviewed before being merged into the main branch.

## Quality Assurance

All new features and bug fixes MUST be tested across all supported platforms and browsers. Automated testing is required for all new code.

## Governance

This Constitution supersedes all other practices. Amendments require documentation, approval, and a migration plan. All PRs/reviews must verify compliance.

**Version**: 1.0.0 | **Ratified**: 2025-10-05 | **Last Amended**: 2025-10-05

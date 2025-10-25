.PHONY: build install clean test test-rust test-shell test-e2e test-all test-coverage check lint help

# Default target
help:
	@echo "Available targets:"
	@echo "  build         - Build the Rust daemon"
	@echo "  install       - Install the daemon and shell integration"
	@echo "  clean         - Clean build artifacts"
	@echo "  check         - Check code without building"
	@echo "  lint          - Run linting and static analysis"
	@echo "  test          - Run Rust unit tests only"
	@echo "  test-rust     - Run Rust unit tests"
	@echo "  test-shell    - Run shell integration tests"
	@echo "  test-e2e      - Run end-to-end tests"
	@echo "  test-all      - Run comprehensive test suite"
	@echo "  test-coverage - Run tests with coverage report"
	@echo "  help          - Show this help message"

# Build the daemon
build:
	@echo "Building zsh-ai-daemon..."
	cargo build --release
	@echo "Build complete!"

# Install the system
install: build
	@echo "Installing AI Strategy Module..."
	./install.sh

# Clean build artifacts
clean:
	cargo clean
	@echo "Clean complete!"

# Check code without building
check:
	cargo check
	cargo clippy -- -D warnings

# Run Rust unit tests only
test:
	cargo test --verbose

# Run Rust unit tests
test-rust:
	@echo "Running Rust unit tests..."
	cargo test --verbose --all-features

# Run shell integration tests
test-shell:
	@echo "Running shell integration tests..."
	@if command -v bats >/dev/null 2>&1; then \
		./tests/run_tests.sh shell; \
	else \
		echo "Error: bats not found. Install bats-core to run shell tests."; \
		echo "See: https://github.com/bats-core/bats-core"; \
		exit 1; \
	fi

# Run end-to-end tests
test-e2e:
	@echo "Running end-to-end tests..."
	@if command -v bats >/dev/null 2>&1; then \
		./tests/run_tests.sh e2e; \
	else \
		echo "Error: bats not found. Install bats-core to run e2e tests."; \
		exit 1; \
	fi

# Run comprehensive test suite
test-all:
	@echo "Running comprehensive test suite..."
	./tests/run_tests.sh all

# Run tests with coverage
test-coverage:
	@echo "Running tests with coverage..."
	@if cargo --list | grep -q tarpaulin; then \
		cargo tarpaulin --out Html --output-dir tests/coverage --timeout 120; \
	else \
		echo "Installing cargo-tarpaulin for coverage..."; \
		cargo install cargo-tarpaulin; \
		cargo tarpaulin --out Html --output-dir tests/coverage --timeout 120; \
	fi

# Run linting and static analysis
lint:
	@echo "Running static analysis..."
	./tests/run_tests.sh lint

# Development build (debug)
dev:
	cargo build
	@echo "Debug build complete!"

# Setup development environment
dev-setup:
	@echo "Setting up development environment..."
	@echo "Installing Rust development tools..."
	rustup component add clippy rustfmt
	@if ! cargo --list | grep -q tarpaulin; then \
		echo "Installing cargo-tarpaulin for coverage..."; \
		cargo install cargo-tarpaulin; \
	fi
	@echo "Development environment setup complete!"
	@echo ""
	@echo "Optional tools for full testing:"
	@echo "  - bats-core: for shell integration tests"
	@echo "  - shellcheck: for shell script linting"
	@echo ""
	@echo "Install with your package manager, e.g.:"
	@echo "  Ubuntu/Debian: sudo apt install bats shellcheck"
	@echo "  macOS: brew install bats-core shellcheck"

# Continuous integration target
ci: lint test-rust
	@echo "CI pipeline completed successfully!"
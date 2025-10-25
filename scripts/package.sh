#!/bin/bash

# Package creation script for AI Strategy Module
# Creates distributable packages for different platforms

set -e

# Configuration
PACKAGE_NAME="zsh-ai-autosuggestions"
VERSION="0.1.0"
BUILD_DIR="build"
DIST_DIR="dist"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Clean and create directories
prepare_directories() {
    log_info "Preparing build directories..."
    
    rm -rf "$BUILD_DIR" "$DIST_DIR"
    mkdir -p "$BUILD_DIR" "$DIST_DIR"
    
    log_success "Directories prepared"
}

# Build binaries for different targets
build_binaries() {
    log_info "Building binaries for multiple targets..."
    
    local targets=(
        "x86_64-unknown-linux-gnu"
        "aarch64-unknown-linux-gnu"
        "x86_64-apple-darwin"
        "aarch64-apple-darwin"
    )
    
    for target in "${targets[@]}"; do
        log_info "Building for target: $target"
        
        if cargo build --release --target "$target" 2>/dev/null; then
            log_success "Built for $target"
            
            # Copy binary to build directory
            local target_dir="$BUILD_DIR/$target"
            mkdir -p "$target_dir"
            
            local binary_name="zsh-ai-daemon"
            if [[ "$target" == *"windows"* ]]; then
                binary_name="zsh-ai-daemon.exe"
            fi
            
            cp "target/$target/release/$binary_name" "$target_dir/"
        else
            log_warning "Failed to build for $target (target may not be installed)"
        fi
    done
}

# Create source package
create_source_package() {
    log_info "Creating source package..."
    
    local source_dir="$BUILD_DIR/source"
    mkdir -p "$source_dir"
    
    # Copy source files
    local files_to_include=(
        "src/"
        "Cargo.toml"
        "Cargo.lock"
        "README.md"
        "LICENSE"
        "Makefile"
        "build.sh"
        "config.example.toml"
        "zsh-ai-strategy.zsh"
        "scripts/"
    )
    
    for item in "${files_to_include[@]}"; do
        if [[ -e "$item" ]]; then
            cp -r "$item" "$source_dir/"
        else
            log_warning "Source item not found: $item"
        fi
    done
    
    # Create source tarball
    local source_package="$DIST_DIR/${PACKAGE_NAME}-${VERSION}-source.tar.gz"
    tar -czf "$source_package" -C "$BUILD_DIR" source/
    
    log_success "Source package created: $source_package"
}

# Create binary packages for each target
create_binary_packages() {
    log_info "Creating binary packages..."
    
    for target_dir in "$BUILD_DIR"/*; do
        if [[ -d "$target_dir" && "$(basename "$target_dir")" != "source" ]]; then
            local target=$(basename "$target_dir")
            log_info "Creating package for $target"
            
            # Create package directory
            local package_dir="$BUILD_DIR/package-$target"
            mkdir -p "$package_dir"
            
            # Copy binary
            cp "$target_dir"/* "$package_dir/"
            
            # Copy additional files
            cp "README.md" "$package_dir/" 2>/dev/null || true
            cp "LICENSE" "$package_dir/" 2>/dev/null || true
            cp "config.example.toml" "$package_dir/"
            cp "zsh-ai-strategy.zsh" "$package_dir/"
            cp -r "scripts/" "$package_dir/" 2>/dev/null || true
            
            # Create installation instructions
            create_install_instructions "$package_dir" "$target"
            
            # Create tarball
            local package_file="$DIST_DIR/${PACKAGE_NAME}-${VERSION}-${target}.tar.gz"
            tar -czf "$package_file" -C "$BUILD_DIR" "package-$target/"
            
            log_success "Binary package created: $package_file"
        fi
    done
}

# Create installation instructions for binary packages
create_install_instructions() {
    local package_dir="$1"
    local target="$2"
    
    cat > "$package_dir/INSTALL.md" << EOF
# Installation Instructions

## AI Strategy Module for zsh-autosuggestions

This package contains pre-built binaries for $target.

### Quick Installation

1. Extract this package to a temporary directory
2. Run the installation script:
   \`\`\`bash
   chmod +x scripts/install.sh
   ./scripts/install.sh --skip-build
   \`\`\`

### Manual Installation

1. Copy the daemon binary to your PATH:
   \`\`\`bash
   sudo cp zsh-ai-daemon /usr/local/bin/
   sudo chmod +x /usr/local/bin/zsh-ai-daemon
   \`\`\`

2. Copy the configuration template:
   \`\`\`bash
   mkdir -p ~/.config/zsh-ai-daemon
   cp config.example.toml ~/.config/zsh-ai-daemon/config.toml
   \`\`\`

3. Add shell integration to your .zshrc:
   \`\`\`bash
   echo "source \$(pwd)/zsh-ai-strategy.zsh" >> ~/.zshrc
   echo "export ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)" >> ~/.zshrc
   \`\`\`

4. Configure your OpenAI API key in ~/.config/zsh-ai-daemon/config.toml

5. Restart your shell or run: source ~/.zshrc

### Requirements

- zsh shell
- zsh-autosuggestions plugin
- jq (JSON processor)
- netcat (nc)
- OpenAI API key

### Uninstallation

Run the uninstall script:
\`\`\`bash
./scripts/uninstall.sh
\`\`\`

For more information, see README.md
EOF
}

# Create checksums
create_checksums() {
    log_info "Creating checksums..."
    
    local checksum_file="$DIST_DIR/checksums.txt"
    
    cd "$DIST_DIR"
    
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum *.tar.gz > checksums.txt
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 *.tar.gz > checksums.txt
    else
        log_warning "No checksum utility found, skipping checksums"
        return
    fi
    
    cd - >/dev/null
    
    log_success "Checksums created: $checksum_file"
}

# Create release notes
create_release_notes() {
    log_info "Creating release notes..."
    
    cat > "$DIST_DIR/RELEASE_NOTES.md" << EOF
# AI Strategy Module v${VERSION}

## Release Notes

### Features

- AI-powered command suggestions using OpenAI GPT models
- Intelligent caching system for performance and cost optimization
- Seamless integration with existing zsh-autosuggestions plugin
- Privacy controls and command sanitization
- High-performance Rust daemon for API communication
- Systemd service support for daemon management
- Comprehensive installation and configuration system

### Installation

Choose the appropriate package for your platform:

- **Linux x86_64**: ${PACKAGE_NAME}-${VERSION}-x86_64-unknown-linux-gnu.tar.gz
- **Linux ARM64**: ${PACKAGE_NAME}-${VERSION}-aarch64-unknown-linux-gnu.tar.gz
- **macOS Intel**: ${PACKAGE_NAME}-${VERSION}-x86_64-apple-darwin.tar.gz
- **macOS Apple Silicon**: ${PACKAGE_NAME}-${VERSION}-aarch64-apple-darwin.tar.gz
- **Source Code**: ${PACKAGE_NAME}-${VERSION}-source.tar.gz

### Requirements

- zsh shell
- zsh-autosuggestions plugin
- OpenAI API key
- jq and netcat utilities

### Quick Start

1. Download and extract the appropriate package
2. Run: \`./scripts/install.sh --skip-build\`
3. Configure your API key in \`~/.config/zsh-ai-daemon/config.toml\`
4. Restart your shell

### Configuration

The daemon can be configured via \`~/.config/zsh-ai-daemon/config.toml\`.
Key settings include:

- OpenAI API key and model selection
- Cache size and TTL settings
- Privacy and security controls
- IPC socket configuration

### Support

For issues and questions:
- Check the README.md for detailed documentation
- Review configuration examples
- Check daemon logs for troubleshooting

### Checksums

Verify package integrity using the provided checksums.txt file.

---

Generated on $(date)
EOF
    
    log_success "Release notes created: $DIST_DIR/RELEASE_NOTES.md"
}

# Display package summary
display_summary() {
    echo ""
    echo "📦 Package Creation Summary"
    echo "=========================="
    echo ""
    echo "Packages created in $DIST_DIR:"
    
    if [[ -d "$DIST_DIR" ]]; then
        ls -la "$DIST_DIR"
    fi
    
    echo ""
    echo "Package contents:"
    echo "  - Pre-built binaries for multiple platforms"
    echo "  - Source code package"
    echo "  - Installation and uninstallation scripts"
    echo "  - Configuration templates"
    echo "  - Documentation and release notes"
    echo "  - Checksums for verification"
    echo ""
    echo "Next steps:"
    echo "  1. Test packages on target platforms"
    echo "  2. Upload to release distribution"
    echo "  3. Update documentation with download links"
}

# Main packaging function
main() {
    echo "AI Strategy Module Packager"
    echo "=========================="
    echo ""
    
    # Parse command line arguments
    local skip_build=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --skip-build)
                skip_build=true
                shift
                ;;
            --version)
                VERSION="$2"
                shift 2
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  --skip-build    Skip building binaries"
                echo "  --version VER   Set package version (default: $VERSION)"
                echo "  --help, -h      Show this help message"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                echo "Use --help for usage information"
                exit 1
                ;;
        esac
    done
    
    # Check if we're in the project directory
    if [[ ! -f "Cargo.toml" ]]; then
        log_error "Cargo.toml not found. Please run this script from the project root directory."
        exit 1
    fi
    
    # Run packaging steps
    prepare_directories
    
    if [[ "$skip_build" == "false" ]]; then
        build_binaries
    fi
    
    create_source_package
    create_binary_packages
    create_checksums
    create_release_notes
    display_summary
    
    log_success "Packaging completed successfully!"
}

# Run main function with all arguments
main "$@"
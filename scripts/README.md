# AI Strategy Module Scripts

This directory contains utility scripts for managing the AI Strategy Module installation, configuration, and operation.

## Installation Scripts

### `install.sh`

Enhanced installation script that provides comprehensive setup with dependency checking and configuration.

**Features:**

- Automatic dependency checking (zsh, jq, netcat, Rust)
- zsh-autosuggestions compatibility verification
- Daemon binary compilation and installation
- Configuration file setup with templates
- Shell integration with backup creation
- Systemd service setup (optional)
- Comprehensive error handling and validation

**Usage:**

```bash
./scripts/install.sh [OPTIONS]

Options:
  --skip-build    Skip building the daemon binary
  --skip-service  Skip systemd service setup
  --help, -h      Show help message
```

### `uninstall.sh`

Safe uninstallation script that removes all components while preserving user data.

**Features:**

- Graceful daemon shutdown
- Complete component removal
- Configuration backup options
- Systemd service cleanup
- Verification of uninstallation

**Usage:**

```bash
./scripts/uninstall.sh [OPTIONS]

Options:
  --force         Skip confirmation prompts
  --keep-config   Preserve configuration directory
  --help, -h      Show help message
```

### `package.sh`

Package creation script for distributing the AI Strategy Module across different platforms.

**Features:**

- Multi-platform binary building
- Source code packaging
- Installation instructions generation
- Checksum creation for verification
- Release notes generation

**Usage:**

```bash
./scripts/package.sh [OPTIONS]

Options:
  --skip-build    Skip building binaries
  --version VER   Set package version
  --help, -h      Show help message
```

## Configuration Management

### `config-manager.sh`

Comprehensive configuration management utility for runtime configuration updates.

**Features:**

- Live configuration viewing and updates
- Configuration file validation
- Backup and restore functionality
- Runtime configuration changes via IPC
- Configuration reset to defaults
- Interactive configuration editing

**Usage:**

```bash
./scripts/config-manager.sh <command> [arguments]

Commands:
  show              Display current configuration
  update <key> <val> Update runtime configuration setting
  reload            Reload configuration from file
  validate          Validate configuration file syntax
  backup            Create configuration backup
  restore [file]    Restore configuration from backup
  reset             Reset configuration to defaults
  edit              Edit configuration file interactively
  stats             Show daemon statistics
```

**Runtime Configuration Keys:**

- `enabled` - Enable/disable AI suggestions (true/false)
- `log_level` - Set logging level (error/warn/info/debug/trace)
- `debug` - Enable debug mode (true/false)
- `monitor_performance` - Enable performance monitoring (true/false)
- `<custom_key>` - Set custom configuration value

## Service Management

### `daemon-manager.sh`

Comprehensive daemon lifecycle management with systemd integration.

**Features:**

- Daemon start/stop/restart operations
- Systemd service management
- Health checking and diagnostics
- Log viewing and following
- Auto-start configuration
- Resource usage monitoring

**Usage:**

```bash
./scripts/daemon-manager.sh <command> [arguments]

Commands:
  start             Start the daemon
  stop              Stop the daemon
  restart           Restart the daemon
  reload            Reload daemon configuration
  enable            Enable daemon auto-start (systemd)
  disable           Disable daemon auto-start (systemd)
  status            Show daemon status and information
  logs [lines]      Show daemon logs (default: 50 lines)
  follow            Follow daemon logs in real-time
  health            Perform daemon health check
```

## Monitoring and Logging

### `monitoring.sh`

Advanced monitoring and performance analysis tools.

**Features:**

- System metrics collection
- Performance trend analysis
- Issue detection and alerting
- Comprehensive reporting
- Continuous monitoring mode
- Metrics cleanup and maintenance

**Usage:**

```bash
./scripts/monitoring.sh <command> [arguments]

Commands:
  collect           Collect current system metrics
  analyze [days]    Analyze performance trends (default: 7 days)
  check             Check for performance issues
  report [file]     Generate performance report
  monitor [interval] Start continuous monitoring (default: 60s)
  cleanup [days]    Clean old metrics (default: 30 days)
```

## File Structure

```
scripts/
├── README.md              # This documentation
├── install.sh             # Enhanced installation script
├── uninstall.sh           # Safe uninstallation script
├── package.sh             # Package creation for distribution
├── config-manager.sh      # Configuration management utility
├── daemon-manager.sh      # Daemon service management
└── monitoring.sh          # Monitoring and performance analysis
```

## Dependencies

### Required Dependencies

- **bash** - Shell scripting environment
- **jq** - JSON processing (for IPC communication)
- **nc (netcat)** - Network communication (for Unix sockets)
- **systemctl** - Systemd service management (optional)

### Optional Dependencies

- **bc** - Mathematical calculations (for monitoring)
- **toml** - TOML validation (for config validation)

### Installation Commands

```bash
# Ubuntu/Debian
sudo apt install jq netcat bc

# CentOS/RHEL
sudo yum install jq netcat bc

# macOS
brew install jq netcat bc
```

## Configuration Files

### Main Configuration

- **Location:** `~/.config/zsh-ai-daemon/config.toml`
- **Template:** `config.example.toml`
- **Format:** TOML

### Systemd Service

- **User Service:** `~/.config/systemd/user/zsh-ai-daemon.service`
- **System Service:** `/etc/systemd/system/zsh-ai-daemon@.service`

### Logs and Metrics

- **Logs:** `~/.local/share/zsh-ai-daemon/logs/`
- **Metrics:** `~/.local/share/zsh-ai-daemon/metrics/`

## Common Workflows

### Initial Setup

```bash
# 1. Install the system
./scripts/install.sh

# 2. Configure API key
./scripts/config-manager.sh edit

# 3. Start the daemon
./scripts/daemon-manager.sh start

# 4. Enable auto-start
./scripts/daemon-manager.sh enable
```

### Maintenance

```bash
# Check daemon health
./scripts/daemon-manager.sh health

# View performance metrics
./scripts/monitoring.sh analyze

# Update configuration
./scripts/config-manager.sh update log_level debug

# View logs
./scripts/daemon-manager.sh logs 100
```

### Troubleshooting

```bash
# Check for issues
./scripts/monitoring.sh check

# Generate diagnostic report
./scripts/monitoring.sh report ~/debug-report.txt

# Restart daemon
./scripts/daemon-manager.sh restart

# Validate configuration
./scripts/config-manager.sh validate
```

### Uninstallation

```bash
# Complete removal
./scripts/uninstall.sh

# Keep configuration
./scripts/uninstall.sh --keep-config
```

## Security Considerations

### File Permissions

- Configuration files are created with `600` permissions (owner read/write only)
- Scripts are executable by owner only
- Socket files use appropriate Unix permissions

### Systemd Security

- Services run with restricted privileges
- Filesystem access is limited to necessary directories
- Network access is controlled
- Resource limits are enforced

### Privacy Controls

- Configuration validation prevents sensitive data exposure
- Command sanitization removes credentials
- Configurable privacy settings for context sharing

## Support and Troubleshooting

### Common Issues

1. **Permission Denied**

   - Ensure scripts are executable: `chmod +x scripts/*.sh`
   - Check file ownership and permissions

2. **Missing Dependencies**

   - Install required packages: `jq`, `netcat`, `bc`
   - Verify Rust/Cargo installation for building

3. **Daemon Won't Start**

   - Check configuration: `./scripts/config-manager.sh validate`
   - Verify API key: `./scripts/config-manager.sh show`
   - Check logs: `./scripts/daemon-manager.sh logs`

4. **IPC Communication Fails**
   - Verify socket exists: `ls -la /tmp/zsh-ai-daemon.sock`
   - Check daemon status: `./scripts/daemon-manager.sh status`
   - Test connectivity: `./scripts/daemon-manager.sh health`

### Getting Help

For additional support:

1. Check the main README.md for project documentation
2. Review configuration examples in `config.example.toml`
3. Use the `--help` option with any script for detailed usage
4. Check systemd logs: `journalctl --user -u zsh-ai-daemon -f`

## Contributing

When adding new scripts:

1. Follow the existing naming convention
2. Include comprehensive help text
3. Add error handling and validation
4. Update this README with new functionality
5. Ensure compatibility with existing scripts

# Frequently Asked Questions (FAQ)

## General Questions

### What is the AI Strategy Module?

The AI Strategy Module is an extension for the popular zsh-autosuggestions plugin that adds AI-powered command completion using OpenAI's GPT models. It provides intelligent suggestions based on your current context, command history, and working environment.

### How does it work?

The system consists of two main components:

1. A high-performance Rust daemon that handles API communication and caching
2. A shell integration script that collects context and communicates with the daemon

When you type a command, the system analyzes your context and either returns a cached suggestion or queries the OpenAI API for a new prediction.

### Is it free to use?

The software itself is open source and free to use. However, you need an OpenAI API key, which requires a paid OpenAI account. API usage costs depend on your usage patterns, but the intelligent caching system minimizes API calls to keep costs low.

## Installation and Setup

### What are the system requirements?

- **Operating System**: Linux or macOS
- **Shell**: Zsh 5.0 or later
- **Dependencies**: jq, netcat (nc)
- **Memory**: At least 100MB available RAM
- **Network**: Internet connection for API access

### Do I need to install Rust to use this?

No, if you download a pre-built binary. Yes, if you want to build from source. Pre-built binaries are available for common platforms.

### Can I use this with other shells besides zsh?

Currently, the system is designed specifically for zsh and integrates with the zsh-autosuggestions plugin. Support for other shells (bash, fish) could be added in the future.

### How do I get an OpenAI API key?

1. Sign up at [OpenAI](https://openai.com)
2. Go to the API section in your account
3. Create a new API key
4. Set up billing (required for API access)
5. Set usage limits to control costs

## Configuration and Usage

### How much does it cost to run?

Costs depend on usage, but the system is designed to be cost-effective:

- Intelligent caching reduces API calls
- Configurable request limits prevent runaway costs
- Typical usage: $1-5 per month for moderate use
- Heavy usage: $10-20 per month

### Can I use different AI models?

Yes, you can configure which OpenAI model to use:

- `gpt-3.5-turbo` (default, faster and cheaper)
- `gpt-4` (more capable but slower and more expensive)
- Other compatible models

### How do I control what information is shared with OpenAI?

The system provides extensive privacy controls:

- **History Sharing**: Enable/disable command history inclusion
- **Environment Variables**: Choose which env vars to share
- **Command Sanitization**: Automatically filter sensitive commands
- **Exclude Patterns**: Define patterns to exclude from context
- **Context Size Limits**: Limit the amount of data sent

### Can I use this offline?

No, the system requires internet access to query the OpenAI API. However:

- Cached suggestions work offline
- The system gracefully falls back to traditional suggestions when offline
- Future versions may support local AI models

## Performance and Reliability

### How fast are the suggestions?

- **Cached suggestions**: < 5ms (nearly instant)
- **API requests**: 200-2000ms depending on network and API load
- **Fallback**: < 10ms to traditional suggestions if AI fails

The system uses streaming responses and aggressive caching to minimize latency.

### What happens if the AI service is down?

The system includes comprehensive fallback mechanisms:

- **Circuit Breaker**: Temporarily disables API calls during outages
- **Automatic Fallback**: Falls back to traditional zsh-autosuggestions
- **Graceful Degradation**: Continues working with reduced functionality
- **Health Monitoring**: Automatically recovers when service returns

### How much memory does it use?

- **Daemon**: 20-100MB depending on cache size
- **Shell Integration**: < 1MB
- **Cache**: Configurable, default 100MB

Memory usage is actively monitored and optimized.

### Does it slow down my shell?

No, the system is designed for minimal shell impact:

- Asynchronous processing doesn't block shell operations
- Intelligent caching reduces API calls
- Fallback mechanisms ensure responsiveness
- Performance monitoring and optimization

## Privacy and Security

### What data is sent to OpenAI?

By default, the system sends:

- Current command prefix
- Current working directory
- Recent command history (configurable)
- Git repository status (if applicable)

You can configure exactly what information is shared.

### Is my data stored by OpenAI?

According to OpenAI's data usage policy:

- API requests may be stored temporarily for abuse monitoring
- Data is not used to train models (for API usage)
- Check OpenAI's current privacy policy for details

### How is sensitive information protected?

Multiple protection layers:

- **Command Sanitization**: Filters commands with sensitive patterns
- **Pattern Exclusion**: Configurable patterns to exclude
- **Context Validation**: Validates all data before sending
- **Local Caching**: Suggestions cached locally, not in cloud
- **Secure Storage**: API keys handled securely

### Can I audit what's being sent?

Yes, enable debug mode to see exactly what data is sent:

```bash
zsh_ai_debug
# Now all API requests will be logged
```

## Troubleshooting

### AI suggestions aren't appearing

Common causes and solutions:

1. **AI disabled**: Check `echo $ZSH_AUTOSUGGEST_AI_ENABLED`
2. **Wrong strategy**: Set `ZSH_AUTOSUGGEST_STRATEGY=(ai history completion)`
3. **Daemon not running**: Run `zsh_ai_status` to check
4. **API key missing**: Set `OPENAI_API_KEY` environment variable

### Suggestions are slow

Optimization steps:

1. **Increase cache size**: `export ZSH_AI_CACHE_SIZE_MB=200`
2. **Reduce timeout**: `export ZSH_AUTOSUGGEST_AI_TIMEOUT=1`
3. **Check network**: Test `ping api.openai.com`
4. **Monitor performance**: Use `zsh_ai_status`

### High memory usage

Memory optimization:

1. **Reduce cache size**: `export ZSH_AI_CACHE_SIZE_MB=50`
2. **Limit context**: `export ZSH_AUTOSUGGEST_AI_CONTEXT_HISTORY_SIZE=5`
3. **Force cleanup**: Run `zsh_ai_reset`

### Getting API errors

Common API issues:

1. **Invalid key**: Check your OpenAI API key
2. **Rate limits**: Reduce request frequency
3. **Billing**: Ensure your OpenAI account has billing set up
4. **Network**: Check internet connectivity

## Advanced Usage

### Can I customize the suggestion format?

Currently, suggestions use the standard zsh-autosuggestions format. Custom formatting could be added in future versions.

### Can I add custom context providers?

Yes, the system is extensible. See the [Developer Guide](DEVELOPMENT.md) for details on adding custom context sources.

### Can I use multiple AI providers?

Currently, only OpenAI is supported. Support for other providers (Anthropic, local models) could be added in the future.

### How do I integrate with my team's workflow?

Consider these approaches:

- **Shared Configuration**: Use consistent configuration across team
- **Custom Exclude Patterns**: Add project-specific sensitive patterns
- **Documentation**: Share setup and usage guidelines
- **Monitoring**: Monitor costs and usage patterns

### Can I contribute to the project?

Yes! Contributions are welcome:

- **Bug Reports**: Report issues on GitHub
- **Feature Requests**: Suggest new features
- **Code Contributions**: Submit pull requests
- **Documentation**: Improve docs and guides
- **Testing**: Help test new features

See the [Developer Guide](DEVELOPMENT.md) for contribution guidelines.

## Comparison with Alternatives

### How does this compare to GitHub Copilot CLI?

| Feature         | AI Strategy Module         | GitHub Copilot CLI  |
| --------------- | -------------------------- | ------------------- |
| **Integration** | Native zsh-autosuggestions | Separate tool       |
| **Performance** | Optimized for shell use    | General purpose     |
| **Caching**     | Intelligent local caching  | Limited caching     |
| **Privacy**     | Configurable data sharing  | GitHub's policy     |
| **Cost**        | OpenAI API costs           | GitHub subscription |
| **Offline**     | Cached suggestions work    | Requires connection |

### How does this compare to shell history search?

| Feature               | AI Strategy Module     | Traditional History     |
| --------------------- | ---------------------- | ----------------------- |
| **Context Awareness** | Full context analysis  | Text matching only      |
| **Suggestions**       | Predictive completions | Historical commands     |
| **Learning**          | Learns from patterns   | Static history          |
| **Accuracy**          | High for new scenarios | High for repeated tasks |
| **Speed**             | Fast with caching      | Very fast               |
| **Setup**             | Requires configuration | Built-in                |

## Future Development

### What features are planned?

Upcoming features:

- **Local AI Models**: Support for local/offline models
- **Plugin System**: Custom suggestion providers
- **Team Collaboration**: Shared suggestions
- **Analytics**: Usage analytics and insights
- **Mobile Support**: Terminal apps on mobile

### How can I stay updated?

- **GitHub**: Watch the repository for updates
- **Releases**: Subscribe to release notifications
- **Documentation**: Check docs for latest features
- **Community**: Join discussions and forums

### Will this always be free?

The open-source software will remain free. However:

- OpenAI API costs are separate
- Premium features might be added in the future
- Enterprise support might be offered

## Getting Help

### Where can I get support?

1. **Documentation**: Check the comprehensive docs
2. **FAQ**: This document covers common issues
3. **Troubleshooting**: See the troubleshooting guide
4. **GitHub Issues**: Report bugs and get help
5. **Community**: Join discussions with other users

### How do I report a bug?

1. **Check existing issues**: Search GitHub issues first
2. **Gather information**: Run `zsh_ai_status` for diagnostics
3. **Reproduce**: Provide clear steps to reproduce
4. **Create issue**: Submit detailed bug report on GitHub

### How do I request a feature?

1. **Check roadmap**: See if feature is already planned
2. **Search issues**: Look for existing feature requests
3. **Create request**: Submit detailed feature request on GitHub
4. **Contribute**: Consider implementing the feature yourself

### What information should I include in bug reports?

Essential information:

- **System**: OS, shell version, installation method
- **Configuration**: Relevant configuration settings
- **Error messages**: Exact error messages
- **Steps**: Clear reproduction steps
- **Diagnostics**: Output from `zsh_ai_status`
- **Logs**: Relevant log entries

Use the diagnostic collection script:

```bash
# This creates a comprehensive diagnostic report
zsh_ai_status > diagnostic-report.txt
```

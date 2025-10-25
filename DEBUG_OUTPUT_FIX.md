# Debug Output Fix for AI Strategy

## Problem
Users are seeing debug output like `suggestion=''` appearing in their terminal when using the AI autosuggestions. This interferes with the clean autosuggestion experience.

## Root Cause
The issue is caused by debug output from various functions being printed to stdout instead of stderr during the autosuggestion process. This can happen when:

1. `ZSH_AUTOSUGGEST_AI_DEBUG=true` is set
2. Functions output debug information during suggestion generation
3. Daemon startup warnings are displayed
4. Error handling functions output status messages

## Solution Applied

### 1. Debug Mode Suppression in Main Function
Modified `_zsh_autosuggest_strategy_ai()` to:
- Temporarily disable debug mode during suggestion generation
- Restore debug mode after completion
- Suppress stderr output from all internal function calls

### 2. Output Redirection
Added `2>/dev/null` to all function calls within the main strategy function to prevent any debug output from reaching the terminal.

### 3. Wrapper Block
Wrapped the main suggestion logic in a block with output suppression to catch any remaining debug output.

## Files Modified
- `zsh-ai-strategy.zsh` - Main strategy function with debug suppression

## Quick Fix Commands

If you're still seeing debug output, run these commands:

```bash
# Disable debug mode
export ZSH_AUTOSUGGEST_AI_DEBUG=false

# Reload the shell script
source zsh-ai-strategy.zsh

# Or use the fix script
source fix_debug_output.zsh
```

## Verification

To test if the fix works:

1. Open a new terminal
2. Type a command prefix (e.g., `git `)
3. You should see clean autosuggestions without any `suggestion=''` text

## Additional Debug Control

You can control debug output with these variables:

```bash
# Completely disable debug output
export ZSH_AUTOSUGGEST_AI_DEBUG=false

# Enable debug output (only when needed for troubleshooting)
export ZSH_AUTOSUGGEST_AI_DEBUG=true

# Check current debug status
echo "Debug mode: $ZSH_AUTOSUGGEST_AI_DEBUG"
```

## If Issues Persist

If you're still seeing debug output:

1. Check if any other debug variables are set:
   ```bash
   env | grep -i debug
   set | grep -i debug
   ```

2. Disable shell debug mode:
   ```bash
   set +x  # Disable command tracing
   set +v  # Disable verbose mode
   ```

3. Restart your shell:
   ```bash
   exec zsh
   ```

4. Use the debug commands to troubleshoot:
   ```bash
   zsh_ai_debug_off  # Explicitly disable debug mode
   zsh_ai_status     # Check system status
   ```

## Prevention

To prevent this issue in the future:
- Don't set `ZSH_AUTOSUGGEST_AI_DEBUG=true` in your shell configuration files
- Use debug mode only temporarily for troubleshooting
- Always disable debug mode when done: `zsh_ai_debug_off`

## Technical Details

The fix works by:
1. Saving the current debug state at function entry
2. Temporarily disabling debug output during suggestion generation
3. Redirecting all stderr output to `/dev/null` for internal function calls
4. Restoring the original debug state before function exit
5. Ensuring only the actual suggestion text reaches stdout

This ensures that zsh-autosuggestions receives clean suggestion text without any debug information mixed in.
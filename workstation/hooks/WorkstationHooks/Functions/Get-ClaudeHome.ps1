function Get-ClaudeHome {
    param([string] $Override)
    if ($Override) {
        return $Override
    }
    # Claude Code moves its user folder when CLAUDE_CONFIG_DIR is set.
    if ($env:CLAUDE_CONFIG_DIR) {
        return $env:CLAUDE_CONFIG_DIR
    }
    Join-Path $HOME '.claude'
}

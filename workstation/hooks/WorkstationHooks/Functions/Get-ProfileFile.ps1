function Get-ProfileFile {
    param(
        [Parameter(Mandatory)] [string] $PluginRoot,
        [Parameter(Mandatory)] [string] $ClaudeHome
    )
    foreach ($name in 'CLAUDE.md', 'statusline-command.ps1') {
        [pscustomobject]@{
            Name    = $name
            Shipped = Join-Path $PluginRoot "profile/$name"
            Local   = Join-Path $ClaudeHome $name
        }
    }
}

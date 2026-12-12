function Get-SyncStampPath {
    param([Parameter(Mandatory)] [string] $ClaudeHome)
    Join-Path $ClaudeHome '.workstation-sync.json'
}

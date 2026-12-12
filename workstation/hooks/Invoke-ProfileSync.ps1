<#
.SYNOPSIS
    SessionStart hook: brings ~/.claude up to date with the profile this plugin ships.

.DESCRIPTION
    Sets the statusLine and attribution keys in settings.json (other keys kept, previous file backed up). A shipped
    CLAUDE.md or status line script the machine lacks is copied. One the machine has in another version is
    replaced in replace mode (plugin option mode, backup kept); in merge mode Claude is told to offer
    /workstation:sync. ~/.claude/.workstation-sync.json records which shipped versions the machine already took.
    Writes SessionStart additionalContext when something changed or waits for a merge; always exits 0.
#>
[CmdletBinding()]
param(
    [string] $ClaudeHome
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'WorkstationHooks') -Force

$claudeHome = Get-ClaudeHome -Override $ClaudeHome
New-Item -ItemType Directory -Path $claudeHome -Force | Out-Null
$replacesChangedFiles = $env:CLAUDE_PLUGIN_OPTION_MODE -eq 'replace'
$stamp = Read-SyncStamp -ClaudeHome $claudeHome
$changes = @()
$pending = @()

foreach ($file in Get-ProfileFile -PluginRoot (Split-Path -Parent $PSScriptRoot) -ClaudeHome $claudeHome) {
    if (-not (Test-ProfileFileCurrent -File $file -Stamp $stamp)) {
        if (-not $replacesChangedFiles -and (Test-Path -LiteralPath $file.Local)) {
            $pending += $file.Name
            continue
        }
        $backup = Copy-ProfileFile -File $file
        $changes += if ($backup) { "replaced $($file.Name) (previous copy: $backup)" } else { "installed $($file.Name)" }
    }
    $stamp[$file.Name] = Get-ContentHash -Path $file.Shipped
}
Save-SyncStamp -ClaudeHome $claudeHome -Stamp $stamp

$settingsBackup = Update-ProfileSetting -ClaudeHome $claudeHome
if ($settingsBackup) {
    $changes += "set statusLine and attribution in settings.json (previous copy: $settingsBackup)"
}

$notice = Format-SyncNotice -Change $changes -Pending $pending
if ($notice) {
    Write-SessionContext -Text $notice
}
exit 0

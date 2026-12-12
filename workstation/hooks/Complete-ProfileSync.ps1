<#
.SYNOPSIS
    Records that this machine merged (or deliberately kept its own) shipped profile files, so the session start
    stops offering /workstation:sync for them until the plugin ships a newer copy.

.PARAMETER Name
    The profile files to record (CLAUDE.md, statusline-command.ps1); all of them when omitted.
#>
[CmdletBinding()]
param(
    [string[]] $Name,
    [string] $ClaudeHome
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'WorkstationHooks') -Force

$claudeHome = Get-ClaudeHome -Override $ClaudeHome
$stamp = Read-SyncStamp -ClaudeHome $claudeHome
foreach ($file in Get-ProfileFile -PluginRoot (Split-Path -Parent $PSScriptRoot) -ClaudeHome $claudeHome) {
    if (-not $Name -or $Name -contains $file.Name) {
        $stamp[$file.Name] = Get-ContentHash -Path $file.Shipped
        Write-Output "Recorded $($file.Name)."
    }
}
Save-SyncStamp -ClaudeHome $claudeHome -Stamp $stamp

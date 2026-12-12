<#
.SYNOPSIS
    PreToolUse hook: refuses a shell command that puts Claude attribution into a commit or PR.

.DESCRIPTION
    Exit 2 blocks the call and hands stderr back to Claude, so it retries without the trailer. Any command
    carrying the text is refused, including one that only writes it into a file: write such files with an
    editing tool instead.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'WorkstationHooks') -Force

if (-not (Test-ClaudeAttribution -Command (Get-PayloadCommand -Payload (Read-HookPayload)))) {
    exit 0
}
[Console]::Error.WriteLine(('Blocked: never add Claude attribution (Co-Authored-By: Claude, noreply@anthropic.com, ' +
    '"Generated with Claude Code") to commits or PRs. Remove it and run the command again.'))
exit 2

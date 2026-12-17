<#
.SYNOPSIS
    PreToolUse hook: blocks a shell command that writes a source file, so the change goes through Edit or Write.

.DESCRIPTION
    The skill gate, the banned-pattern guard and the C# formatter run only on Edit, Write and MultiEdit, so a source
    file written by a shell command skips all of them. Exits 2 with the reason on stderr when a Bash or PowerShell
    command writes a file with an extension the skill gate covers (RequiredSkills.psd1 and the project's
    requiredSkills), outside the excluded folders. The project can switch the guard off (hooks.shellWriteGuard).
#>
[CmdletBinding()]
param(
    [string] $ConfigurationPath = (Join-Path $PSScriptRoot 'RequiredSkills.psd1')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'ConventionHooks') -Force

$payload = Read-HookPayload
$project = Read-ProjectConfiguration -Root (Get-PayloadValue -Payload $payload -Name 'cwd')
if (-not $project.ShellWriteGuard) {
    exit 0
}
$toolInput = if ($payload.PSObject.Properties['tool_input']) { $payload.tool_input } else { $null }
$command = Get-PayloadValue -Payload $toolInput -Name 'command'
if (-not $command) {
    exit 0
}
$configuration = Import-PowerShellDataFile -LiteralPath $ConfigurationPath
$extensions = @(@($configuration.Extensions.Keys) + @($project.RequiredSkills.Keys) | Select-Object -Unique)
$written = @(Find-ShellSourceWrite -Command $command -Extension $extensions |
        Where-Object { Test-GuardedPath -Path $_ -ExcludedFolder $project.ExcludedFolders })
if ($written.Count -eq 0) {
    exit 0
}
[Console]::Error.WriteLine(("This command writes $($written -join ', ') from the shell, which skips the convention " +
    'skill gate, the banned-pattern guard and formatting. Make the change with Edit (Write for a new file) instead; ' +
    'keep the shell for reading, building, testing and git. Only the user can allow shell writes, by setting ' +
    'hooks.shellWriteGuard to false in .claude/conventions.json.'))
exit 2

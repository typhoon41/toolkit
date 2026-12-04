<#
.SYNOPSIS
    PreToolUse hook: blocks an edit in a repository's main checkout until Claude works in a git worktree.

.DESCRIPTION
    Exits 2 with the reason on stderr for a file in a main checkout that git does not ignore. Files outside a
    repository, in a linked worktree or ignored by git pass. The project can switch the guard off
    (hooks.worktreeGuard).
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'ConventionHooks') -Force

$payload = Read-HookPayload
$project = Read-ProjectConfiguration -Root (Get-PayloadValue -Payload $payload -Name 'cwd')
if (-not $project.WorktreeGuard) {
    exit 0
}
$toolInput = if ($payload.PSObject.Properties['tool_input']) { $payload.tool_input } else { $null }
$path = Get-PayloadValue -Payload $toolInput -Name 'file_path'
if (-not $path) {
    $path = Get-PayloadValue -Payload $toolInput -Name 'notebook_path'
}
if (-not $path -or -not (Test-MainCheckoutFile -Path $path)) {
    exit 0
}
[Console]::Error.WriteLine(("$(Split-Path -Leaf $path) is in a repository's main checkout, which stays untouched. " +
    'Work in a git worktree: call EnterWorktree (or run git worktree add), then retry the edit at the same path ' +
    'inside the worktree. Only the user can allow edits in the main checkout, by setting hooks.worktreeGuard to ' +
    'false in .claude/conventions.json.'))
exit 2

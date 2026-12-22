<#
.SYNOPSIS
    Sets the variable MutationBaseCommit to the last commit older than -Days days; empty when there is none.

.DESCRIPTION
    Run from the project's checkout with full history (fetchDepth: 0).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidateRange(1, 366)] [int] $Days
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

try {
    $commit = Get-WindowBaseCommit -Days $Days
    $scope = if ($commit) { "code changed since $commit" } else { "everything: no commit is older than $Days days" }
    Write-ReleaseLog "Mutating $scope"
    Set-PipelineVariable -Name MutationBaseCommit -Value $commit
}
catch {
    Write-PipelineIssue -Type error -Message $_.Exception.Message
    exit 1
}

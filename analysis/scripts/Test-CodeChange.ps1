<#
.SYNOPSIS
    Sets the output variable HasChanges to true when the last -Days days hold a commit under one of -Path.

.DESCRIPTION
    Run from the project's checkout with full history (fetchDepth: 0). -Path takes ';'-separated paths, as a
    template passes a list; the default '.' means the whole repository.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 366)] [int] $Days = 7,
    [string] $Path = '.'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

try {
    $paths = @($Path -split ';')
    $count = Get-RecentCommitCount -Days $Days -Path $paths
    Write-ReleaseLog "Commits in the last $Days days under $($paths -join ', '): $count"
    Set-PipelineVariable -Name HasChanges -Value ($count -gt 0).ToString().ToLowerInvariant() -Output
}
catch {
    Write-PipelineIssue -Type error -Message $_.Exception.Message
    exit 1
}

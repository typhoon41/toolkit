<#
.SYNOPSIS
    Sets the output variables RunName (<last main build>-analysis) and RunNameCounted for jobs/run-counter.yml.

.DESCRIPTION
    RunNameCounted is 'false' when the run keeps its name: the pipeline sets its own, or no main build was found.
    The token comes from SYSTEM_ACCESSTOKEN; a public Azure DevOps project needs none.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $BuildNumber,
    [Parameter(Mandatory)] [string] $ProjectUrl,
    [Parameter(Mandatory)] [string] $RepositoryId,
    [Parameter(Mandatory)] [string] $RepositoryType,
    [Parameter(Mandatory)] [int] $DefinitionId,
    [string] $ReleaseBranch = 'refs/heads/main'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

try {
    $mainBuild = @{
        ProjectUrl           = $ProjectUrl
        RepositoryId         = $RepositoryId
        RepositoryType       = $RepositoryType
        Branch               = $ReleaseBranch
        AnalysisDefinitionId = $DefinitionId
        Token                = $env:SYSTEM_ACCESSTOKEN
    }
    $runName = Get-AnalysisRunName -BuildNumber $BuildNumber -MainBuild $mainBuild
    Set-PipelineVariable -Name RunName -Value $runName -Output
    Set-PipelineVariable -Name RunNameCounted -Value ($runName -ne '').ToString().ToLowerInvariant() -Output
}
catch {
    Write-PipelineIssue -Type error -Message $_.Exception.Message
    exit 1
}

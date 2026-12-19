<#
.SYNOPSIS
    Uploads every *.sarif under -Directory to GitHub code scanning, one category per file name.

.DESCRIPTION
    The token comes from GITHUB_SARIF_TOKEN (fine-grained, Code scanning alerts: Read and write). Without it the
    script warns and uploads nothing; an upload GitHub refuses fails the step.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Directory,
    [Parameter(Mandatory)] [string] $CommitSha,
    [Parameter(Mandatory)] [string] $Ref,
    [string] $Repository,
    [string] $ApiUrl = 'https://api.github.com'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

try {
    if (-not $Repository) {
        $Repository = Get-GitHubRepositoryName
    }
    $client = New-GitHubClient -Repository $Repository -Token $env:GITHUB_SARIF_TOKEN -ApiUrl $ApiUrl
    if (-not $client.HasToken) {
        Write-PipelineIssue -Type warning -Message 'GitHubSarifToken is not set: results stay in the run and are not uploaded to GitHub code scanning (analysis/docs/ADOPTING.md).'
        exit 0
    }
    foreach ($file in Get-ChildItem -Path $Directory -Filter '*.sarif' -Recurse -File) {
        $uploadId = Publish-CodeScanningSarif -Client $client -Path $file.FullName -CommitSha $CommitSha -Ref $Ref
        Write-ReleaseLog "Uploaded $($file.Name) to $Repository code scanning (upload $uploadId)."
    }
}
catch {
    Write-PipelineIssue -Type error -Message $_.Exception.Message
    exit 1
}

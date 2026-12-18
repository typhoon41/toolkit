<#
.SYNOPSIS
    Writes the run's Summary tab from the SARIF files under -Directory and the analysis jobs' results.

.DESCRIPTION
    -BlockingTools and -JobResults are ';'-separated ('gitleaks;semgrep', 'Quality=Succeeded;Zap=Skipped').
    Exits 1 when a blocking tool reported an error or a warning, after the summary is written.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Directory,
    [Parameter(Mandatory)] [string] $OutputPath,
    [string] $BlockingTools = '',
    [string] $JobResults = '',
    [string] $Repository = '',
    [string] $SonarCloudProject = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

try {
    $blocking = @($BlockingTools -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $results = @(Get-ChildItem -Path $Directory -Filter '*.sarif' -Recurse -File |
        ForEach-Object { Get-SarifToolResult -Path $_.FullName -BlockingTool $blocking })
    $codeScanningUrl = if ($Repository) { "https://github.com/$Repository/security/code-scanning" } else { '' }
    $sonarCloudUrl = if ($SonarCloudProject) { "https://sonarcloud.io/project/overview?id=$([uri]::EscapeDataString($SonarCloudProject))" } else { '' }
    $markdown = ConvertTo-AnalysisSummaryMarkdown -ToolResult $results -JobResult (ConvertFrom-JobResultList $JobResults) `
        -CodeScanningUrl $codeScanningUrl -SonarCloudUrl $sonarCloudUrl
    Set-Content -Path $OutputPath -Value $markdown -Encoding utf8
    Write-Host "##vso[task.uploadsummary]$OutputPath"

    $failing = @($results | Where-Object { $_.Fails() })
    foreach ($result in $failing) {
        Write-PipelineIssue -Type error -Message "$($result.Tool) is blocking and reported $($result.Errors) error(s) and $($result.Warnings) warning(s)."
    }
    if ($failing.Count -gt 0) {
        exit 1
    }
}
catch {
    Write-PipelineIssue -Type error -Message $_.Exception.Message
    exit 1
}

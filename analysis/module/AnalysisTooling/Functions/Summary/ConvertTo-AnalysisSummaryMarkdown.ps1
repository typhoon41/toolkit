function ConvertTo-AnalysisSummaryMarkdown {
    param(
        [AnalysisToolResult[]] $ToolResult = @(),
        [Collections.IDictionary] $JobResult = [ordered]@{},
        [string] $CodeScanningUrl,
        [string] $SonarCloudUrl
    )
    $sections = @(
        ConvertTo-FindingTableMarkdown -ToolResult $ToolResult
        if ($JobResult.Count -gt 0) { ConvertTo-JobTableMarkdown -JobResult $JobResult }
    )
    $links = @(
        if ($CodeScanningUrl) { "[GitHub code scanning]($CodeScanningUrl)" }
        if ($SonarCloudUrl) { "[SonarQube Cloud]($SonarCloudUrl)" }
    )
    if ($links.Count -gt 0) {
        $sections += "Details: $($links -join ' · '). Reports of the other tools are in the run's artifacts."
    }
    Protect-LogText ($sections -join "`n`n")
}

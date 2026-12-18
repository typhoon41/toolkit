function ConvertTo-FindingTableMarkdown {
    param([AnalysisToolResult[]] $ToolResult = @())
    if ($ToolResult.Count -eq 0) {
        return "## Findings`n`nNo SARIF results in this run."
    }
    $rows = foreach ($result in $ToolResult | Sort-Object Tool) {
        $gate = if (-not $result.Blocking) { 'report only' } elseif ($result.Fails()) { '**fails**' } else { 'passes' }
        "| $($result.Tool) | $($result.Errors) | $($result.Warnings) | $($result.Notes) | $gate |"
    }
    (@('## Findings', '', '| Tool | Errors | Warnings | Notes | Gate |', '|---|---:|---:|---:|---|') + $rows) -join "`n"
}

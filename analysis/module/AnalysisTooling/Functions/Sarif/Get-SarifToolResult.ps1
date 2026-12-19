function Get-SarifToolResult {
    # The tool is named after the file (gitleaks.sarif → gitleaks), the name skipTools and blockingTools use.
    param(
        [Parameter(Mandatory)] [string] $Path,
        [string[]] $BlockingTool = @()
    )
    $tool = [IO.Path]::GetFileNameWithoutExtension($Path)
    $levels = @{ error = 0; warning = 0; note = 0 }
    foreach ($run in @((Read-SarifDocument -Path $Path).runs)) {
        $results = if ($run.PSObject.Properties['results']) { @($run.results) } else { @() }
        foreach ($result in $results) {
            # SARIF's default level is warning; 'none' marks a passing check, not a finding.
            $level = if ($result.PSObject.Properties['level'] -and $result.level) { [string]$result.level } else { 'warning' }
            if ($levels.ContainsKey($level)) {
                $levels[$level]++
            }
        }
    }
    [AnalysisToolResult]::new($tool, $levels.error, $levels.warning, $levels.note, $BlockingTool -contains $tool)
}

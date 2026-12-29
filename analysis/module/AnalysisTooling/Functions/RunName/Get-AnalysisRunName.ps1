function Get-AnalysisRunName {
    # Empty when the run keeps the name it has; a failed lookup only warns, because a name must not stop the analysis.
    param(
        [Parameter(Mandatory)] [string] $BuildNumber,
        [Parameter(Mandatory)] [hashtable] $MainBuild      # the parameters of Get-MainBuildNumber
    )
    if (-not (Test-DefaultBuildNumber -BuildNumber $BuildNumber)) {
        Write-ReleaseLog "The run already has a name: $BuildNumber"
        return ''
    }
    try {
        $mainBuildNumber = Get-MainBuildNumber @MainBuild
    }
    catch {
        Write-PipelineIssue -Type warning -Message "The run keeps its default name, the last main build could not be read: $($_.Exception.Message)"
        return ''
    }
    if (-not $mainBuildNumber) {
        Write-PipelineIssue -Type warning -Message "The run keeps its default name: no named CI run of $($MainBuild.Branch) was found in this Azure DevOps project."
        return ''
    }
    "$mainBuildNumber-analysis"
}

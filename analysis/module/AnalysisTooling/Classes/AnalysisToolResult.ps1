class AnalysisToolResult {
    [string] $Tool
    [int] $Errors
    [int] $Warnings
    [int] $Notes
    [bool] $Blocking

    AnalysisToolResult([string] $tool, [int] $errors, [int] $warnings, [int] $notes, [bool] $blocking) {
        $this.Tool = $tool
        $this.Errors = $errors
        $this.Warnings = $warnings
        $this.Notes = $notes
        $this.Blocking = $blocking
    }

    # Notes are advice; only errors and warnings of a blocking tool fail the run.
    [bool] Fails() {
        return $this.Blocking -and ($this.Errors + $this.Warnings) -gt 0
    }

    [int] Total() {
        return $this.Errors + $this.Warnings + $this.Notes
    }
}

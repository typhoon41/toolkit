function Read-SyncStamp {
    # Name of each profile file -> hash of the shipped copy this machine last took or merged.
    param([Parameter(Mandatory)] [string] $ClaudeHome)
    $path = Get-SyncStampPath -ClaudeHome $ClaudeHome
    if (-not (Test-Path -LiteralPath $path)) {
        return @{}
    }
    Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
}

function Save-SyncStamp {
    param(
        [Parameter(Mandatory)] [string] $ClaudeHome,
        [Parameter(Mandatory)] [hashtable] $Stamp
    )
    $Stamp | ConvertTo-Json | Set-Content -LiteralPath (Get-SyncStampPath -ClaudeHome $ClaudeHome) -Encoding utf8NoBOM
}

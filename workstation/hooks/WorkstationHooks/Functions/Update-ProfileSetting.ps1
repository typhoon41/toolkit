function Update-ProfileSetting {
    # Sets only the keys the profile needs in settings.json and keeps every other one. Returns the backup of the
    # previous file when something changed, '' when nothing did.
    param([Parameter(Mandatory)] [string] $ClaudeHome)
    $path = Join-Path $ClaudeHome 'settings.json'
    $settings = if (Test-Path -LiteralPath $path) {
        Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    } else {
        [ordered]@{}
    }
    $statusLineScript = (Join-Path $ClaudeHome 'statusline-command.ps1') -replace '\\', '/'
    $wanted = [ordered]@{
        statusLine  = [ordered]@{ type = 'command'; command = "pwsh -NoProfile -File $statusLineScript" }
        attribution = [ordered]@{ commit = ''; pr = '' }
    }
    $changed = $false
    foreach ($key in $wanted.Keys) {
        $current = if ($settings.Contains($key)) { $settings[$key] | ConvertTo-Json -Depth 64 -Compress } else { '' }
        if ($current -ne ($wanted[$key] | ConvertTo-Json -Depth 64 -Compress)) {
            $settings[$key] = $wanted[$key]
            $changed = $true
        }
    }
    if (-not $changed) {
        return ''
    }
    $backup = ''
    if (Test-Path -LiteralPath $path) {
        $backup = "$path.bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Copy-Item -LiteralPath $path -Destination $backup
    }
    $settings | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath $path -Encoding utf8NoBOM
    $backup
}

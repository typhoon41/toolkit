function Copy-ProfileFile {
    # Returns the backup of the replaced local copy, or '' when there was none.
    param([Parameter(Mandatory)] [pscustomobject] $File)
    $backup = ''
    if (Test-Path -LiteralPath $File.Local) {
        $backup = "$($File.Local).bak-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Copy-Item -LiteralPath $File.Local -Destination $backup
    }
    Copy-Item -LiteralPath $File.Shipped -Destination $File.Local
    $backup
}

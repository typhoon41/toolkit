function Get-ContentHash {
    # Line endings are left out, so a checkout with CRLF matches the shipped LF copy.
    param([Parameter(Mandatory)] [string] $Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return ''
    }
    $text = (Get-Content -LiteralPath $Path -Raw) -replace "`r`n", "`n"
    $bytes = [Text.Encoding]::UTF8.GetBytes($text)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}

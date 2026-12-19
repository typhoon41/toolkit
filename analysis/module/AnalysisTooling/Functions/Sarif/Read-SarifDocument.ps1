function Read-SarifDocument {
    param([Parameter(Mandatory)] [string] $Path)
    $document = Get-Content -Path $Path -Raw | ConvertFrom-Json -Depth 100
    if (-not $document.PSObject.Properties['runs'] -or $null -eq $document.runs) {
        throw "$Path is not a SARIF log: it has no 'runs'."
    }
    $document
}

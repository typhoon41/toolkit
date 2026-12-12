function Test-ProfileFileCurrent {
    # Current when the machine holds the shipped copy, or already took or merged this shipped version: local
    # edits made after a sync are kept until the plugin ships a newer copy.
    param(
        [Parameter(Mandatory)] [pscustomobject] $File,
        [Parameter(Mandatory)] [hashtable] $Stamp
    )
    $shippedHash = Get-ContentHash -Path $File.Shipped
    ($shippedHash -eq (Get-ContentHash -Path $File.Local)) -or ($Stamp[$File.Name] -eq $shippedHash)
}

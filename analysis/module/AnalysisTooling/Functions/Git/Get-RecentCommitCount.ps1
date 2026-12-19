function Get-RecentCommitCount {
    param(
        [Parameter(Mandatory)] [ValidateRange(1, 366)] [int] $Days,
        [string[]] $Path = @('.')
    )
    $paths = @($Path | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($paths.Count -eq 0) {
        $paths = @('.')
    }
    # A bare -- would end PowerShell's own parameters, so git would never see it.
    [int](Invoke-Git rev-list --count "--since=$Days days ago" HEAD '--' @paths)
}

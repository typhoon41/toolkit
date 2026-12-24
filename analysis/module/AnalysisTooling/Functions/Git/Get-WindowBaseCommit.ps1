# Empty when no commit is older than the window.
function Get-WindowBaseCommit {
    param([Parameter(Mandatory)] [ValidateRange(1, 366)] [int] $Days)
    "$(Invoke-Git rev-list --max-count=1 --first-parent "--before=$Days days ago" HEAD)"
}

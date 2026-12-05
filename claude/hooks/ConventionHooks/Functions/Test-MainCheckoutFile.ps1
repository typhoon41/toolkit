function Test-MainCheckoutFile {
    # True for a file in a repository's main checkout that git does not ignore. A linked worktree has its own git-dir
    # under the common one, which is how the two are told apart. A path that does not exist yet is resolved from its
    # nearest existing folder. Any git failure, a missing git included, counts as false, so the guard never blocks on
    # its own error.
    param([Parameter(Mandatory)] [string] $Path)
    if (-not (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)) {
        return $false
    }
    $folder = Split-Path -Parent ([IO.Path]::GetFullPath($Path))
    while ($folder -and -not (Test-Path -LiteralPath $folder -PathType Container)) {
        $folder = Split-Path -Parent $folder
    }
    if (-not $folder) {
        return $false
    }
    $state = @(& git -C $folder rev-parse --path-format=absolute --is-inside-work-tree --git-dir --git-common-dir 2>$null)
    if ($LASTEXITCODE -ne 0 -or $state.Count -ne 3 -or $state[0] -ne 'true' -or $state[1] -ne $state[2]) {
        return $false
    }
    # check-ignore exits 0 for an ignored path, 1 for one git would track, 128 on an error.
    & git -C $folder check-ignore -q -- $Path 2>$null
    $LASTEXITCODE -eq 1
}

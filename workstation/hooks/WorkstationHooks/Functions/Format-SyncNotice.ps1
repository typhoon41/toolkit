function Format-SyncNotice {
    param(
        [string[]] $Change = @(),
        [string[]] $Pending = @()
    )
    $lines = @()
    if ($Change.Count -gt 0) {
        $lines += "The workstation plugin updated ~/.claude at session start: $($Change -join '; '). " +
            'Mention it to the user in one line at your first reply.'
    }
    if ($Pending.Count -gt 0) {
        $lines += "The workstation plugin ships a newer $($Pending -join ' and ') than this machine's ~/.claude " +
            '(merge mode). Tell the user once, in one line at your first reply, and offer /workstation:sync to ' +
            'merge it. Do not merge it without being asked.'
    }
    $lines -join "`n"
}

function Find-ShellSourceWrite {
    # The files with one of the extensions that a shell command writes: through a redirection or tee, an in-place
    # editor (sed -i, perl -i), or a script or cmdlet that writes files (Python open(..., 'w'), Node writeFileSync,
    # Set-Content, Out-File, ...). For the last two every such file the command names counts, so a heredoc that
    # writes a script which rewrites a source file is caught as well. A script run from a file is not seen.
    param(
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $Command,
        [Parameter(Mandatory)] [string[]] $Extension
    )
    $extensions = ($Extension | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $file = "[`"']?(?<path>[^\s`"'<>|;&()]+(?:$extensions))[`"']?(?=$|[\s`"'<>|;&)])"
    $redirected = @(
        [regex]::Matches($Command, "(?<![<>&\w])\d?>>?\|?\s*$file", 'IgnoreCase')
        [regex]::Matches($Command, "\btee\b(?:\s+-{1,2}[\w-]+)*\s+$file", 'IgnoreCase')
    )
    $writesNamedFiles = $Command -match '(?i)\b(?:sed|perl)\b[^|;&\n]*\s-\w*i' -or
        $Command -match '(?i)\bopen\([^)]*,\s*(?:mode\s*=\s*)?[''"][wax]|\.write_(?:text|bytes)\(|\bwriteFile(?:Sync)?\(|\bWriteAll(?:Text|Lines|Bytes)\(|\b(?:Set-Content|Add-Content|Out-File)\b'
    $named = if ($writesNamedFiles) { @([regex]::Matches($Command, "(?<![\w.])$file", 'IgnoreCase')) } else { @() }
    @($redirected + $named) | ForEach-Object { $_.Groups['path'].Value } | Select-Object -Unique
}

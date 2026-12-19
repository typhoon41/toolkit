Set-StrictMode -Version Latest

# Git, GitHub API and pipeline logging come from the release tooling; nothing is copied here.
Import-Module (Join-Path $PSScriptRoot '../../../release/module/ReleaseTooling') -Force

foreach ($folder in 'Classes', 'Functions') {
    foreach ($file in Get-ChildItem -Path (Join-Path $PSScriptRoot $folder) -Filter '*.ps1' -Recurse) {
        . $file.FullName
    }
}

Export-ModuleMember -Function *

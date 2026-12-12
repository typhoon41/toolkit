BeforeAll {
    $script:SyncScript = Join-Path $PSScriptRoot '../hooks/Invoke-ProfileSync.ps1'
    $script:CompleteScript = Join-Path $PSScriptRoot '../hooks/Complete-ProfileSync.ps1'
    $script:ShippedInstructions = Join-Path $PSScriptRoot '../profile/CLAUDE.md'

    function New-ClaudeHome {
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        New-Item -ItemType Directory -Path $folder | Out-Null
        $folder
    }

    function Invoke-Sync {
        param([string] $ClaudeHome, [string] $Mode = 'merge')
        $pwsh = (Get-Process -Id $PID).Path
        $previousMode = $env:CLAUDE_PLUGIN_OPTION_MODE
        try {
            $env:CLAUDE_PLUGIN_OPTION_MODE = $Mode
            $output = '{"hook_event_name":"SessionStart"}' |
                & $pwsh -NoProfile -NonInteractive -File $script:SyncScript -ClaudeHome $ClaudeHome 2>&1
        }
        finally {
            $env:CLAUDE_PLUGIN_OPTION_MODE = $previousMode
        }
        $text = ($output | Out-String).Trim()
        [pscustomobject]@{
            ExitCode = $LASTEXITCODE
            Context  = if ($text) { ($text | ConvertFrom-Json).hookSpecificOutput.additionalContext } else { '' }
        }
    }

    function Get-Backup {
        param([string] $ClaudeHome, [string] $Name)
        @(Get-ChildItem -LiteralPath $ClaudeHome -Filter "$Name.bak-*")
    }
}

Describe 'Invoke-ProfileSync.ps1' {
    It 'installs the profile into an empty folder and points the status line at it' {
        $claudeHome = New-ClaudeHome

        $result = Invoke-Sync -ClaudeHome $claudeHome

        $result.ExitCode | Should -Be 0
        $result.Context | Should -Match 'installed CLAUDE\.md; installed statusline-command\.ps1'
        Get-Content (Join-Path $claudeHome 'CLAUDE.md') -Raw | Should -Be (Get-Content $ShippedInstructions -Raw)
        $settings = Get-Content (Join-Path $claudeHome 'settings.json') -Raw | ConvertFrom-Json
        $settings.statusLine.command | Should -Be "pwsh -NoProfile -File $(($claudeHome -replace '\\', '/'))/statusline-command.ps1"
    }

    It 'says nothing on the next session when nothing changed' {
        $claudeHome = New-ClaudeHome
        Invoke-Sync -ClaudeHome $claudeHome | Out-Null

        (Invoke-Sync -ClaudeHome $claudeHome).Context | Should -BeNullOrEmpty
    }

    It 'keeps every other setting and backs up the previous settings file' {
        $claudeHome = New-ClaudeHome
        Set-Content (Join-Path $claudeHome 'settings.json') '{"model":"opus","enabledPlugins":{"a@b":true},"attribution":{"commit":"x","pr":""}}'

        Invoke-Sync -ClaudeHome $claudeHome | Out-Null

        $settings = Get-Content (Join-Path $claudeHome 'settings.json') -Raw | ConvertFrom-Json -AsHashtable
        @($settings.model, $settings.enabledPlugins['a@b'], $settings.attribution.commit) | Should -Be @('opus', $true, '')
        (Get-Backup -ClaudeHome $claudeHome -Name 'settings.json').Count | Should -Be 1
    }

    It 'leaves a different local CLAUDE.md alone in merge mode and offers /workstation:sync' {
        $claudeHome = New-ClaudeHome
        Set-Content (Join-Path $claudeHome 'CLAUDE.md') '## Local rules'

        $result = Invoke-Sync -ClaudeHome $claudeHome

        Get-Content (Join-Path $claudeHome 'CLAUDE.md') -Raw | Should -Match '^## Local rules'
        $result.Context | Should -Match 'newer CLAUDE\.md .*/workstation:sync'
    }

    It 'stops offering the merge once it is recorded' {
        $claudeHome = New-ClaudeHome
        Set-Content (Join-Path $claudeHome 'CLAUDE.md') '## Local rules'
        Invoke-Sync -ClaudeHome $claudeHome | Out-Null

        & (Get-Process -Id $PID).Path -NoProfile -File $CompleteScript -Name 'CLAUDE.md' -ClaudeHome $claudeHome | Out-Null

        (Invoke-Sync -ClaudeHome $claudeHome).Context | Should -BeNullOrEmpty
    }

    It 'replaces a different local CLAUDE.md in replace mode and keeps a backup' {
        $claudeHome = New-ClaudeHome
        Set-Content (Join-Path $claudeHome 'CLAUDE.md') '## Local rules'

        $result = Invoke-Sync -ClaudeHome $claudeHome -Mode 'replace'

        Get-Content (Join-Path $claudeHome 'CLAUDE.md') -Raw | Should -Be (Get-Content $ShippedInstructions -Raw)
        Get-Content (Get-Backup -ClaudeHome $claudeHome -Name 'CLAUDE.md')[0].FullName -Raw | Should -Match '^## Local rules'
        $result.Context | Should -Match 'replaced CLAUDE\.md'
    }

    It 'keeps local edits made after a sync until a newer copy ships, even in replace mode' {
        $claudeHome = New-ClaudeHome
        Invoke-Sync -ClaudeHome $claudeHome -Mode 'replace' | Out-Null
        Add-Content (Join-Path $claudeHome 'CLAUDE.md') '- A machine-only rule.'

        Invoke-Sync -ClaudeHome $claudeHome -Mode 'replace' | Out-Null

        Get-Content (Join-Path $claudeHome 'CLAUDE.md') -Raw | Should -Match 'A machine-only rule'
    }
}

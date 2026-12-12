BeforeAll {
    $script:GuardScript = Join-Path $PSScriptRoot '../hooks/Invoke-AttributionGuard.ps1'

    function Invoke-Guard {
        param([string] $Command)
        $payload = @{ hook_event_name = 'PreToolUse'; tool_name = 'Bash'; tool_input = @{ command = $Command } }
        $output = $payload | ConvertTo-Json -Compress |
            & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $script:GuardScript 2>&1
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output | Out-String) }
    }
}

Describe 'Invoke-AttributionGuard.ps1' {
    It 'blocks a commit carrying <Name>' -ForEach @(
        @{ Name = 'a Co-Authored-By trailer'; Command = 'git commit -m "fix: x" -m "Co-Authored-By: Claude <x@y.z>"' }
        @{ Name = 'the Anthropic noreply address'; Command = 'git commit -m "fix: x" -m "By <noreply@anthropic.com>"' }
        @{ Name = 'a generated-with line'; Command = 'gh pr create --body "Generated with [Claude Code](https://x)"' }
    ) {
        $result = Invoke-Guard -Command $Command
        $result.ExitCode | Should -Be 2
        $result.Output | Should -Match 'never add Claude attribution'
    }

    It 'lets a commit without attribution through' {
        (Invoke-Guard -Command 'git commit -m "fix(calendar): keep the slot"').ExitCode | Should -Be 0
    }

    It 'lets a payload without a command through' {
        $output = '{"hook_event_name":"PreToolUse","tool_input":{}}' |
            & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $GuardScript 2>&1
        $LASTEXITCODE | Should -Be 0
    }
}

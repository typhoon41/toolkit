BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../hooks/ConventionHooks') -Force
    $script:GuardScript = Join-Path $PSScriptRoot '../hooks/Invoke-WorktreeGuard.ps1'

    function Invoke-Git {
        param([string] $Folder, [string[]] $Argument)
        & git -C $Folder -c user.name=Test -c user.email=test@example.com @Argument 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "git $Argument failed in $Folder"
        }
    }

    function New-RepositoryWithWorktree {
        $root = Join-Path $TestDrive ([guid]::NewGuid())
        $main = Join-Path $root 'main'
        New-Item -ItemType Directory -Path (Join-Path $main 'src') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $main 'src/week.ts') -Value 'export const week = 7;'
        Set-Content -LiteralPath (Join-Path $main '.gitignore') -Value 'scratch/'
        Invoke-Git -Folder $main -Argument @('init', '-q', '-b', 'main')
        Invoke-Git -Folder $main -Argument @('add', '.')
        Invoke-Git -Folder $main -Argument @('commit', '-q', '-m', 'initial')
        $linked = Join-Path $main '.claude/worktrees/feature'
        Invoke-Git -Folder $main -Argument @('worktree', 'add', '-q', '-b', 'feature', $linked)
        [pscustomobject]@{ Main = $main; Linked = $linked; Outside = $root }
    }

    function Invoke-Guard {
        param([string] $Root, [string] $Path, [string] $Tool = 'Edit', [switch] $WithoutGit)
        $key = if ($Tool -eq 'NotebookEdit') { 'notebook_path' } else { 'file_path' }
        $payload = @{ hook_event_name = 'PreToolUse'; cwd = $Root; tool_name = $Tool; tool_input = @{ $key = $Path } }
        $pwsh = (Get-Process -Id $PID).Path
        $searchPath = $env:PATH
        try {
            if ($WithoutGit) {
                # Only the folder of pwsh itself stays on PATH, which holds no git.
                $env:PATH = Split-Path -Parent $pwsh
            }
            $output = $payload | ConvertTo-Json -Depth 5 -Compress | & $pwsh -NoProfile -NonInteractive -File $script:GuardScript 2>&1
        }
        finally {
            $env:PATH = $searchPath
        }
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output | Out-String) }
    }
}

Describe 'Invoke-WorktreeGuard.ps1' {
    BeforeAll {
        $script:Repository = New-RepositoryWithWorktree
    }

    It 'blocks an edit of a tracked file in the main checkout, naming EnterWorktree' {
        $result = Invoke-Guard -Root $Repository.Main -Path (Join-Path $Repository.Main 'src/week.ts')
        $result.ExitCode | Should -Be 2
        $result.Output | Should -Match 'week\.ts is in a repository''s main checkout'
        $result.Output | Should -Match 'EnterWorktree'
    }

    It 'blocks a new file in a main-checkout folder that does not exist yet' {
        $result = Invoke-Guard -Root $Repository.Main -Path (Join-Path $Repository.Main 'src/calendar/slot.ts')
        $result.ExitCode | Should -Be 2
    }

    It 'blocks a notebook edit in the main checkout' {
        $result = Invoke-Guard -Root $Repository.Main -Path (Join-Path $Repository.Main 'analysis.ipynb') -Tool 'NotebookEdit'
        $result.ExitCode | Should -Be 2
    }

    It 'allows an edit in a linked worktree' {
        $result = Invoke-Guard -Root $Repository.Linked -Path (Join-Path $Repository.Linked 'src/week.ts')
        $result.ExitCode | Should -Be 0
    }

    It 'allows a file git ignores' {
        $result = Invoke-Guard -Root $Repository.Main -Path (Join-Path $Repository.Main 'scratch/notes.md')
        $result.ExitCode | Should -Be 0
    }

    It 'allows a file outside any repository' {
        $result = Invoke-Guard -Root $Repository.Outside -Path (Join-Path $Repository.Outside 'plan.md')
        $result.ExitCode | Should -Be 0
    }

    It 'allows the edit when git is not installed' {
        $result = Invoke-Guard -Root $Repository.Main -Path (Join-Path $Repository.Main 'src/week.ts') -WithoutGit
        $result.ExitCode | Should -Be 0
        $result.Output | Should -BeNullOrEmpty
    }

    It 'allows a main-checkout edit when the project switches the guard off' {
        $root = New-RepositoryWithWorktree
        New-Item -ItemType Directory -Path (Join-Path $root.Main '.claude') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root.Main '.claude/conventions.json') -Value '{ "hooks": { "worktreeGuard": false } }'
        $result = Invoke-Guard -Root $root.Main -Path (Join-Path $root.Main 'src/week.ts')
        $result.ExitCode | Should -Be 0
    }
}

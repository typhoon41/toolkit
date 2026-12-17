BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../hooks/ConventionHooks') -Force
    $script:GuardScript = Join-Path $PSScriptRoot '../hooks/Invoke-ShellWriteGuard.ps1'
    $script:SourceExtensions = @('.cs', '.ts', '.html', '.scss')

    function Invoke-Guard {
        param([string] $Command, [string] $Root = $TestDrive, [string] $Tool = 'Bash')
        $payload = @{ hook_event_name = 'PreToolUse'; session_id = 'session-1'; cwd = $Root; tool_name = $Tool; tool_input = @{ command = $Command } }
        $output = $payload | ConvertTo-Json -Depth 5 -Compress | & pwsh -NoProfile -NonInteractive -File $script:GuardScript 2>&1
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output | Out-String) }
    }
}

Describe 'Find-ShellSourceWrite' {
    It 'finds <Path> written by <Case>' -ForEach @(
        @{ Case = 'a heredoc'; Command = "cat > src/Service.cs <<'EOF'`nclass Service {}`nEOF"; Path = 'src/Service.cs' }
        @{ Case = 'an appending redirection'; Command = 'echo "x" >> app/page.ts'; Path = 'app/page.ts' }
        @{ Case = 'a quoted redirection target'; Command = 'printf x > "app/card.scss"'; Path = 'app/card.scss' }
        @{ Case = 'tee'; Command = 'echo x | tee -a app/page.html'; Path = 'app/page.html' }
        @{ Case = 'sed -i'; Command = "sed -i 's/x =>/entry =>/' src/Validator.cs"; Path = 'src/Validator.cs' }
        @{ Case = 'perl -pi'; Command = "perl -pi -e 's/a/b/' app/page.ts"; Path = 'app/page.ts' }
        @{ Case = 'Python open for writing'; Command = "python - <<'EOF'`nopen('src/Service.cs', 'w').write(text)`nEOF"; Path = 'src/Service.cs' }
        @{ Case = 'Python write_text'; Command = "python -c `"Path('app/page.ts').write_text(text)`""; Path = 'app/page.ts' }
        @{ Case = 'Node writeFileSync'; Command = "node -e `"fs.writeFileSync('app/page.ts', text)`""; Path = 'app/page.ts' }
        @{ Case = 'Set-Content'; Command = "(Get-Content src/Service.cs) -replace 'a','b' | Set-Content src/Service.cs"; Path = 'src/Service.cs' }
        @{ Case = 'Out-File'; Command = "'x' | Out-File -FilePath app/page.html"; Path = 'app/page.html' }
    ) {
        Find-ShellSourceWrite -Command $Command -Extension $script:SourceExtensions | Should -Be $Path
    }

    It 'finds nothing in <Case>' -ForEach @(
        @{ Case = 'reading a source file'; Command = 'cat src/Service.cs | grep -n class' }
        @{ Case = 'a build with redirected output'; Command = 'dotnet build > build.log 2>&1' }
        @{ Case = 'output thrown away'; Command = 'npm run lint 2>/dev/null; dotnet test > $null' }
        @{ Case = 'a source file read by sed'; Command = "sed -n '1,20p' src/Service.cs" }
        @{ Case = 'a source file read by Python'; Command = "python -c `"print(open('src/Service.cs').read())`"" }
        @{ Case = 'git'; Command = 'git add src/Service.cs && git commit -m "feat: add service"' }
        @{ Case = 'a comparison'; Command = '[ "$count" -gt 0 ] && echo more' }
    ) {
        Find-ShellSourceWrite -Command $Command -Extension $script:SourceExtensions | Should -BeNullOrEmpty
    }
}

Describe 'Invoke-ShellWriteGuard.ps1' {
    It 'blocks a shell write to a source file and names it' {
        $result = Invoke-Guard "cat > src/Service.cs <<'EOF'`nclass Service {}`nEOF"
        $result.ExitCode | Should -Be 2
        $result.Output | Should -Match 'src/Service\.cs'
        $result.Output | Should -Match 'Edit'
    }

    It 'blocks a PowerShell write as well' {
        (Invoke-Guard "Set-Content -Path src/Service.cs -Value 'x'" -Tool 'PowerShell').ExitCode | Should -Be 2
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'reading and building'; Command = 'cat src/Service.cs; dotnet build > build.log' }
        @{ Case = 'a write into an excluded folder'; Command = 'echo x > obj/Generated.cs' }
        @{ Case = 'a generated file'; Command = 'echo x > src/Labels.Designer.cs' }
        @{ Case = 'a file of an ungated extension'; Command = 'echo x > notes.md' }
    ) {
        (Invoke-Guard $Command).ExitCode | Should -Be 0
    }

    It 'allows shell writes when the project switches the guard off' {
        $root = Join-Path $TestDrive 'project'
        New-Item -ItemType Directory -Path (Join-Path $root '.claude') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root '.claude/conventions.json') -Value '{ "hooks": { "shellWriteGuard": false } }'
        (Invoke-Guard 'echo x > src/Service.cs' -Root $root).ExitCode | Should -Be 0
    }

    It 'guards an extension the project maps to skills' {
        $root = Join-Path $TestDrive 'mapped'
        New-Item -ItemType Directory -Path (Join-Path $root '.claude') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root '.claude/conventions.json') -Value '{ "requiredSkills": { ".razor": ["code-design"] } }'
        (Invoke-Guard 'echo x > Pages/Index.razor' -Root $root).ExitCode | Should -Be 2
    }
}

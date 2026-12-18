BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

    function New-TestCommit {
        param([string] $File, [int] $DaysAgo)
        $date = (Get-Date).AddDays(-$DaysAgo).ToString('yyyy-MM-ddTHH:mm:ss')
        $directory = Split-Path $File -Parent
        if ($directory) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }
        Add-Content -Path $File -Value $DaysAgo
        git add -- $File
        $env:GIT_AUTHOR_DATE = $date
        $env:GIT_COMMITTER_DATE = $date
        git -c user.name=Test -c user.email=test@example.com commit --quiet -m "chore: change $File"
        Remove-Item Env:GIT_AUTHOR_DATE, Env:GIT_COMMITTER_DATE
    }
}

Describe 'Get-RecentCommitCount' {
    BeforeEach {
        Push-Location (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid())))
        git init --quiet
        New-TestCommit -File 'Site/old.cs' -DaysAgo 30
    }

    AfterEach {
        Pop-Location
    }

    It 'counts nothing when the window holds no commit' {
        Get-RecentCommitCount -Days 7 | Should -Be 0
    }

    It 'counts commits inside the window' {
        New-TestCommit -File 'Site/new.cs' -DaysAgo 2
        Get-RecentCommitCount -Days 7 | Should -Be 1
    }

    It 'counts only commits under the given paths' {
        New-TestCommit -File 'docs/readme.md' -DaysAgo 1
        Get-RecentCommitCount -Days 7 -Path 'Site', 'Directory.Build.props' | Should -Be 0
    }

    It 'treats blank paths as the whole repository' {
        New-TestCommit -File 'docs/readme.md' -DaysAgo 1
        Get-RecentCommitCount -Days 7 -Path ' ', '' | Should -Be 1
    }
}

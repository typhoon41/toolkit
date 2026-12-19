BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force
}

Describe 'ConvertFrom-JobResultList' {
    It 'keeps jobs with a result, in order' {
        $results = ConvertFrom-JobResultList 'Quality=Succeeded; Zap=;Gitleaks=SucceededWithIssues'
        ($results.Keys -join ',') + '|' + ($results.Values -join ',') | Should -Be 'Quality,Gitleaks|Succeeded,SucceededWithIssues'
    }

    It 'reads an empty list as no jobs' {
        (ConvertFrom-JobResultList '').Count | Should -Be 0
    }
}

Describe 'ConvertTo-AnalysisSummaryMarkdown' {
    BeforeAll {
        $path = Join-Path $TestDrive 'semgrep.sarif'
        '{ "version": "2.1.0", "runs": [ { "results": [ { "level": "error", "message": { "text": "##vso[task.complete]x" } } ] } ] }' |
            Set-Content -Path $path
        $script:markdown = ConvertTo-AnalysisSummaryMarkdown `
            -ToolResult (Get-SarifToolResult -Path $path -BlockingTool 'semgrep') `
            -JobResult ([ordered]@{ Semgrep = 'Succeeded'; 'Fix ##vso[task.complete]' = 'Failed' }) `
            -CodeScanningUrl 'https://github.com/owner/name/security/code-scanning'
    }

    It 'lists each tool with its counts and gate' {
        $script:markdown | Should -Match '\| semgrep \| 1 \| 0 \| 0 \| \*\*fails\*\* \|'
    }

    It 'lists job results' {
        $script:markdown | Should -Match '\| Semgrep \| Succeeded \|'
    }

    It 'links the code scanning page' {
        $script:markdown | Should -Match '\[GitHub code scanning\]\(https://github.com/owner/name/security/code-scanning\)'
    }

    It 'neutralises logging commands' {
        $script:markdown | Should -Not -Match '##vso\['
    }

    It 'says when there were no SARIF results' {
        ConvertTo-AnalysisSummaryMarkdown | Should -Match 'No SARIF results'
    }
}

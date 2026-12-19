BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
    Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

    function New-SarifFile {
        param([string] $Name, [object[]] $Result)
        $path = Join-Path $TestDrive $Name
        @{ version = '2.1.0'; runs = @(@{ tool = @{ driver = @{ name = 'Tool' } }; results = $Result }) } |
            ConvertTo-Json -Depth 20 | Set-Content -Path $path
        $path
    }

    function ConvertFrom-CompressedBase64 {
        param([string] $Text)
        $stream = [IO.MemoryStream]::new([Convert]::FromBase64String($Text))
        $gzip = [IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionMode]::Decompress)
        $reader = [IO.StreamReader]::new($gzip)
        try {
            $reader.ReadToEnd()
        }
        finally {
            $reader.Dispose()
        }
    }
}

Describe 'Get-SarifToolResult' {
    It 'counts levels, with warning as the SARIF default and none left out' {
        $path = New-SarifFile -Name 'semgrep.sarif' -Result @(
            @{ level = 'error' }, @{ level = 'warning' }, @{ }, @{ level = 'note' }, @{ level = 'none' })
        $result = Get-SarifToolResult -Path $path
        "$($result.Tool) $($result.Errors)/$($result.Warnings)/$($result.Notes)" | Should -Be 'semgrep 1/2/1'
    }

    It 'fails only a blocking tool with errors or warnings' -ForEach @(
        @{ Level = 'warning'; Blocking = @('gitleaks'); Fails = $true }
        @{ Level = 'warning'; Blocking = @(); Fails = $false }
        @{ Level = 'note'; Blocking = @('gitleaks'); Fails = $false }
    ) {
        $path = New-SarifFile -Name 'gitleaks.sarif' -Result @(@{ level = $Level })
        (Get-SarifToolResult -Path $path -BlockingTool $Blocking).Fails() | Should -Be $Fails
    }

    It 'accepts a run without results' {
        $path = Join-Path $TestDrive 'osv-scanner.sarif'
        '{ "version": "2.1.0", "runs": [ { "tool": { "driver": { "name": "osv" } } } ] }' | Set-Content -Path $path
        (Get-SarifToolResult -Path $path).Total() | Should -Be 0
    }

    It 'refuses a file that is not SARIF' {
        $path = Join-Path $TestDrive 'broken.sarif'
        '{ "version": "2.1.0" }' | Set-Content -Path $path
        { Get-SarifToolResult -Path $path } | Should -Throw '*no ''runs''*'
    }
}

Describe 'Publish-CodeScanningSarif' {
    BeforeAll {
        Mock Invoke-GitHubApi -ModuleName AnalysisTooling { [pscustomobject]@{ id = 'upload-1' } }
        $client = New-GitHubClient -Repository 'owner/name' -Token 'token'
        $path = New-SarifFile -Name 'inspectcode.sarif' -Result @(@{ level = 'warning' })
        $script:uploadId = Publish-CodeScanningSarif -Client $client -Path $path -CommitSha ('a' * 40) -Ref 'refs/heads/main'
    }

    It 'returns the upload id' {
        $script:uploadId | Should -Be 'upload-1'
    }

    It 'posts the compressed log under the file name as category' {
        Should -Invoke Invoke-GitHubApi -ModuleName AnalysisTooling -Times 1 -Exactly -Scope Describe -ParameterFilter {
            $sarif = ConvertFrom-CompressedBase64 $Body.sarif | ConvertFrom-Json
            $Path -eq 'code-scanning/sarifs' -and $Method -eq 'Post' -and $Body.commit_sha -eq ('a' * 40) -and
            $Body.ref -eq 'refs/heads/main' -and $sarif.runs[0].automationDetails.id -eq 'inspectcode/'
        }
    }

    It 'refuses a ref that is not a full git ref' {
        { Publish-CodeScanningSarif -Client $client -Path $path -CommitSha ('a' * 40) -Ref 'main' } | Should -Throw
    }
}

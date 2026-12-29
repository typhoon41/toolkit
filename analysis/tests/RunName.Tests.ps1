BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../release/module/ReleaseTooling') -Force
    Import-Module (Join-Path $PSScriptRoot '../module/AnalysisTooling') -Force

    $script:mainBuild = @{
        ProjectUrl           = 'https://dev.azure.com/owner/project'
        RepositoryId         = 'owner/name'
        RepositoryType       = 'GitHub'
        Branch               = 'refs/heads/main'
        AnalysisDefinitionId = 3
        Token                = 'token'
    }

    function New-Build {
        param([string] $BuildNumber, [int] $DefinitionId = 2)
        [pscustomobject]@{ buildNumber = $BuildNumber; definition = [pscustomobject]@{ id = $DefinitionId } }
    }

    function New-BuildList {
        param([string[]] $BuildNumber)
        [pscustomobject]@{ value = @($BuildNumber | Where-Object { $_ } | ForEach-Object { New-Build -BuildNumber $_ }) }
    }
}

Describe 'Test-DefaultBuildNumber' {
    It 'recognises only the Azure default: <Number>' -ForEach @(
        @{ Number = '20261227.1'; Expected = $true }
        @{ Number = '20261227.12'; Expected = $true }
        @{ Number = '0.10.1.4'; Expected = $false }
        @{ Number = '1.0.20261227.1'; Expected = $false }
        @{ Number = '20261227.1-analysis'; Expected = $false }
    ) {
        Test-DefaultBuildNumber -BuildNumber $Number | Should -Be $Expected
    }
}

Describe 'Get-MainBuildNumber' {
    It 'takes the newest usable number: <Because>' -ForEach @(
        @{ Because = 'newest first'; Numbers = @('0.11.0.1', '0.10.1.4'); Expected = '0.11.0.1' }
        @{ Because = 'not named yet'; Numbers = @('20261228.1', '1.0.0.2'); Expected = '1.0.0.2' }
        @{ Because = 'free text'; Numbers = @('Nightly build 7', '0.1.10'); Expected = '0.1.10' }
        @{ Because = 'nothing usable'; Numbers = @('20261228.1'); Expected = $null }
        @{ Because = 'no builds'; Numbers = @(); Expected = $null }
    ) {
        $builds = New-BuildList -BuildNumber $Numbers
        Mock Invoke-RestMethod -ModuleName AnalysisTooling { $builds }.GetNewClosure()

        Get-MainBuildNumber @mainBuild | Should -Be $Expected
    }

    It 'skips runs of the analysis itself' {
        $builds = [pscustomobject]@{ value = @(
                New-Build -BuildNumber '0.11.0.1-analysis.1' -DefinitionId 3
                New-Build -BuildNumber '0.11.0.1'
            )
        }
        Mock Invoke-RestMethod -ModuleName AnalysisTooling { $builds }.GetNewClosure()

        Get-MainBuildNumber @mainBuild | Should -Be '0.11.0.1'
    }

    It 'asks for CI runs of any status and result' {
        $builds = New-BuildList -BuildNumber '0.11.0.1'
        Mock Invoke-RestMethod -ModuleName AnalysisTooling { $builds }.GetNewClosure()

        Get-MainBuildNumber @mainBuild

        Should -Invoke Invoke-RestMethod -ModuleName AnalysisTooling -Times 1 -Exactly -ParameterFilter {
            $names = ($Body.Keys | Sort-Object) -join ','
            $Uri -eq 'https://dev.azure.com/owner/project/_apis/build/builds' -and
            $names -eq '$top,api-version,branchName,queryOrder,reasonFilter,repositoryId,repositoryType' -and
            $Body.repositoryId -eq 'owner/name' -and $Body.repositoryType -eq 'GitHub' -and
            $Body.branchName -eq 'refs/heads/main' -and $Body.reasonFilter -eq 'individualCI,batchedCI' -and
            $Body.queryOrder -eq 'queueTimeDescending' -and $Headers.Authorization -eq 'Bearer token'
        }
    }

    It 'sends no authorization without a token' {
        $builds = New-BuildList -BuildNumber '0.11.0.1'
        Mock Invoke-RestMethod -ModuleName AnalysisTooling { $builds }.GetNewClosure()
        $anonymous = $mainBuild.Clone()
        $anonymous.Token = ''

        Get-MainBuildNumber @anonymous

        Should -Invoke Invoke-RestMethod -ModuleName AnalysisTooling -Times 1 -Exactly -ParameterFilter { $Headers.Count -eq 0 }
    }

    It 'refuses a sign-in page' {
        Mock Invoke-RestMethod -ModuleName AnalysisTooling { '<html>Sign in</html>' }

        { Get-MainBuildNumber @mainBuild } | Should -Throw '*did not return a list of builds*'
    }
}

Describe 'Get-AnalysisRunName' {
    It 'names the run after the last main build' {
        Mock Get-MainBuildNumber -ModuleName AnalysisTooling { '0.10.1.4' }

        Get-AnalysisRunName -BuildNumber '20261227.1' -MainBuild $mainBuild | Should -BeExactly '0.10.1.4-analysis'
    }

    It 'keeps a name the pipeline set' {
        Mock Get-MainBuildNumber -ModuleName AnalysisTooling { '0.10.1.4' }

        Get-AnalysisRunName -BuildNumber 'nightly-7' -MainBuild $mainBuild | Should -BeExactly ''
    }

    It 'keeps the default name without a main build' {
        Mock Get-MainBuildNumber -ModuleName AnalysisTooling { }

        Get-AnalysisRunName -BuildNumber '20261227.1' -MainBuild $mainBuild | Should -BeExactly ''
    }

    It 'keeps the default name when Azure DevOps fails' {
        Mock Get-MainBuildNumber -ModuleName AnalysisTooling { throw 'HTTP 503' }

        Get-AnalysisRunName -BuildNumber '20261227.1' -MainBuild $mainBuild | Should -BeExactly ''
    }
}

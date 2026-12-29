function Get-MainBuildNumber {
    # Runs of any status and result count: one that failed or waits for an approval still names the last version.
    param(
        [Parameter(Mandatory)] [string] $ProjectUrl,
        [Parameter(Mandatory)] [string] $RepositoryId,
        [Parameter(Mandatory)] [string] $RepositoryType,
        [Parameter(Mandatory)] [ValidatePattern('^refs/')] [string] $Branch,
        [Parameter(Mandatory)] [int] $AnalysisDefinitionId,   # an analysis with a CI trigger must not name itself
        [AllowEmptyString()] [string] $Token
    )
    $request = @{
        Uri        = "$ProjectUrl/_apis/build/builds"
        Body       = @{
            repositoryId   = $RepositoryId
            repositoryType = $RepositoryType
            branchName     = $Branch
            reasonFilter   = 'individualCI,batchedCI'
            queryOrder     = 'queueTimeDescending'
            '$top'         = 20
            'api-version'  = '7.1'
        }
        Headers    = if ($Token) { @{ Authorization = "Bearer $Token" } } else { @{} }
        TimeoutSec = 30
    }
    $response = Invoke-RestMethod @request
    # Azure DevOps answers an unauthorized request with its sign-in page and a success status.
    if ($response -isnot [pscustomobject] -or -not $response.PSObject.Properties['value']) {
        throw 'Azure DevOps did not return a list of builds'
    }
    $mainBuilds = $response.value | Where-Object { $_.definition.id -ne $AnalysisDefinitionId }
    # A package pipeline has the default number until its plan names the run.
    $mainBuilds | ForEach-Object buildNumber | Where-Object {
        $_ -match '^[A-Za-z0-9][A-Za-z0-9._-]*$' -and -not (Test-DefaultBuildNumber -BuildNumber $_)
    } | Select-Object -First 1
}

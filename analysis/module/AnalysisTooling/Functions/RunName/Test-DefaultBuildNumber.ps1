# Azure Pipelines names a run $(Date:yyyyMMdd).$(Rev:r) when its pipeline sets no name of its own.
function Test-DefaultBuildNumber {
    param([Parameter(Mandatory)] [string] $BuildNumber)
    $BuildNumber -match '^[0-9]{8}\.[0-9]+$'
}

function Publish-CodeScanningSarif {
    # Returns the upload id; GitHub processes the upload asynchronously.
    param(
        [Parameter(Mandatory)] $Client,
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [ValidatePattern('^[0-9a-f]{40}$')] [string] $CommitSha,
        [Parameter(Mandatory)] [ValidatePattern('^refs/')] [string] $Ref
    )
    $category = [IO.Path]::GetFileNameWithoutExtension($Path)
    $document = Set-SarifCategory -Document (Read-SarifDocument -Path $Path) -Category $category
    $body = @{
        commit_sha = $CommitSha
        ref        = $Ref
        sarif      = ConvertTo-CompressedBase64 -Text ($document | ConvertTo-Json -Depth 100 -Compress)
        tool_name  = $category
    }
    (Invoke-GitHubApi -Client $Client -Path 'code-scanning/sarifs' -Method Post -Body $body).id
}

function Test-ClaudeAttribution {
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Command)
    $Command -match '(?i)co-authored-by:\s*claude|noreply@anthropic\.com|generated with \[?claude code'
}

function Write-SessionContext {
    param([Parameter(Mandatory)] [string] $Text)
    @{ hookSpecificOutput = @{ hookEventName = 'SessionStart'; additionalContext = $Text } } |
        ConvertTo-Json -Compress
}

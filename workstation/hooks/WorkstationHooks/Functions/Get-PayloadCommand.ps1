function Get-PayloadCommand {
    # Safe under strict mode: a payload without tool_input.command gives ''.
    param([Parameter(Mandatory)] [AllowNull()] [object] $Payload)
    $toolInput = if ($Payload -and $Payload.PSObject.Properties['tool_input']) { $Payload.tool_input } else { $null }
    if ($toolInput -and $toolInput.PSObject.Properties['command']) {
        return [string]$toolInput.command
    }
    ''
}

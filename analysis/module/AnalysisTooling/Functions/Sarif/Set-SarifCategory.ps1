function Set-SarifCategory {
    # GitHub keeps one analysis per tool and category: a fixed category per tool replaces the previous upload
    # instead of piling up, and keeps tools that share a driver name apart.
    param(
        [Parameter(Mandatory)] $Document,
        [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9._-]+$')] [string] $Category
    )
    foreach ($run in @($Document.runs)) {
        $details = [pscustomobject]@{ id = "$Category/" }
        if ($run.PSObject.Properties['automationDetails']) {
            $run.automationDetails = $details
        }
        else {
            $run | Add-Member -NotePropertyName automationDetails -NotePropertyValue $details
        }
    }
    $Document
}

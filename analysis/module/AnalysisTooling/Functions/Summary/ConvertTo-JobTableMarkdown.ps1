function ConvertTo-JobTableMarkdown {
    param([Parameter(Mandatory)] [Collections.IDictionary] $JobResult)
    $rows = foreach ($name in $JobResult.Keys) {
        "| $name | $($JobResult[$name]) |"
    }
    (@('## Jobs', '', '| Job | Result |', '|---|---|') + $rows) -join "`n"
}

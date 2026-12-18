function ConvertFrom-JobResultList {
    # 'Quality=Succeeded;Zap=' → ordered Quality = Succeeded. A job left out of the run has no result and is dropped.
    param([AllowEmptyString()] [string] $List)
    $results = [ordered]@{}
    foreach ($pair in @($List -split ';' | Where-Object { $_ -match '=' })) {
        $name, $result = $pair -split '=', 2
        if ($result.Trim()) {
            $results[$name.Trim()] = $result.Trim()
        }
    }
    $results
}

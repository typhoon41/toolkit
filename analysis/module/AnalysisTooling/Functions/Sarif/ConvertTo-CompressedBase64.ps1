function ConvertTo-CompressedBase64 {
    # The code scanning API takes the SARIF log gzip-compressed and then Base64-encoded.
    param([Parameter(Mandatory)] [string] $Text)
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $buffer = [IO.MemoryStream]::new()
    $gzip = [IO.Compression.GZipStream]::new($buffer, [IO.Compression.CompressionLevel]::Optimal)
    try {
        $gzip.Write($bytes, 0, $bytes.Length)
    }
    finally {
        $gzip.Dispose()
    }
    [Convert]::ToBase64String($buffer.ToArray())
}

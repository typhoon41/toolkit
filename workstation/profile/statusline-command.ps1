# PowerShell port of statusline-command.sh — produces identical output.
# Reads the Claude Code status line JSON payload from stdin and renders:
#   <branch teal> | <context (model, effort): % purple> |
#   <Claude daily/weekly usage dark yellow> |
#   <codex (model, effort) purple + daily/weekly usage % and time-to-reset dark yellow> | <version grey>
# right-aligned to the terminal width (COLUMNS), always on a single line.
# Compatible with Windows PowerShell 5.1 and pwsh 7+ (no ?. / ?? operators).

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$rawInput = [Console]::In.ReadToEnd()
$parsedData = $null
try {
    $parsedData = $rawInput | ConvertFrom-Json
} catch {
    $parsedData = $null
}

function Get-Field($sourceObject, [string]$propertyName) {
    if ($null -eq $sourceObject) {
        return $null
    }
    $matchedProperty = $sourceObject.PSObject.Properties[$propertyName]
    if ($null -eq $matchedProperty) {
        return $null
    }
    return $matchedProperty.Value
}

$workspace = Get-Field $parsedData 'workspace'
$currentDirectory = Get-Field $workspace 'current_dir'
if ([string]::IsNullOrEmpty([string]$currentDirectory)) {
    $currentDirectory = Get-Field $parsedData 'cwd'
}

$contextWindow = Get-Field $parsedData 'context_window'
$usedPercentage = Get-Field $contextWindow 'used_percentage'

$modelInfo = Get-Field $parsedData 'model'
$modelDisplayName = Get-Field $modelInfo 'display_name'
$effortInfo = Get-Field $parsedData 'effort'
$effortLevel = Get-Field $effortInfo 'level'

$rateLimits = Get-Field $parsedData 'rate_limits'
$fiveHour = Get-Field $rateLimits 'five_hour'
$sevenDay = Get-Field $rateLimits 'seven_day'
$fiveHourUsage = Get-Field $fiveHour 'used_percentage'
$fiveHourReset = Get-Field $fiveHour 'resets_at'
if ($null -eq $fiveHourReset) {
    $fiveHourReset = Get-Field $fiveHour 'reset_at'
}
$sevenDayUsage = Get-Field $sevenDay 'used_percentage'
$sevenDayReset = Get-Field $sevenDay 'resets_at'
if ($null -eq $sevenDayReset) {
    $sevenDayReset = Get-Field $sevenDay 'reset_at'
}

$claudeVersion = Get-Field $parsedData 'version'

$branch = ''
$gitDirectory = [string]$currentDirectory
if ([string]::IsNullOrEmpty($gitDirectory)) {
    $gitDirectory = '.'
}
& git -C $gitDirectory --no-optional-locks rev-parse --is-inside-work-tree 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) {
    $branch = (& git -C $gitDirectory --no-optional-locks branch --show-current 2>$null | Select-Object -First 1)
    if ([string]::IsNullOrEmpty($branch)) {
        $branch = (& git -C $gitDirectory --no-optional-locks rev-parse --short HEAD 2>$null | Select-Object -First 1)
    }
}

# Reset timestamps may arrive as unix epoch (seconds or milliseconds), an ISO
# 8601 string, or already parsed to DateTime (pwsh 7's ConvertFrom-Json converts
# ISO date strings automatically). Normalize to DateTimeOffset; $null on failure.
function ConvertTo-ResetMoment($rawResetValue) {
    if ($null -eq $rawResetValue) {
        return $null
    }
    if ($rawResetValue -is [datetime]) {
        return [System.DateTimeOffset]$rawResetValue
    }
    if ($rawResetValue -is [System.DateTimeOffset]) {
        return $rawResetValue
    }
    $numericValue = 0.0
    if ([double]::TryParse([string]$rawResetValue, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$numericValue)) {
        $epochSeconds = [long][math]::Floor($numericValue)
        if ($epochSeconds -gt 99999999999) {
            $epochSeconds = [long][math]::Floor($epochSeconds / 1000)
        }
        try {
            return [System.DateTimeOffset]::FromUnixTimeSeconds($epochSeconds).ToLocalTime()
        } catch {
            return $null
        }
    }
    try {
        return [System.DateTimeOffset]::Parse([string]$rawResetValue, [System.Globalization.CultureInfo]::InvariantCulture)
    } catch {
        return $null
    }
}

$escape = [char]27
$branchGlyph = [char]0x2387
$separator = " $escape[38;2;128;128;128m|$escape[0m "
$segments = @()

if (-not [string]::IsNullOrEmpty($branch)) {
    $segments += "$escape[38;2;0;128;128m$branchGlyph $branch$escape[0m"
}

# Joins model and effort into a bracketed suffix like " (Fable, high)"; the
# effort part is dropped when absent (e.g. a model without an effort setting).
function Format-ModelEffortSuffix($modelName, $effortName) {
    $parts = @()
    if (-not [string]::IsNullOrEmpty([string]$modelName)) {
        $parts += [string]$modelName
    }
    if (-not [string]::IsNullOrEmpty([string]$effortName)) {
        $parts += [string]$effortName
    }
    if ($parts.Count -eq 0) {
        return ''
    }
    return " ($($parts -join ', '))"
}

if ($null -ne $usedPercentage -and "$usedPercentage" -ne '') {
    $roundedContext = [math]::Round([double]$usedPercentage)
    $claudeModelSuffix = Format-ModelEffortSuffix $modelDisplayName $effortLevel
    if ($claudeModelSuffix -ne '') {
        $segments += "$escape[38;2;150;40;150mcontext$claudeModelSuffix`: $roundedContext%$escape[0m"
    } else {
        $segments += "$escape[38;2;150;40;150mcontext $roundedContext%$escape[0m"
    }
}

$currentMoment = [System.DateTimeOffset]::Now
$rateLimitText = ''

# Renders remaining time until reset as "X h" (or "X+ h" when there are
# leftover minutes, e.g. 10:22 remaining -> "10+ h") once under 24h, and as
# "X m" once under 1h. Returns $null once the reset moment is in the past.
function Format-RemainingTime([double]$secondsUntilReset) {
    if ($secondsUntilReset -le 0) {
        return $null
    }
    if ($secondsUntilReset -ge 3600) {
        $wholeHours = [math]::Floor($secondsUntilReset / 3600)
        $leftoverSeconds = $secondsUntilReset - ($wholeHours * 3600)
        if ($leftoverSeconds -gt 0) {
            return "$wholeHours+ h"
        }
        return "$wholeHours h"
    }
    $wholeMinutes = [math]::Floor(($secondsUntilReset + 59) / 60)
    return "$wholeMinutes m"
}

# Shared reset-suffix formatter used by every rate-limit segment (Claude daily,
# Claude weekly, Codex): "(in Xh)"/"(in Ym)" once under 24h, "(on D/M)" once
# 24h or further out. Returns '' when the reset moment is unknown or already
# in the past (no estimate is fabricated here -- callers that need a stale
# reset rolled forward to a future boundary must do so before calling this).
function Format-ResetSuffix($resetMoment, $referenceMoment) {
    if ($null -eq $resetMoment) {
        return ''
    }
    $secondsUntilReset = ($resetMoment - $referenceMoment).TotalSeconds
    if ($secondsUntilReset -ge 86400) {
        $localResetMoment = $resetMoment.ToLocalTime()
        return " (on $($localResetMoment.Day)/$($localResetMoment.Month))"
    }
    $remainingText = Format-RemainingTime $secondsUntilReset
    if ($null -ne $remainingText) {
        return " (in $remainingText)"
    }
    return ''
}

# Primary source: Codex CLI's own structured session rollout logs
# (~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl), which contain periodic
# plain-text "rate_limits" JSON events reflecting live plan usage -- the same
# data backing Codex's own TUI status bar. We take the newest rollout file
# across all date folders (recursively) and scan for the LAST "primary" rate
# limit object in it: the file is append-only JSONL, so later matches are
# newer. Only the last ~200KB is read (via a seek), since rollout files can
# grow large and rate_limits events recur often enough to still be near the
# tail. Result is cached in TEMP keyed on that file's path+size+mtime. Never
# throws: any failure yields $null so the caller can fall back or skip.
function Get-CodexUsageFromRollout {
    try {
        $sessionsDirectory = Join-Path $env:USERPROFILE '.codex\sessions'
        if (-not (Test-Path $sessionsDirectory)) {
            return $null
        }
        $recentRollouts = @(Get-ChildItem -Path $sessionsDirectory -Recurse -Filter 'rollout-*.jsonl' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 30)
        if ($recentRollouts.Count -eq 0) {
            return $null
        }
        $newestRollout = $recentRollouts[0]

        $cacheKey = "$($newestRollout.FullName)|$($newestRollout.LastWriteTimeUtc.Ticks)|$($newestRollout.Length)"
        # v3: adds the "secondary" (weekly) rate-limit window alongside the
        # "primary" (5h) one; bumped so a stale v2 cache entry (which never
        # recorded secondary data) isn't mistaken for a fresh v3 read.
        $cachePath = Join-Path $env:TEMP 'codex-statusline-rollout-cache-v3.json'

        $cachedResult = $null
        if (Test-Path $cachePath) {
            try {
                $cachedResult = Get-Content -Path $cachePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            } catch {
                $cachedResult = $null
            }
        }

        $usedPercent = $null
        $windowMinutes = $null
        $resetAtEpoch = $null
        $secondaryUsedPercent = $null
        $secondaryWindowMinutes = $null
        $secondaryResetAtEpoch = $null
        $codexModel = $null
        $codexEffort = $null

        if ($null -ne $cachedResult -and $cachedResult.cacheKey -eq $cacheKey) {
            $usedPercent = $cachedResult.usedPercent
            $windowMinutes = Get-Field $cachedResult 'windowMinutes'
            $resetAtEpoch = $cachedResult.resetAt
            $secondaryUsedPercent = Get-Field $cachedResult 'secondaryUsedPercent'
            $secondaryWindowMinutes = Get-Field $cachedResult 'secondaryWindowMinutes'
            $secondaryResetAtEpoch = Get-Field $cachedResult 'secondaryResetAt'
            $codexModel = Get-Field $cachedResult 'model'
            $codexEffort = Get-Field $cachedResult 'effort'
        } else {
            $tailText = $null
            $headText = $null
            $primaryPattern = '"primary":\{"used_percent":(\d+(?:\.\d+)?),"window_minutes":(\d+),"resets_at":(\d+)\}'
            $rateLimitMatches = $null
            # Sessions rejected at the limit log only "primary":null,"secondary":null
            # events, so walk back to the newest rollout that carries real windows.
            foreach ($candidateRollout in $recentRollouts) {
                $candidateTailText = $null
                $candidateHeadText = $null
                try {
                    # Codex may still hold the active session's rollout file open
                    # for writing, so tolerate a concurrent writer/locker.
                    $fileStream = [System.IO.File]::Open($candidateRollout.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete)
                    try {
                        $maxTailBytes = 200KB
                        if ($fileStream.Length -gt $maxTailBytes) {
                            # "turn_context" events (model/effort) are written at
                            # turn START, so on a long single-turn session they sit
                            # near the head of the file, outside the tail window --
                            # read the head separately before seeking to the tail.
                            $headBuffer = New-Object byte[] $maxTailBytes
                            $headBytesRead = $fileStream.Read($headBuffer, 0, $maxTailBytes)
                            $candidateHeadText = [System.Text.Encoding]::UTF8.GetString($headBuffer, 0, $headBytesRead)
                            [void]$fileStream.Seek(-$maxTailBytes, [System.IO.SeekOrigin]::End)
                        }
                        $streamReader = New-Object System.IO.StreamReader($fileStream, [System.Text.Encoding]::UTF8)
                        $candidateTailText = $streamReader.ReadToEnd()
                        $streamReader.Dispose()
                    } finally {
                        $fileStream.Dispose()
                    }
                } catch {
                    continue
                }

                if ([string]::IsNullOrEmpty($candidateTailText)) {
                    continue
                }
                $candidateMatches = [regex]::Matches($candidateTailText, $primaryPattern)
                if ($candidateMatches.Count -gt 0) {
                    $rateLimitMatches = $candidateMatches
                    $tailText = $candidateTailText
                    $headText = $candidateHeadText
                    break
                }
            }

            if ($null -eq $rateLimitMatches) {
                return $null
            }

            # The rate_limits event carries both windows side by side, e.g.
            # "rate_limits":{...,"primary":{"used_percent":32.0,"window_minutes":300,
            # "resets_at":1788196235},"secondary":{"used_percent":5.0,"window_minutes":10080,
            # "resets_at":1788783035},...} -- "primary" is the 5h session window,
            # "secondary" is the 7-day (10080 min) weekly window. Both must be
            # parsed independently: the weekly reset was never being read before,
            # which is why the Codex segment only ever showed a <=5h reset.
            $lastMatch = $rateLimitMatches[$rateLimitMatches.Count - 1]
            $usedPercent = [double]$lastMatch.Groups[1].Value
            $windowMinutes = [double]$lastMatch.Groups[2].Value
            $resetAtEpoch = [double]$lastMatch.Groups[3].Value

            $secondaryPattern = '"secondary":\{"used_percent":(\d+(?:\.\d+)?),"window_minutes":(\d+),"resets_at":(\d+)\}'
            $secondaryMatches = [regex]::Matches($tailText, $secondaryPattern)
            if ($secondaryMatches.Count -gt 0) {
                $lastSecondaryMatch = $secondaryMatches[$secondaryMatches.Count - 1]
                $secondaryUsedPercent = [double]$lastSecondaryMatch.Groups[1].Value
                $secondaryWindowMinutes = [double]$lastSecondaryMatch.Groups[2].Value
                $secondaryResetAtEpoch = [double]$lastSecondaryMatch.Groups[3].Value
            }

            # The rollout also carries per-turn "turn_context" events whose
            # payload includes the session's model and reasoning effort
            # (top-level "model" and "effort" keys; the quote before "effort"
            # keeps the pattern from matching the nested "reasoning_effort").
            # Prefer the tail (newer lines win in append-only JSONL); fall
            # back to the head, where the first turn's context lives on long
            # single-turn sessions.
            $turnContextPattern = '"type":"turn_context".*?"model":"([^"]+)".*?"effort":"([^"]+)"'
            foreach ($searchText in @($tailText, $headText)) {
                if ([string]::IsNullOrEmpty($searchText)) {
                    continue
                }
                $turnContextMatches = [regex]::Matches($searchText, $turnContextPattern)
                if ($turnContextMatches.Count -gt 0) {
                    $lastTurnContext = $turnContextMatches[$turnContextMatches.Count - 1]
                    $codexModel = $lastTurnContext.Groups[1].Value
                    $codexEffort = $lastTurnContext.Groups[2].Value
                    break
                }
            }

            try {
                [PSCustomObject]@{
                    cacheKey               = $cacheKey
                    usedPercent            = $usedPercent
                    windowMinutes          = $windowMinutes
                    resetAt                = $resetAtEpoch
                    secondaryUsedPercent   = $secondaryUsedPercent
                    secondaryWindowMinutes = $secondaryWindowMinutes
                    secondaryResetAt       = $secondaryResetAtEpoch
                    model                  = $codexModel
                    effort                 = $codexEffort
                } | ConvertTo-Json -Compress | Set-Content -Path $cachePath -Encoding UTF8 -ErrorAction Stop
            } catch {
                # Caching is a best-effort optimization; ignore write failures.
            }
        }

        if ($null -eq $usedPercent) {
            return $null
        }

        return [PSCustomObject]@{
            usedPercent            = $usedPercent
            windowMinutes          = $windowMinutes
            resetAt                = $resetAtEpoch
            secondaryUsedPercent   = $secondaryUsedPercent
            secondaryWindowMinutes = $secondaryWindowMinutes
            secondaryResetAt       = $secondaryResetAtEpoch
            model                  = $codexModel
            effort                 = $codexEffort
            observedAt             = ([System.DateTimeOffset]$newestRollout.LastWriteTimeUtc).ToUnixTimeSeconds()
        }
    } catch {
        return $null
    }
}

# Fallback source, used only when no session rollout file exists at all: a
# plain-text scrape of Codex CLI's local debug-log sqlite files
# (~/.codex/logs_*.sqlite[-wal]). This was the original (and, in practice,
# unreliable) approach -- it can keep matching an old embedded snapshot
# instead of the live one, since it has no ordering guarantee across sqlite
# pages -- so it is now only a last resort behind Get-CodexUsageFromRollout.
function Get-CodexUsageFromSqliteScrape {
    try {
        $codexDirectory = Join-Path $env:USERPROFILE '.codex'
        if (-not (Test-Path $codexDirectory)) {
            return $null
        }
        $logFiles = Get-ChildItem -Path $codexDirectory -Filter 'logs_*.sqlite*' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^logs_\d+\.sqlite(-wal)?$' }
        if (-not $logFiles -or $logFiles.Count -eq 0) {
            return $null
        }

        $cacheKey = (($logFiles | Sort-Object FullName | ForEach-Object {
            "$($_.FullName)|$($_.LastWriteTimeUtc.Ticks)|$($_.Length)"
        }) -join ';')
        $cachePath = Join-Path $env:TEMP 'codex-statusline-cache.json'

        $cachedResult = $null
        if (Test-Path $cachePath) {
            try {
                $cachedResult = Get-Content -Path $cachePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            } catch {
                $cachedResult = $null
            }
        }

        $usedPercent = $null
        $resetAtEpoch = $null
        $observedAtEpoch = $null

        if ($null -ne $cachedResult -and $cachedResult.cacheKey -eq $cacheKey) {
            $usedPercent = $cachedResult.usedPercent
            $resetAtEpoch = $cachedResult.resetAt
            $observedAtEpoch = Get-Field $cachedResult 'observedAt'
        } else {
            $bestObservedAt = $null
            $primaryPattern = '"primary":\{"used_percent":(\d+(?:\.\d+)?),"window_minutes":(\d+),"reset_after_seconds":(\d+(?:\.\d+)?),"reset_at":(\d+)\}'

            foreach ($logFile in $logFiles) {
                $fileText = $null
                try {
                    # Codex keeps these sqlite files open for writing, so a plain
                    # ReadAllText (which opens with FileShare.Read only) throws a
                    # sharing-violation on Windows. Open with ReadWrite+Delete
                    # sharing to tolerate the concurrent writer/locker.
                    $fileStream = [System.IO.File]::Open($logFile.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete)
                    try {
                        $streamReader = New-Object System.IO.StreamReader($fileStream, [System.Text.Encoding]::GetEncoding('ISO-8859-1'))
                        $fileText = $streamReader.ReadToEnd()
                        $streamReader.Dispose()
                    } finally {
                        $fileStream.Dispose()
                    }
                } catch {
                    continue
                }
                if ([string]::IsNullOrEmpty($fileText)) {
                    continue
                }
                $rateLimitMatches = [regex]::Matches($fileText, $primaryPattern)
                foreach ($rateLimitMatch in $rateLimitMatches) {
                    $matchUsedPercent = [double]$rateLimitMatch.Groups[1].Value
                    $matchResetAfterSeconds = [double]$rateLimitMatch.Groups[3].Value
                    $matchResetAt = [double]$rateLimitMatch.Groups[4].Value
                    $matchObservedAt = $matchResetAt - $matchResetAfterSeconds
                    if ($null -eq $bestObservedAt -or $matchObservedAt -gt $bestObservedAt) {
                        $bestObservedAt = $matchObservedAt
                        $usedPercent = $matchUsedPercent
                        $resetAtEpoch = $matchResetAt
                    }
                }
            }

            if ($null -eq $usedPercent) {
                return $null
            }

            $observedAtEpoch = $bestObservedAt

            try {
                [PSCustomObject]@{
                    cacheKey    = $cacheKey
                    usedPercent = $usedPercent
                    resetAt     = $resetAtEpoch
                    observedAt  = $observedAtEpoch
                } | ConvertTo-Json -Compress | Set-Content -Path $cachePath -Encoding UTF8 -ErrorAction Stop
            } catch {
                # Caching is a best-effort optimization; ignore write failures.
            }
        }

        if ($null -eq $usedPercent) {
            return $null
        }

        return [PSCustomObject]@{
            usedPercent   = $usedPercent
            windowMinutes = 10080
            resetAt       = $resetAtEpoch
            observedAt    = $observedAtEpoch
        }
    } catch {
        return $null
    }
}

# Shared by both Codex windows (primary/5h and secondary/weekly): converts a
# unix-epoch resetAt into a "(in Xh)"/"(on D/M)" suffix via Format-ResetSuffix,
# first rolling a stale reset forward by whole window periods. Unlike Claude's
# rate_limits (fresh on every turn from the live API response), this reset
# moment comes from the last Codex rollout event we could find -- which goes
# stale as soon as there's been no Codex activity for a full window. Returns
# '' when resetEpoch is absent or formatting fails.
# Names a Codex window by its length. Plans differ: most report a 5-hour
# primary and a weekly secondary window, some a single monthly (43200-minute)
# window in primary with "secondary":null.
function Get-CodexWindowLabel($windowMinutesValue, $defaultLabel) {
    if ($null -eq $windowMinutesValue -or "$windowMinutesValue" -eq '') {
        return $defaultLabel
    }
    $windowMinutesNumber = [double]$windowMinutesValue
    if ($windowMinutesNumber -le 360) {
        return 'daily'
    }
    if ($windowMinutesNumber -ge 40000) {
        return 'monthly'
    }
    return 'weekly'
}

function Format-CodexResetSuffix($resetEpoch, $windowMinutesValue) {
    if ($null -eq $resetEpoch -or "$resetEpoch" -eq '') {
        return ''
    }
    try {
        $resetMoment = [System.DateTimeOffset]::FromUnixTimeSeconds([long][double]$resetEpoch).ToLocalTime()
        $referenceMoment = [System.DateTimeOffset]::Now
        $secondsUntilReset = ($resetMoment - $referenceMoment).TotalSeconds

        if ($secondsUntilReset -le 0 -and $null -ne $windowMinutesValue -and [double]$windowMinutesValue -gt 0) {
            $windowSeconds = [double]$windowMinutesValue * 60
            $periodsElapsed = [math]::Ceiling((-$secondsUntilReset) / $windowSeconds)
            $resetMoment = $resetMoment.AddSeconds($periodsElapsed * $windowSeconds)
        }

        return Format-ResetSuffix $resetMoment $referenceMoment
    } catch {
        # Reset formatting is best-effort; keep the percentage without it.
        return ''
    }
}

# Reads the live default model/effort straight out of ~/.codex/config.toml's
# top-level keys (the same file `codex exec` reads for its own default).
# Deliberately ignores anything past the first "[section]" header -- profile
# overrides further down the file don't reflect the active default the user
# just set. This is the model shown in the Codex segment; it takes priority
# over whatever a past rollout's turn_context recorded, because rollout
# history can be stale (no Codex activity yet since switching models) or
# reflect a one-off invocation pinned to a different model (e.g. `/codex:review`
# always pins `-m gpt-5.6-sol` regardless of the configured default). Returns
# $null on any failure or when no top-level "model" key is present.
function Get-CodexConfigModel {
    try {
        $configPath = Join-Path $env:USERPROFILE '.codex\config.toml'
        if (-not (Test-Path $configPath)) {
            return $null
        }
        $configText = Get-Content -Path $configPath -Raw -ErrorAction Stop
        $topLevelText = $configText
        $firstSectionHeader = [regex]::Match($configText, '(?m)^\s*\[')
        if ($firstSectionHeader.Success) {
            $topLevelText = $configText.Substring(0, $firstSectionHeader.Index)
        }
        $modelMatch = [regex]::Match($topLevelText, '(?m)^\s*model\s*=\s*"([^"]+)"')
        if (-not $modelMatch.Success) {
            return $null
        }
        $effortMatch = [regex]::Match($topLevelText, '(?m)^\s*model_reasoning_effort\s*=\s*"([^"]+)"')
        $effortValue = $null
        if ($effortMatch.Success) {
            $effortValue = $effortMatch.Groups[1].Value
        }
        return [PSCustomObject]@{
            model  = $modelMatch.Groups[1].Value
            effort = $effortValue
        }
    } catch {
        return $null
    }
}

# Composes the "codex (model, effort) weekly: Y.YY% (on D/M)" segment. Only
# the weekly (secondary/7-day) window is shown -- the 5h/primary window is
# intentionally omitted per user preference. Usage percentages try the live
# session-rollout source first (accurate, matches Codex's own TUI); falls
# back to the sqlite debug-log scrape only if no rollout file is found at
# all, though that fallback never captured the secondary window, so the
# segment is omitted entirely in that case. Precision is 2 decimal places.
function Get-CodexUsageSegment {
    $usage = Get-CodexUsageFromRollout
    if ($null -eq $usage) {
        $usage = Get-CodexUsageFromSqliteScrape
    }
    if ($null -eq $usage) {
        return $null
    }

    $primaryUsedPercentValue = Get-Field $usage 'usedPercent'
    $secondaryUsedPercentValue = Get-Field $usage 'secondaryUsedPercent'
    $primaryResetEpoch = Get-Field $usage 'resetAt'
    $secondaryResetEpoch = Get-Field $usage 'secondaryResetAt'
    $nowEpoch = [System.DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    # A window whose recorded reset moment has passed has rolled over since the
    # last Codex event, so the stored percentage is stale; it is 0 until the
    # next Codex activity reports a fresh value.
    if ($null -ne $primaryResetEpoch -and "$primaryResetEpoch" -ne '' -and [double]$primaryResetEpoch -le $nowEpoch) {
        $primaryUsedPercentValue = 0
    }
    if ($null -ne $secondaryResetEpoch -and "$secondaryResetEpoch" -ne '' -and [double]$secondaryResetEpoch -le $nowEpoch) {
        $secondaryUsedPercentValue = 0
    }
    $hasPrimary = ($null -ne $primaryUsedPercentValue -and "$primaryUsedPercentValue" -ne '')
    $hasSecondary = ($null -ne $secondaryUsedPercentValue -and "$secondaryUsedPercentValue" -ne '')
    if (-not $hasPrimary -and -not $hasSecondary) {
        return $null
    }

    # Prefer the live default from config.toml -- it reflects what the user
    # just switched to, even before any Codex session has run under it. Only
    # fall back to the last rollout's turn_context (historical, and possibly
    # from a run pinned to a different model) when config.toml has no model.
    $codexConfigModel = Get-CodexConfigModel
    $codexModelName = Get-Field $codexConfigModel 'model'
    $codexEffortName = Get-Field $codexConfigModel 'effort'
    if ([string]::IsNullOrEmpty([string]$codexModelName)) {
        $codexModelName = Get-Field $usage 'model'
        $codexEffortName = Get-Field $usage 'effort'
    }

    # Shorten the model id to its name+version prefix ("gpt-5.6-sol" ->
    # "gpt-5.6"); ids without a numeric version are shown in full.
    if (-not [string]::IsNullOrEmpty([string]$codexModelName)) {
        $versionPrefixMatch = [regex]::Match([string]$codexModelName, '^[a-z]+(?:-[a-z]+)*-\d+(?:\.\d+)?')
        if ($versionPrefixMatch.Success) {
            $codexModelName = $versionPrefixMatch.Value
        }
    }
    $codexModelSuffix = Format-ModelEffortSuffix $codexModelName $codexEffortName

    $codexUsageText = "codex$codexModelSuffix$escape[0m$escape[38;2;184;134;11m"
    if ($hasPrimary) {
        $primaryWindowMinutes = Get-Field $usage 'windowMinutes'
        $codexUsageText += " $(Get-CodexWindowLabel $primaryWindowMinutes 'daily'): $([math]::Round([double]$primaryUsedPercentValue))%"
        $codexUsageText += Format-CodexResetSuffix $primaryResetEpoch $primaryWindowMinutes
    }
    if ($hasSecondary) {
        $secondaryWindowMinutes = Get-Field $usage 'secondaryWindowMinutes'
        $codexUsageText += " $(Get-CodexWindowLabel $secondaryWindowMinutes 'weekly'): $([math]::Round([double]$secondaryUsedPercentValue))%"
        $codexUsageText += Format-CodexResetSuffix $secondaryResetEpoch $secondaryWindowMinutes
    }

    return $codexUsageText
}

if ($null -ne $fiveHourUsage -and "$fiveHourUsage" -ne '') {
    $rateLimitText = "daily: $([math]::Round([double]$fiveHourUsage))%"
    $fiveHourResetMoment = ConvertTo-ResetMoment $fiveHourReset
    if ($null -ne $fiveHourResetMoment) {
        $rateLimitText += Format-ResetSuffix $fiveHourResetMoment $currentMoment
    }
}

if ($null -ne $sevenDayUsage -and "$sevenDayUsage" -ne '') {
    $weeklyText = "weekly: $([math]::Round([double]$sevenDayUsage))%"
    $sevenDayResetMoment = ConvertTo-ResetMoment $sevenDayReset
    if ($null -ne $sevenDayResetMoment) {
        $weeklyText += Format-ResetSuffix $sevenDayResetMoment $currentMoment
    }
    if ($rateLimitText -ne '') {
        $rateLimitText = "$rateLimitText $weeklyText"
    } else {
        $rateLimitText = $weeklyText
    }
}

if ($rateLimitText -ne '') {
    $segments += "$escape[38;2;184;134;11m$rateLimitText$escape[0m"
}

$codexUsageText = Get-CodexUsageSegment
if (-not [string]::IsNullOrEmpty($codexUsageText)) {
    $segments += "$escape[38;2;150;40;150m$codexUsageText$escape[0m"
}

if (-not [string]::IsNullOrEmpty([string]$claudeVersion)) {
    $segments += "$escape[38;2;128;128;128mv$claudeVersion$escape[0m"
}

$output = $segments -join $separator

# Right-align within the terminal: Claude Code (v2.1.153+) exports COLUMNS for
# the status line script. Pad with spaces up to the terminal width, measuring
# the visible length with ANSI color codes stripped. Without COLUMNS the output
# stays left-aligned.
$visibleOutput = [regex]::Replace($output, "$escape\[[0-9;]*m", '')
$terminalWidth = 0
if (-not [int]::TryParse([string]$env:COLUMNS, [ref]$terminalWidth)) {
    $terminalWidth = 0
}
if ($terminalWidth -gt $visibleOutput.Length) {
    $output = (' ' * ($terminalWidth - $visibleOutput.Length)) + $output
}

[Console]::Out.Write($output.Replace("`n", '').Replace("`r", ''))

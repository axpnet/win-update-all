function Get-WinUpdateAllHistory {
    <#
    .SYNOPSIS
        Lists the most recent WinUpdateAll runs with their outcome.

    .DESCRIPTION
        Scans a folder (default %LOCALAPPDATA%\WinUpdateAll, recursively)
        for JSON reports written with -ReportPath and for the
        WinUpdateAll_*.log transcripts. JSON reports carry the full
        WinUpdateAll.RunResult; log files are listed with outcome
        '(log only)' because the outcome is not machine-readable there.

    .PARAMETER Path
        Folder to scan (default %LOCALAPPDATA%\WinUpdateAll).

    .PARAMETER Last
        How many runs to return (default 10).

    .PARAMETER Language
        UI culture override (for example 'it-IT', 'de-DE'). Falls back to
        en-US when unknown.

    .EXAMPLE
        Get-WinUpdateAllHistory
        Last 10 runs.

    .EXAMPLE
        Get-WinUpdateAllHistory -Last 30
        Last 30 runs.
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        [int]$Last = 10,
        [string]$Language
    )
    Set-WinUpdateAllCulture -Culture $Language
    if (-not $Path) {
        $Path = Join-Path $env:LOCALAPPDATA 'WinUpdateAll'
    }
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Info ($script:Strings['History.NoneFmt'] -f $Path)
        return
    }

    $files = @(Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue |
               Where-Object { $_.Extension -in '.json', '.log' } |
               Sort-Object LastWriteTime -Descending |
               Select-Object -First ([Math]::Max($Last * 2, 20)))

    $entries = New-Object System.Collections.ArrayList
    foreach ($f in $files) {
        if ($entries.Count -ge $Last) { break }
        if ($f.Extension -eq '.json') {
            try {
                $j = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            }
            catch { continue }
            if (-not $j -or -not ($j.PSObject.Properties['Outcome'] -and $j.PSObject.Properties['Phases'])) {
                continue   # not a WinUpdateAll report
            }
            # Started may be an ISO string (current), a "\/Date()\/" string
            # or a { value, DisplayHint, DateTime } object (PowerShell 5.1).
            $started = ConvertTo-WinUpdateAllLocalTime -Value $j.Started
            [void]$entries.Add([pscustomobject]@{
                Time       = if ($started) { $started } else { $f.LastWriteTime }
                Machine    = $j.Machine
                Outcome    = [string]$j.Outcome
                Reboot     = [bool]$j.Reboot.Required
                ReportPath = $f.FullName
            })
        }
        else {
            [void]$entries.Add([pscustomobject]@{
                Time       = $f.LastWriteTime
                Machine    = $env:COMPUTERNAME
                Outcome    = '(log only)'
                Reboot     = $false
                ReportPath = $f.FullName
            })
        }
    }

    if ($entries.Count -eq 0) {
        Write-Info ($script:Strings['History.NoneFmt'] -f $Path)
        return
    }
    Write-Info ($script:Strings['History.FoundFmt'] -f $entries.Count)
    return @($entries.ToArray())
}

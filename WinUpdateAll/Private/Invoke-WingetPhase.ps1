function Invoke-WingetPhase {
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$Auto,
        [switch]$SkipWinget
    )
    Write-Section $script:Strings['Section.Winget']
    if ($SkipWinget) {
        Write-Warn $script:Strings['Winget.Skipped']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Report.Skipped']
        return
    }
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        Write-Err $script:Strings['Winget.Missing']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Winget.Missing']
        return
    }

    Write-Step $script:Strings['Winget.UpdateSources']
    $null = Invoke-Watched -Label 'winget source update' -LimitMinutes 5 -Work {
        winget source update --disable-interactivity 2>&1 | Out-Null
        'ok'
    }

    Write-Step $script:Strings['Winget.Searching']
    $scan   = Get-WingetUpgradable -Source 'winget'
    $before = @($scan.Rows)

    Write-Host ''
    $scan.Lines | Where-Object { $_.Trim() -ne '' -and $_ -notmatch '^\s*[-\\|/]\s*$' } |
                  ForEach-Object { Write-Host "   $_" }
    Write-Host ''

    if ($before.Count -eq 0) {
        Write-Ok $script:Strings['Winget.None']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Report.UpToDate']
        return
    }

    Write-Host ($script:Strings['Winget.AvailableFmt'] -f $before.Count) -ForegroundColor White
    if (-not (Confirm-Action -Question $script:Strings['Winget.Confirm'] `
                             -CheckOnly:$CheckOnly -Auto:$Auto)) {
        $script:Report[$script:Strings['Report.AppWinget']] =
            $script:Strings['Winget.ReportSkippedFmt'] -f $before.Count
        return
    }

    # An installer can hang despite --silent: 45-minute cap and heartbeat, so
    # the window never looks dead.
    $run = Invoke-Watched -Label 'winget upgrade' -LimitMinutes 45 -Work {
        winget upgrade --all --source winget --include-unknown --silent `
                       --accept-package-agreements --accept-source-agreements `
                       --disable-interactivity 2>&1 |
            ForEach-Object { '::' + $_ }
    }
    if ($run.TimedOut) {
        Write-Err $script:Strings['Winget.Timeout']
    }

    # The outcome reported by winget is not reliable: an installer closed by
    # hand counts as failed even if it finished the job, and the messages are
    # localized. Re-verify what is actually left behind instead.
    Write-Host ''
    Write-Step $script:Strings['Winget.Recheck']
    $stillIds = @((Get-WingetUpgradable -Source 'winget').Rows.Id)
    $left     = @($before | Where-Object { $stillIds -contains $_.Id })
    $doneN    = $before.Count - $left.Count

    Write-Ok ($script:Strings['Winget.UpdatedFmt'] -f $doneN, $before.Count)
    if ($left.Count) {
        Write-Warn ($script:Strings['Winget.LeftFmt'] -f $left.Count)
        $left | ForEach-Object {
            Write-Host ($script:Strings['Winget.LeftItemFmt'] -f $_.Name, $_.Id) -ForegroundColor Yellow
        }
        # No invented diagnosis. There are two causes and winget, in the lines
        # printed above, already says which: read those.
        Write-Host $script:Strings['Winget.CauseHeader'] -ForegroundColor DarkGray
        Write-Host $script:Strings['Winget.Cause1'] -ForegroundColor DarkGray
        Write-Host $script:Strings['Winget.Cause2'] -ForegroundColor DarkGray
        Write-Host $script:Strings['Winget.Cause3'] -ForegroundColor DarkGray
        $left | ForEach-Object {
            Write-Host ($script:Strings['Winget.UninstallHintFmt'] -f $_.Id) -ForegroundColor DarkGray
        }
        Write-Host $script:Strings['Winget.Cause4'] -ForegroundColor DarkGray
    }
    $script:Report[$script:Strings['Report.AppWinget']] =
        $script:Strings['Winget.ReportUpdatedFmt'] -f $doneN, $before.Count
}

function Invoke-WingetPhase {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSupportsShouldProcess', '')]
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$Auto,
        [switch]$SkipWinget,
        [switch]$WhatIf,
        [string[]]$Exclude = @(),
        [ValidateSet('auto', 'client', 'text')]
        [string]$WingetBackend = 'auto'
    )
    Write-Section $script:Strings['Section.Winget']
    $pkgResults = New-Object System.Collections.ArrayList
    if ($SkipWinget) {
        Write-Warn $script:Strings['Winget.Skipped']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Report.Skipped']
        $script:PhaseData['Winget'] = [pscustomobject]@{ Status = 'skipped'; Backend = $null; Packages = @() }
        return
    }
    if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        Write-Err $script:Strings['Winget.Missing']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Winget.Missing']
        $script:PhaseData['Winget'] = [pscustomobject]@{ Status = 'failed'; Backend = $null; Packages = @() }
        $script:RunFailed = $true
        return
    }
    # Under -Quiet the lists stay in the log buffer, except when an
    # interactive prompt is about to ask about them: those lines must
    # reach the console or the question refers to nothing visible.
    $showList = $script:Quiet -and -not $CheckOnly -and -not $Auto -and -not $WhatIf

    if ($Exclude.Count) {
        Write-Step ($script:Strings['Winget.ExcludedFmt'] -f $Exclude.Count) -ToConsole:$showList
    }

    Write-Step $script:Strings['Winget.UpdateSources']
    $null = Invoke-Watched -Label 'winget source update' -LimitMinutes 5 -Work {
        winget source update --disable-interactivity 2>&1 | Out-Null
        'ok'
    }

    Write-Step $script:Strings['Winget.Searching']
    $scan   = Get-WingetUpgradable -Source 'winget' -Exclude $Exclude -Backend $WingetBackend
    $before = @($scan.Rows)
    Write-Info ('  ' + ($script:Strings['Winget.BackendFmt'] -f $scan.Backend))

    Write-Info ''
    if ($before.Count -eq 0) {
        # The parsed count decides, not winget's message text (it is
        # localized): with nothing to upgrade the raw "no package found"
        # lines are noise on the console. They still go to the log through
        # the quiet buffer, which Invoke-WinUpdateAll appends at the end.
        foreach ($l in @($scan.Lines | Where-Object { $_.Trim() -ne '' })) {
            [void]$script:QuietBuffer.Add("   $l")
        }
        Write-Info ''
        Write-Ok $script:Strings['Winget.None']
        $script:Report[$script:Strings['Report.AppWinget']] = $script:Strings['Report.UpToDate']
        $script:PhaseData['Winget'] = [pscustomobject]@{ Status = 'up-to-date'; Backend = $scan.Backend; Packages = @() }
        return
    }

    $scan.Lines | Where-Object { $_.Trim() -ne '' -and $_ -notmatch '^\s*[-\\|/]\s*$' } |
                  ForEach-Object { Write-Info "   $_" -ToConsole:$showList }
    Write-Info ''

    Write-Info ($script:Strings['Winget.AvailableFmt'] -f $before.Count) -Color White -ToConsole:$showList

    if ($WhatIf -and -not $CheckOnly) {
        Write-Step ($script:Strings['Winget.WhatIfStep'] -f $before.Count)
        foreach ($p in $before) {
            [void]$pkgResults.Add([pscustomobject]@{
                Id = $p.Id; Name = $p.Name; From = $p.From; To = $p.To; Result = 'would-update' })
        }
        $script:Report[$script:Strings['Report.AppWinget']] =
            $script:Strings['Winget.ReportWhatIfFmt'] -f $before.Count
        $script:PhaseData['Winget'] = [pscustomobject]@{
            Status = 'what-if'; Backend = $scan.Backend; Packages = @($pkgResults.ToArray()) }
        return
    }

    if (-not (Confirm-Action -Question $script:Strings['Winget.Confirm'] `
                             -CheckOnly:$CheckOnly -Auto:$Auto -WhatIf:$WhatIf)) {
        $script:Report[$script:Strings['Report.AppWinget']] =
            $script:Strings['Winget.ReportSkippedFmt'] -f $before.Count
        foreach ($p in $before) {
            [void]$pkgResults.Add([pscustomobject]@{
                Id = $p.Id; Name = $p.Name; From = $p.From; To = $p.To; Result = 'skipped' })
        }
        $script:PhaseData['Winget'] = [pscustomobject]@{
            Status = 'skipped'; Backend = $scan.Backend; Packages = @($pkgResults.ToArray()) }
        return
    }

    # An installer can hang despite --silent: 45-minute cap and heartbeat, so
    # the window never looks dead. The scanned packages go through their own
    # 'winget upgrade --id' inside the same single job: --all would hide which
    # package is running, which the progress bar and the per-package status
    # lines need. The outcome is still verified by the re-scan below, exactly
    # as before.
    $ids   = @($before | ForEach-Object { $_.Id })
    $names = @($before | ForEach-Object { if ($_.Name) { $_.Name } else { $_.Id } })
    $wArgs = @()
    $wArgs += , $ids
    $wArgs += , $names
    $wArgs += $script:Strings['Winget.Progress.Activity']
    $wArgs += $script:Strings['Progress.ItemFmt']
    $wArgs += $script:Strings['Progress.PctFmt']
    $run = Invoke-Watched -Label 'winget upgrade' -LimitMinutes 45 `
                         -ArgumentList $wArgs -ProgressId 20 `
                         -ProgressParentId $script:ProgressRootId -Work {
        param($ids, $names, $act, $itemFmt, $pctFmt)
        # A single package can cross the job boundary as a bare string.
        $ids   = @($ids)
        $names = @($names)
        $total = $ids.Count
        $i = 0
        foreach ($id in $ids) {
            $i++
            $name = $id
            if ($i -le $names.Count -and $names[$i - 1]) { $name = $names[$i - 1] }
            $pct = [int](($i - 1) / $total * 100)
            Write-Progress -Activity $act -Id 1 `
                -Status ($itemFmt -f $i, $total, $name) -PercentComplete $pct
            winget upgrade --id $id --exact --source winget --include-unknown --silent `
                --accept-package-agreements --accept-source-agreements `
                --disable-interactivity 2>&1 |
                ForEach-Object {
                    $line = [string]$_
                    '::' + $line
                    # Download percent, best effort: installers print a bare
                    # "NN%" whatever the display language is. Anything else
                    # stays out; guessing would show wrong numbers.
                    $m = [regex]::Match($line, '(?<![\d.])(\d{1,3})\s*%')
                    if ($m.Success) {
                        $p = [int]$m.Groups[1].Value
                        if ($p -ge 0 -and $p -le 100) {
                            Write-Progress -Activity $act -Id 1 `
                                -Status ($itemFmt -f $i, $total, $name) `
                                -PercentComplete $pct `
                                -CurrentOperation ($pctFmt -f $p)
                        }
                    }
                }
        }
        $last = $id
        if ($total -gt 0 -and $total -le $names.Count -and $names[$total - 1]) { $last = $names[$total - 1] }
        Write-Progress -Activity $act -Id 1 `
            -Status ($itemFmt -f $total, $total, $last) -PercentComplete 100
    }
    if ($run.TimedOut) {
        Write-Err $script:Strings['Winget.Timeout']
        $script:RunAborted = $true
    }

    # The outcome reported by winget is not reliable: an installer closed by
    # hand counts as failed even if it finished the job, and the messages are
    # localized. Re-verify what is actually left behind instead.
    Write-Info ''
    Write-Step $script:Strings['Winget.Recheck']
    $stillIds = @((Get-WingetUpgradable -Source 'winget' -Exclude $Exclude -Backend $WingetBackend).Rows.Id)
    $left     = @($before | Where-Object { $stillIds -contains $_.Id })
    $doneN    = $before.Count - $left.Count

    Write-Ok ($script:Strings['Winget.UpdatedFmt'] -f $doneN, $before.Count)
    foreach ($p in $before) {
        [void]$pkgResults.Add([pscustomobject]@{
            Id = $p.Id; Name = $p.Name; From = $p.From; To = $p.To
            Result = $(if ($left | Where-Object { $_.Id -eq $p.Id }) { 'left-behind' } else { 'updated' }) })
    }
    if ($left.Count) {
        Write-Warn ($script:Strings['Winget.LeftFmt'] -f $left.Count)
        $left | ForEach-Object {
            Write-Info ($script:Strings['Winget.LeftItemFmt'] -f $_.Name, $_.Id) -Color Yellow
        }
        # Two possible causes; winget's own status lines say which. When it
        # declares the installation-technology mismatch, only uninstall +
        # install gets through: --uninstall-previous is refused with the same
        # block, measured in the field.
        Write-Info $script:Strings['Winget.CauseHeader']
        Write-Info $script:Strings['Winget.Cause1']
        Write-Info $script:Strings['Winget.Cause2']
        if (Test-WingetTechMismatch -Status $run.Status) {
            Write-Info $script:Strings['Winget.Cause3']
            $left | ForEach-Object {
                Write-Info ($script:Strings['Winget.UninstallCmdFmt'] -f $_.Id)
                Write-Info ($script:Strings['Winget.InstallCmdFmt']   -f $_.Id)
            }
            Write-Info $script:Strings['Winget.WarnBackup']
            Write-Info $script:Strings['Winget.WarnWait']
            Write-Info $script:Strings['Winget.WarnUac']
            Write-Info $script:Strings['Winget.NoUninstallPrevious']
        }
        else {
            Write-Info $script:Strings['Winget.GenericLead']
            Write-Info $script:Strings['Winget.GenericUninstall']
            Write-Info $script:Strings['Winget.GenericInstall']
        }
    }
    $script:Report[$script:Strings['Report.AppWinget']] =
        $script:Strings['Winget.ReportUpdatedFmt'] -f $doneN, $before.Count
    $script:PhaseData['Winget'] = [pscustomobject]@{
        Status = 'done'; Backend = $scan.Backend; Packages = @($pkgResults.ToArray()) }
}

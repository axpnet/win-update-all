function Invoke-WuPhase {
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$Auto,
        [switch]$SkipWindowsUpdate,
        [switch]$SkipDrivers,
        [switch]$IncludeFeatureUpdates,
        [switch]$IgnorePendingReboot,
        [bool]$PendingReboot = $false
    )
    $catUpgrade = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'   # "Upgrades" category

    Write-Section $script:Strings['Section.Wu']
    if ($SkipWindowsUpdate) {
        Write-Warn $script:Strings['Wu.Skipped']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Report.Skipped']
        return
    }
    if ($PendingReboot -and -not $CheckOnly -and -not $IgnorePendingReboot) {
        Write-Warn $script:Strings['Reboot.SkipWu']
        Write-Step $script:Strings['Reboot.SkipWuHint']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Reboot.SkipWu']
        return
    }

    Write-Step $script:Strings['Wu.Searching']
    $search = Invoke-Watched -Label 'Windows Update search' -LimitMinutes 20 `
                             -ArgumentList @($catUpgrade) -Work {
        param($catUpgrade)
        $s = New-Object -ComObject Microsoft.Update.Session
        $s.ClientApplicationID = 'WinUpdateAll'
        $r = $s.CreateUpdateSearcher().Search('IsInstalled=0 AND IsHidden=0')
        for ($i = 0; $i -lt $r.Updates.Count; $i++) {
            $u  = $r.Updates.Item($i)
            $up = $false
            for ($c = 0; $c -lt $u.Categories.Count; $c++) {
                if ($u.Categories.Item($c).CategoryID -eq $catUpgrade) { $up = $true }
            }
            [pscustomobject]@{
                Title      = [string]$u.Title
                UpdateID   = [string]$u.Identity.UpdateID
                IsDriver   = ($u.Type -eq 2)
                IsUpgrade  = $up
                SizeMB     = [math]::Round($u.MaxDownloadSize / 1MB, 1)
                Downloaded = [bool]$u.IsDownloaded
            }
        }
    }

    if ($search.TimedOut) {
        Write-Err $script:Strings['Wu.SearchTimeout']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.SearchTimeoutReport']
    }
    elseif ($search.Error) {
        Write-Warn ($script:Strings['Wu.ApiErrorFmt'] -f $search.Error)
        Write-Step $script:Strings['Wu.Fallback']
        try {
            Start-Process -FilePath "$env:SystemRoot\System32\UsoClient.exe" `
                          -ArgumentList 'StartInteractiveScan' -WindowStyle Hidden
        }
        catch { }
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.FallbackReport']
    }
    else {
        $found = @($search.Output)
        Write-Step ($script:Strings['Wu.DoneInFmt'] -f $search.Seconds)

        if ($found.Count -eq 0) {
            Write-Ok $script:Strings['Wu.UpToDate']
            $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Report.UpToDate']
        }
        else {
            $upgrades = @($found | Where-Object { $_.IsUpgrade })
            $drivers  = @($found | Where-Object { $_.IsDriver -and -not $_.IsUpgrade })
            $normal   = @($found | Where-Object { -not $_.IsDriver -and -not $_.IsUpgrade })

            Write-Host ''
            Write-Host ($script:Strings['Wu.FoundFmt'] -f $found.Count) -ForegroundColor White
            foreach ($u in $found) {
                # some cumulative updates declare a plainly wrong size
                $size = if ($u.SizeMB -le 0 -or $u.SizeMB -gt 10240) { $script:Strings['Wu.SizeUnknown'] } else { "$($u.SizeMB) MB" }
                $tag  = if ($u.IsUpgrade) { $script:Strings['Wu.TagUpgrade'] + ' ' } elseif ($u.IsDriver) { $script:Strings['Wu.TagDriver'] + '   ' } else { '           ' }
                Write-Host ("   - {0}{1}  ({2})" -f $tag, $u.Title, $size) -ForegroundColor Gray
            }

            $selected = @($normal)
            if ($drivers.Count) {
                if ($SkipDrivers) {
                    Write-Step ($script:Strings['Wu.DriversSkippedFmt'] -f $drivers.Count)
                }
                else {
                    $selected += $drivers
                }
            }
            if ($upgrades.Count) {
                if ($IncludeFeatureUpdates) {
                    Write-Warn $script:Strings['Wu.IncludeUpgrade']
                    $selected += $upgrades
                }
                else {
                    Write-Host ''
                    Write-Warn ($script:Strings['Wu.ExcludeUpgradeFmt'] -f $upgrades.Count)
                    $upgrades | ForEach-Object { Write-Host "        - $($_.Title)" -ForegroundColor Yellow }
                    Write-Host "        $($script:Strings['Wu.ExcludeUpgradeHint1'])" -ForegroundColor DarkGray
                    Write-Host "        $($script:Strings['Wu.ExcludeUpgradeHint2'])" -ForegroundColor DarkGray
                }
            }

            if ($selected.Count -eq 0) {
                Write-Ok $script:Strings['Wu.NothingSelected']
                $script:Report[$script:Strings['Report.Wu']] =
                    $script:Strings['Wu.FoundNoneSelectedFmt'] -f $found.Count
            }
            elseif (-not (Confirm-Action -Question ($script:Strings['Wu.ConfirmFmt'] -f $selected.Count) `
                                             -CheckOnly:$CheckOnly -Auto:$Auto)) {
                $script:Report[$script:Strings['Report.Wu']] =
                    $script:Strings['Wu.AvailableSkippedFmt'] -f $selected.Count
            }
            else {
                $ids   = @($selected | ForEach-Object { $_.UpdateID })
                $limit = if ($IncludeFeatureUpdates) { 120 } else { 60 }

                # The '::' status lines are localized strings produced here and
                # passed into the job: the job is a separate process and does
                # not see the module string table.
                $wuArgs = @()
                $wuArgs += , $ids
                $wuArgs += $script:Strings['Wu.Job.ReRead']
                $wuArgs += $script:Strings['Wu.Job.DownloadingFmt']
                $wuArgs += $script:Strings['Wu.Job.DownloadDoneFmt']
                $wuArgs += $script:Strings['Wu.Job.InstallingFmt']
                $wuArgs += $script:Strings['Wu.Job.Empty']
                $wuArgs += $script:Strings['Wu.Job.NoDownload']
                $wuArgs += $script:Strings['Wu.Job.Busy']

                $inst = Invoke-Watched -Label 'Windows Update' -LimitMinutes $limit `
                                       -ArgumentList $wuArgs -Work {
                    param($ids, $mReRead, $mDownloading, $mDownloadDone, $mInstalling,
                          $mEmpty, $mNoDownload, $mBusy)
                    $s = New-Object -ComObject Microsoft.Update.Session
                    $s.ClientApplicationID = 'WinUpdateAll'
                    $mReRead
                    $r    = $s.CreateUpdateSearcher().Search('IsInstalled=0 AND IsHidden=0')
                    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
                    for ($i = 0; $i -lt $r.Updates.Count; $i++) {
                        $u = $r.Updates.Item($i)
                        if ($ids -notcontains [string]$u.Identity.UpdateID) { continue }
                        if (-not $u.EulaAccepted) { try { $u.AcceptEula() } catch { } }
                        $null = $coll.Add($u)
                    }
                    if ($coll.Count -eq 0) {
                        [pscustomobject]@{ Phase = 'empty'; Message = $mEmpty }
                        return
                    }
                    $mDownloading -f $coll.Count
                    $d = $s.CreateUpdateDownloader()
                    $d.Updates = $coll
                    $dr = $d.Download()
                    $mDownloadDone -f $dr.ResultCode

                    $toInstall = New-Object -ComObject Microsoft.Update.UpdateColl
                    $titles    = @()
                    for ($i = 0; $i -lt $coll.Count; $i++) {
                        $u = $coll.Item($i)
                        if ($u.IsDownloaded) { $null = $toInstall.Add($u); $titles += [string]$u.Title }
                    }
                    if ($toInstall.Count -eq 0) {
                        [pscustomobject]@{ Phase = 'download'; Message = $mNoDownload }
                        return
                    }
                    $inst = $s.CreateUpdateInstaller()
                    if ($inst.IsBusy) {
                        [pscustomobject]@{ Phase = 'busy'; Message = $mBusy }
                        return
                    }
                    $mInstalling -f $toInstall.Count
                    $inst.Updates = $toInstall
                    $ir  = $inst.Install()
                    $per = @()
                    for ($i = 0; $i -lt $toInstall.Count; $i++) {
                        $ur = $ir.GetUpdateResult($i)
                        $per += [pscustomobject]@{
                            Title      = $titles[$i]
                            ResultCode = [int]$ur.ResultCode
                            HResult    = [int]$ur.HResult
                        }
                    }
                    [pscustomobject]@{
                        Phase   = 'done'
                        Overall = [int]$ir.ResultCode
                        Reboot  = [bool]$ir.RebootRequired
                        Count   = [int]$toInstall.Count
                        Per     = $per
                    }
                }

                if ($inst.TimedOut) {
                    Write-Err ($script:Strings['Wu.InstallTimeoutFmt'] -f $limit)
                    Write-Step $script:Strings['Wu.InstallTimeoutHint']
                    $script:Report[$script:Strings['Report.Wu']] =
                        $script:Strings['Wu.InstallTimeoutReportFmt'] -f $limit
                }
                elseif ($inst.Error) {
                    Write-Err ($script:Strings['Wu.ErrorFmt'] -f $inst.Error)
                    $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.ErrorReport']
                }
                else {
                    $res = @($inst.Output | Where-Object { $_.Phase }) | Select-Object -First 1
                    if (-not $res) {
                        Write-Err $script:Strings['Wu.MissingResult']
                        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.MissingResultReport']
                    }
                    elseif ($res.Phase -ne 'done') {
                        Write-Err ($script:Strings['Wu.ErrorFmt'] -f $res.Message)
                        $script:Report[$script:Strings['Report.Wu']] = $res.Message
                    }
                    else {
                        # per-update outcome: in v1 a failed driver marked the
                        # whole batch as failed
                        $okN = 0; $koN = 0
                        foreach ($p in @($res.Per)) {
                            if ($p.ResultCode -eq 2 -or $p.ResultCode -eq 3) {
                                $okN++
                                Write-Ok $p.Title
                            }
                            else {
                                $koN++
                                Write-Err $p.Title
                                Write-Host ('        ' + ($script:Strings['Wu.FailDetailFmt'] -f $p.ResultCode, (Format-WuHResult $p.HResult))) -ForegroundColor DarkGray
                            }
                        }
                        if ($res.Reboot) {
                            $script:RebootNeeded = $true
                            Write-Warn $script:Strings['Wu.RebootRequired']
                        }
                        $script:Report[$script:Strings['Report.Wu']] =
                            $script:Strings['Wu.ReportFmt'] -f $okN, $koN
                    }
                }
            }
        }
    }
}

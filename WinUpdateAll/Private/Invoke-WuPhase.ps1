function Invoke-WuPhase {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSupportsShouldProcess', '')]
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$Auto,
        [switch]$SkipWindowsUpdate,
        [switch]$SkipDrivers,
        [switch]$IncludeFeatureUpdates,
        [switch]$IgnorePendingReboot,
        [switch]$WhatIf,
        [string[]]$ExcludeKB = @(),
        [bool]$PendingReboot = $false
    )
    $catUpgrade    = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'   # "Upgrades" category
    $catDefinition = 'e0789628-ce08-4437-be74-2495b842f43b'   # "Definition Updates" category
    $entries    = New-Object System.Collections.ArrayList

    # Normalized here too: the phase is also reachable through tests and
    # the values must match the upper-case 'KB<digits>' the search emits.
    $excludeKBList = @(Resolve-WinUpdateAllExcludeKB -Value $ExcludeKB)
    $kbSet = @{}
    foreach ($k in $excludeKBList) { $kbSet[$k] = $true }

    Write-Section $script:Strings['Section.Wu']
    if ($SkipWindowsUpdate) {
        Write-Warn $script:Strings['Wu.Skipped']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Report.Skipped']
        $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{ Status = 'skipped'; Entries = @() }
        return
    }
    if ($PendingReboot -and -not $CheckOnly -and -not $WhatIf -and -not $IgnorePendingReboot) {
        Write-Warn $script:Strings['Reboot.SkipWu']
        Write-Step $script:Strings['Reboot.SkipWuHint']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Reboot.SkipWu']
        $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{ Status = 'pending-reboot'; Entries = @() }
        return
    }

    Write-Step $script:Strings['Wu.Searching']
    # Under -Quiet the found list stays in the log buffer, except when an
    # interactive prompt is about to ask about it: those lines must reach
    # the console or the question refers to nothing visible.
    $showList = $script:Quiet -and -not $CheckOnly -and -not $Auto -and -not $WhatIf

    # Maps one IUpdate to the entry shape used below. It is a self-contained
    # scriptblock passed into the job through ArgumentList: the job is a
    # separate process and cannot see module functions. The KB number comes
    # from KBArticleIDs first (the first id, as KB<digits>): an update whose
    # title carries no "KBnnnn" would otherwise be impossible to exclude.
    # The title regex stays as fallback for updates without metadata.
    $mapUpdate = {
        param($u, $catUpgrade, $catDefinition)
        $up = $false
        $isDefinition = $false
        for ($c = 0; $c -lt $u.Categories.Count; $c++) {
            $catId = $u.Categories.Item($c).CategoryID
            if ($catId -eq $catUpgrade)    { $up = $true }
            if ($catId -eq $catDefinition) { $isDefinition = $true }
        }
        $kb = ''
        $kbIds = $null
        try { $kbIds = $u.KBArticleIDs } catch { $kbIds = $null }
        if ($kbIds) {
            $mKb = [regex]::Match([string]$kbIds, '\d+')
            if ($mKb.Success) { $kb = 'KB' + $mKb.Value }
        }
        if (-not $kb) {
            # Localized titles do not always write "KBnnnn": Defender
            # intelligence updates end with "-2267602 KB" or carry
            # "KB 2267602". KB numbers are 6 to 8 digits; the lookarounds
            # keep version numbers (1.463.621.0) and sizes (1478.4 MB)
            # from matching.
            $m = [regex]::Match([string]$u.Title,
                '(?<![A-Za-z0-9])KB\s*(\d{6,8})(?![\d.])|(?<![\d.])(\d{6,8})\s*KB(?![A-Za-z0-9])',
                'IgnoreCase')
            if ($m.Success) {
                $digits = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
                $kb = 'KB' + $digits
            }
        }
        # MaxDownloadSize is the full package; MinDownloadSize is what the
        # download actually fetches (a few MB for intelligence updates).
        # Windows reports MinDownloadSize = 0 for Definition Updates, where
        # Max is the whole signature package: show no size instead.
        $sizeBytes = [double]$u.MaxDownloadSize
        $minBytes  = 0.0
        try { $minBytes = [double]$u.MinDownloadSize } catch { $minBytes = 0.0 }
        if ($minBytes -gt 0) { $sizeBytes = $minBytes }
        elseif ($isDefinition) { $sizeBytes = 0.0 }
        [pscustomobject]@{
            Title      = [string]$u.Title
            UpdateID   = [string]$u.Identity.UpdateID
            IsDriver   = ($u.Type -eq 2)
            IsUpgrade  = $up
            Kind       = $(if ($up) { 'feature' } elseif ($u.Type -eq 2) { 'driver' } else { 'normal' })
            KB         = $kb
            SizeMB     = [math]::Round($sizeBytes / 1MB, 1)
            Downloaded = [bool]$u.IsDownloaded
        }
    }

    # Start-Job serializes a scriptblock argument to its source text: pass
    # the text and rebuild the scriptblock inside the job, or the job tries
    # to run the whole source as a command name.
    $search = Invoke-Watched -Label 'Windows Update search' -LimitMinutes 20 `
                             -ArgumentList @($catUpgrade, $catDefinition, $mapUpdate.ToString()) -Work {
        param($catUpgrade, $catDefinition, $mapSource)
        $mapUpdate = [scriptblock]::Create($mapSource)
        $s = New-Object -ComObject Microsoft.Update.Session
        $s.ClientApplicationID = 'WinUpdateAll'
        $r = $s.CreateUpdateSearcher().Search('IsInstalled=0 AND IsHidden=0')
        for ($i = 0; $i -lt $r.Updates.Count; $i++) {
            & $mapUpdate $r.Updates.Item($i) $catUpgrade $catDefinition
        }
    }

    if ($search.TimedOut) {
        Write-Err $script:Strings['Wu.SearchTimeout']
        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.SearchTimeoutReport']
        $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{ Status = 'timeout'; Entries = @() }
        $script:RunAborted = $true
    }
    elseif ($search.Error) {
        Write-Warn ($script:Strings['Wu.ApiErrorFmt'] -f $search.Error)
        if ($CheckOnly -or $WhatIf) {
            # UsoClient StartInteractiveScan lets Windows download and
            # install by its own policy: under -CheckOnly/-WhatIf nothing
            # may run, so only the search error is reported.
            $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.SearchErrorReport']
            $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{
                Status = 'failed'; Entries = @(); Error = [string]$search.Error }
            $script:RunFailed = $true
        }
        else {
            Write-Step $script:Strings['Wu.Fallback']
            try {
                Start-Process -FilePath "$env:SystemRoot\System32\UsoClient.exe" `
                              -ArgumentList 'StartInteractiveScan' -WindowStyle Hidden
            }
            catch { }
            $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.FallbackReport']
            $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{ Status = 'fallback'; Entries = @() }
            $script:RunFailed = $true
        }
    }
    else {
        $found = @($search.Output)
        Write-Step ($script:Strings['Wu.DoneInFmt'] -f $search.Seconds)

        if ($found.Count -eq 0) {
            Write-Ok $script:Strings['Wu.UpToDate']
            $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Report.UpToDate']
            $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{ Status = 'up-to-date'; Entries = @() }
        }
        else {
            $upgrades = @($found | Where-Object { $_.IsUpgrade })
            $drivers  = @($found | Where-Object { $_.IsDriver -and -not $_.IsUpgrade })
            $normal   = @($found | Where-Object { -not $_.IsDriver -and -not $_.IsUpgrade })

            Write-Info ''
            Write-Info ($script:Strings['Wu.FoundFmt'] -f $found.Count) -Color White -ToConsole:$showList
            foreach ($u in $found) {
                # some cumulative updates declare a plainly wrong size
                $size = if ($u.SizeMB -le 0 -or $u.SizeMB -gt 10240) { $script:Strings['Wu.SizeUnknown'] } else { "$($u.SizeMB) MB" }
                $tag  = if ($u.IsUpgrade) { $script:Strings['Wu.TagUpgrade'] + ' ' } elseif ($u.IsDriver) { $script:Strings['Wu.TagDriver'] + '   ' } else { '           ' }
                Write-Info ("   - {0}{1}  ({2})" -f $tag, $u.Title, $size) -ToConsole:$showList
            }

            # -ExcludeKB: one localized line per skipped update; under
            # -Quiet the line lands in the log through the UI buffer.
            $kbSkipped = @($found | Where-Object { $_.KB -and $kbSet.ContainsKey($_.KB) })
            foreach ($u in $kbSkipped) {
                Write-Step ($script:Strings['Wu.ExcludeKBFmt'] -f $u.Title)
            }

            $selected = @($normal)
            if ($drivers.Count) {
                if ($SkipDrivers) {
                    Write-Step ($script:Strings['Wu.DriversSkippedFmt'] -f $drivers.Count) -ToConsole:$showList
                }
                else {
                    $selected += $drivers
                }
            }
            if ($upgrades.Count) {
                if ($IncludeFeatureUpdates) {
                    Write-Warn $script:Strings['Wu.IncludeUpgrade'] -ToConsole:$showList
                    $selected += $upgrades
                }
                else {
                    Write-Info ''
                    Write-Warn ($script:Strings['Wu.ExcludeUpgradeFmt'] -f $upgrades.Count) -ToConsole:$showList
                    $upgrades | ForEach-Object { Write-Info "        - $($_.Title)" -ToConsole:$showList }
                    Write-Info "        $($script:Strings['Wu.ExcludeUpgradeHint1'])" -ToConsole:$showList
                    Write-Info "        $($script:Strings['Wu.ExcludeUpgradeHint2'])" -ToConsole:$showList
                }
            }

            # An excluded KB is never selected, whatever the mode: normal,
            # drivers included, feature updates with -IncludeFeatureUpdates.
            $selected = @($selected | Where-Object { -not ($_.KB -and $kbSet.ContainsKey($_.KB)) })

            if ($selected.Count -eq 0) {
                Write-Ok $script:Strings['Wu.NothingSelected']
                $script:Report[$script:Strings['Report.Wu']] =
                    $script:Strings['Wu.FoundNoneSelectedFmt'] -f $found.Count
                foreach ($u in $found) {
                    $res = if ($u.KB -and $kbSet.ContainsKey($u.KB)) { 'excluded' } else { 'skipped' }
                    [void]$entries.Add([pscustomobject]@{
                        Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                        Result = $res; ResultCode = $null; HResult = $null })
                }
                $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{
                    Status = 'nothing-selected'; Entries = @($entries.ToArray()) }
            }
            elseif ($WhatIf -and -not $CheckOnly) {
                Write-Ok ($script:Strings['Wu.WhatIfReportFmt'] -f $selected.Count)
                $script:Report[$script:Strings['Report.Wu']] =
                    $script:Strings['Wu.WhatIfReportFmt'] -f $selected.Count
                $selIds = @($selected | ForEach-Object { $_.UpdateID })
                foreach ($u in $found) {
                    $res = if ($u.KB -and $kbSet.ContainsKey($u.KB)) { 'excluded' }
                           elseif ($selIds -contains $u.UpdateID) { 'would-install' }
                           else { 'skipped' }
                    [void]$entries.Add([pscustomobject]@{
                        Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                        Result = $res; ResultCode = $null; HResult = $null })
                }
                $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{
                    Status = 'what-if'; Entries = @($entries.ToArray()) }
            }
            elseif (-not (Confirm-Action -Question ($script:Strings['Wu.ConfirmFmt'] -f $selected.Count) `
                                             -CheckOnly:$CheckOnly -Auto:$Auto -WhatIf:$WhatIf)) {
                $script:Report[$script:Strings['Report.Wu']] =
                    $script:Strings['Wu.AvailableSkippedFmt'] -f $selected.Count
                $selIds = @($selected | ForEach-Object { $_.UpdateID })
                foreach ($u in $found) {
                    [void]$entries.Add([pscustomobject]@{
                        Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                        Result = $(if ($selIds -contains $u.UpdateID) { 'skipped' } else { 'excluded' })
                        ResultCode = $null; HResult = $null })
                }
                $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{
                    Status = 'skipped'; Entries = @($entries.ToArray()) }
            }
            else {
                $ids   = @($selected | ForEach-Object { $_.UpdateID })
                $limit = if ($IncludeFeatureUpdates) { 120 } else { 60 }

                # The '::' status lines are localized strings produced here and
                # passed into the job: the job is a separate process and does
                # not see the module string table. The same goes for the bar
                # texts and for the factory that builds the COM objects: the
                # job cannot see module functions, so the real factory is
                # passed as source text and rebuilt inside.
                $wuCtxSource = {
                    $sess = New-Object -ComObject Microsoft.Update.Session
                    $sess.ClientApplicationID = 'WinUpdateAll'
                    [pscustomobject]@{
                        Session       = $sess
                        NewCollection = { New-Object -ComObject Microsoft.Update.UpdateColl }
                    }
                }.ToString()

                $wuArgs = @()
                $wuArgs += , $ids
                $wuArgs += $script:Strings['Wu.Job.ReRead']
                $wuArgs += $script:Strings['Wu.Job.DownloadingFmt']
                $wuArgs += $script:Strings['Wu.Job.DownloadDoneFmt']
                $wuArgs += $script:Strings['Wu.Job.InstallingFmt']
                $wuArgs += $script:Strings['Wu.Job.Empty']
                $wuArgs += $script:Strings['Wu.Job.NoDownload']
                $wuArgs += $script:Strings['Wu.Job.Busy']
                $wuArgs += $script:Strings['Wu.Progress.Download']
                $wuArgs += $script:Strings['Wu.Progress.Install']
                $wuArgs += $script:Strings['Progress.ItemFmt']
                $wuArgs += $script:Strings['Progress.PctFmt']
                $wuArgs += $script:Strings['Wu.Job.AsyncFallbackFmt']
                $wuArgs += $script:Strings['Wu.ResultNames']
                # The COM factory stays the last argument: the job tests
                # replace it with fake WUA objects.
                $wuArgs += $wuCtxSource

                $inst = Invoke-Watched -Label 'Windows Update' -LimitMinutes $limit `
                                       -ArgumentList $wuArgs -ProgressId 10 `
                                       -ProgressParentId $script:ProgressRootId -Work {
                    param($ids, $mReRead, $mDownloading, $mDownloadDone, $mInstalling,
                          $mEmpty, $mNoDownload, $mBusy,
                          $actDownload, $actInstall, $itemFmt, $pctFmt, $mAsyncFail,
                          $resultNames, $ctxSource)
                    $ctx = & ([scriptblock]::Create($ctxSource))
                    $s   = $ctx.Session
                    $mReRead
                    $r    = $s.CreateUpdateSearcher().Search('IsInstalled=0 AND IsHidden=0')
                    $coll = & $ctx.NewCollection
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

                    # WUA async API: BeginDownload/BeginInstall hand back a job
                    # object; IsCompleted/GetProgress are polled and EndDownload/
                    # EndInstall return the same result objects the synchronous
                    # calls do. The Begin methods want callback objects on two
                    # IUnknown interfaces: PowerShell cannot implement COM
                    # interfaces, so tiny types are compiled with Add-Type. If
                    # that or the Begin call itself fails, the synchronous path
                    # below runs exactly as before (heartbeat only).
                    $callbacks = $null
                    try {
                        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WinUpdateAllWuaCallbacks
{
    // Public member so Windows PowerShell 5.1 Add-Type does not warn that
    // the generated type has no public properties or methods.
    public const int Version = 1;
    [ComImport, Guid("8c3f1cdd-6173-4591-aebd-a56a53ca77c1"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IDownloadProgressChangedCallback { void Invoke(IntPtr downloadJob, IntPtr callbackArgs); }
    [ComImport, Guid("77254866-9f5b-4c8e-b9e2-c77a8530d64b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IDownloadCompletedCallback { void Invoke(IntPtr downloadJob, IntPtr callbackArgs); }
    [ComImport, Guid("e01402d5-f8da-43ba-a012-38894bd048f1"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IInstallationProgressChangedCallback { void Invoke(IntPtr installationJob, IntPtr callbackArgs); }
    [ComImport, Guid("45f4f6f3-d602-4f98-9a8a-3efa152ad2d3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IInstallationCompletedCallback { void Invoke(IntPtr installationJob, IntPtr callbackArgs); }
    public class DownloadProgressChanged : IDownloadProgressChangedCallback { public void Invoke(IntPtr j, IntPtr a) { } }
    public class DownloadCompleted : IDownloadCompletedCallback { public void Invoke(IntPtr j, IntPtr a) { } }
    public class InstallationProgressChanged : IInstallationProgressChangedCallback { public void Invoke(IntPtr j, IntPtr a) { } }
    public class InstallationCompleted : IInstallationCompletedCallback { public void Invoke(IntPtr j, IntPtr a) { } }
}
'@ -ErrorAction Stop
                        $callbacks = [pscustomobject]@{
                            DownloadProgress = [WinUpdateAllWuaCallbacks+DownloadProgressChanged]::new()
                            DownloadDone     = [WinUpdateAllWuaCallbacks+DownloadCompleted]::new()
                            InstallProgress  = [WinUpdateAllWuaCallbacks+InstallationProgressChanged]::new()
                            InstallDone      = [WinUpdateAllWuaCallbacks+InstallationCompleted]::new()
                        }
                    }
                    catch { $callbacks = $null }

                    $dr = $null
                    $dlJob = $null
                    try {
                        if ($callbacks) {
                            $dlJob = $d.BeginDownload($callbacks.DownloadProgress,
                                                      $callbacks.DownloadDone, $null)
                        }
                        else {
                            $dlJob = $d.BeginDownload($null, $null, $null)
                        }
                        if ($null -eq $dlJob) { throw 'BeginDownload returned no job object' }
                    }
                    catch {
                        $mAsyncFail -f $_.Exception.Message
                        $dlJob = $null
                    }
                    if ($dlJob) {
                        $done = $false
                        while (-not $done) {
                            Start-Sleep -Milliseconds 500
                            try {
                                $p = $dlJob.GetProgress()
                            }
                            catch { $p = $null }
                            if ($null -ne $p) {
                                $idx = 0
                                try { $idx = [int]$p.CurrentUpdateIndex } catch { $idx = 0 }
                                $idx1 = [math]::Max(1, [math]::Min($coll.Count, $idx + 1))
                                $title = ''
                                try { $title = [string]$coll.Item($idx).Title } catch { }
                                $pct = 0
                                try { $pct = [math]::Max(0, [math]::Min(100, [int]$p.PercentComplete)) } catch { }
                                $cur = 0
                                try { $cur = [math]::Max(0, [math]::Min(100, [int]$p.CurrentUpdatePercentComplete)) } catch { }
                                Write-Progress -Activity $actDownload -Id 1 `
                                    -Status ($itemFmt -f $idx1, $coll.Count, $title) `
                                    -PercentComplete $pct `
                                    -CurrentOperation ($pctFmt -f $cur)
                            }
                            try { $done = [bool]$dlJob.IsCompleted } catch { $done = $true }
                        }
                        $dr = $d.EndDownload($dlJob)
                    }
                    else {
                        $dr = $d.Download()
                    }
                    # OperationResultCode 0..5, named in the run's language.
                    $rc     = [int]$dr.ResultCode
                    $rcName = @($resultNames -split '\|')
                    $rcText = if ($rc -ge 0 -and $rc -lt $rcName.Count) { $rcName[$rc] } else { '?' }
                    $mDownloadDone -f $rc, $rcText

                    $toInstall = & $ctx.NewCollection
                    $titles    = @()
                    $updIds    = @()
                    for ($i = 0; $i -lt $coll.Count; $i++) {
                        $u = $coll.Item($i)
                        if ($u.IsDownloaded) {
                            $null = $toInstall.Add($u)
                            $titles += [string]$u.Title
                            $updIds  += [string]$u.Identity.UpdateID
                        }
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

                    $ir = $null
                    $ijob = $null
                    try {
                        if ($callbacks) {
                            $ijob = $inst.BeginInstall($callbacks.InstallProgress,
                                                       $callbacks.InstallDone, $null)
                        }
                        else {
                            $ijob = $inst.BeginInstall($null, $null, $null)
                        }
                        if ($null -eq $ijob) { throw 'BeginInstall returned no job object' }
                    }
                    catch {
                        $mAsyncFail -f $_.Exception.Message
                        $ijob = $null
                    }
                    if ($ijob) {
                        $done = $false
                        while (-not $done) {
                            Start-Sleep -Milliseconds 500
                            try {
                                $p = $ijob.GetProgress()
                            }
                            catch { $p = $null }
                            if ($null -ne $p) {
                                $idx = 0
                                try { $idx = [int]$p.CurrentUpdateIndex } catch { $idx = 0 }
                                $idx1 = [math]::Max(1, [math]::Min($toInstall.Count, $idx + 1))
                                $title = ''
                                try { $title = [string]$toInstall.Item($idx).Title } catch { }
                                $pct = 0
                                try { $pct = [math]::Max(0, [math]::Min(100, [int]$p.PercentComplete)) } catch { }
                                $cur = 0
                                try { $cur = [math]::Max(0, [math]::Min(100, [int]$p.CurrentUpdatePercentComplete)) } catch { }
                                Write-Progress -Activity $actInstall -Id 2 `
                                    -Status ($itemFmt -f $idx1, $toInstall.Count, $title) `
                                    -PercentComplete $pct `
                                    -CurrentOperation ($pctFmt -f $cur)
                            }
                            try { $done = [bool]$ijob.IsCompleted } catch { $done = $true }
                        }
                        $ir = $inst.EndInstall($ijob)
                    }
                    else {
                        $ir = $inst.Install()
                    }
                    $per = @()
                    for ($i = 0; $i -lt $toInstall.Count; $i++) {
                        $ur = $ir.GetUpdateResult($i)
                        $per += [pscustomobject]@{
                            Title      = $titles[$i]
                            UpdateID   = $updIds[$i]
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

                $phaseStatus = 'done'
                if ($inst.TimedOut) {
                    Write-Err ($script:Strings['Wu.InstallTimeoutFmt'] -f $limit)
                    Write-Step $script:Strings['Wu.InstallTimeoutHint']
                    $script:Report[$script:Strings['Report.Wu']] =
                        $script:Strings['Wu.InstallTimeoutReportFmt'] -f $limit
                    $phaseStatus = 'timeout'
                    $script:RunAborted = $true
                }
                elseif ($inst.Error) {
                    Write-Err ($script:Strings['Wu.ErrorFmt'] -f $inst.Error)
                    $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.ErrorReport']
                    $phaseStatus = 'failed'
                    $script:RunFailed = $true
                }
                else {
                    $res = @($inst.Output | Where-Object { $_.Phase }) | Select-Object -First 1
                    if (-not $res) {
                        Write-Err $script:Strings['Wu.MissingResult']
                        $script:Report[$script:Strings['Report.Wu']] = $script:Strings['Wu.MissingResultReport']
                        $phaseStatus = 'failed'
                        $script:RunFailed = $true
                    }
                    elseif ($res.Phase -ne 'done') {
                        Write-Err ($script:Strings['Wu.ErrorFmt'] -f $res.Message)
                        $script:Report[$script:Strings['Report.Wu']] = $res.Message
                        $phaseStatus = 'failed'
                        $script:RunFailed = $true
                    }
                    else {
                        # per-update outcome: in v1 a failed driver marked the
                        # whole batch as failed
                        $okN = 0; $koN = 0
                        $perById = @{}
                        foreach ($p in @($res.Per)) { $perById[[string]$p.UpdateID] = $p }
                        foreach ($u in $found) {
                            $isSel = $ids -contains $u.UpdateID
                            $p     = $perById[[string]$u.UpdateID]
                            if (-not $isSel) {
                                [void]$entries.Add([pscustomobject]@{
                                    Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                                    Result = 'excluded'; ResultCode = $null; HResult = $null })
                                continue
                            }
                            if ($p -and ($p.ResultCode -eq 2 -or $p.ResultCode -eq 3)) {
                                $okN++
                                Write-Ok $u.Title
                                [void]$entries.Add([pscustomobject]@{
                                    Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                                    Result = 'installed'; ResultCode = $p.ResultCode; HResult = $p.HResult })
                            }
                            else {
                                $koN++
                                Write-Err $u.Title
                                $rc = if ($p) { $p.ResultCode } else { $null }
                                $hr = if ($p) { $p.HResult } else { $null }
                                $detail = if ($null -ne $hr) { Format-WuHResult ([int]$hr) } else { '' }
                                Write-Info ("        " + ($script:Strings['Wu.FailDetailFmt'] -f $rc, $detail))
                                [void]$entries.Add([pscustomobject]@{
                                    Title = $u.Title; KB = $u.KB; Kind = $u.Kind
                                    Result = 'failed'; ResultCode = $rc; HResult = $hr })
                            }
                        }
                        if ($koN -gt 0) { $phaseStatus = 'partial'; $script:RunFailed = $true }
                        if ($res.Reboot) {
                            $script:RebootNeeded = $true
                            Write-Warn $script:Strings['Wu.RebootRequired']
                        }
                        $script:Report[$script:Strings['Report.Wu']] =
                            $script:Strings['Wu.ReportFmt'] -f $okN, $koN
                    }
                }
                $script:PhaseData['WindowsUpdate'] = [pscustomobject]@{
                    Status = $phaseStatus; Entries = @($entries.ToArray()) }
            }
        }
    }
}

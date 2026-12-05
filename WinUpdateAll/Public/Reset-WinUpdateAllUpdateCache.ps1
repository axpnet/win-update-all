function Reset-WinUpdateAllUpdateCache {
    <#
    .SYNOPSIS
        Resets the Windows Update download cache when updates get stuck.

    .DESCRIPTION
        The classic repair for a stuck Windows Update (downloads that never
        finish, 0x80070002 or 0x8024xxxx loops), and nothing more: it
        records the state of wuauserv, bits, cryptsvc and msiserver, stops
        the ones that are running, renames (never deletes)
        %WINDIR%\SoftwareDistribution and %WINDIR%\System32\catroot2 to
        '<name>.bak-yyyyMMdd-HHmmss' and starts again only the services
        that were running before, including the running services that
        depend on them (Stop-Service -Force stops those too). If a rename
        fails halfway, the folders already renamed are put back before
        the services are started again.

        The old folders are kept on purpose: delete the .bak-* folders by
        hand once updates work again.

        The command needs an elevated session (it does not relaunch
        itself through UAC) and refuses to run while a Windows Update
        install or a WinUpdateAll run is in progress. It asks for
        confirmation once, before anything is touched: a single No leaves
        the system untouched (Status 'cancelled'), a single Yes runs every
        step and the services that were running are always started again,
        in a finally path, whatever happened before. -WhatIf prints only
        the plan in the conditional form and changes nothing.

        It returns a WinUpdateAll.CacheResetResult object: Started and
        Ended (ISO 8601), per-service before/after status, the renamed
        folders, a Status ('done', 'what-if', 'cancelled', 'refused' or
        'failed') and Error.

        Out of scope on purpose: re-registering DLLs, winsock reset,
        BITS .dat files, the registry and group policy.

    .PARAMETER Language
        Overrides the display language for this call (see Languages).

    .EXAMPLE
        Reset-WinUpdateAllUpdateCache -WhatIf
        Shows what would be stopped, renamed and started.

    .EXAMPLE
        Reset-WinUpdateAllUpdateCache -Confirm:$false
        Runs the repair without prompts (still needs admin).
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [string]$Language
    )

    Set-WinUpdateAllCulture -Culture $Language

    $started   = Get-Date
    $whatIf    = [bool]$WhatIfPreference
    $status    = 'done'
    $errMsg    = $null
    $svcStates = New-Object System.Collections.ArrayList
    $renamed   = New-Object System.Collections.ArrayList

    if (-not $whatIf -and -not (Test-WinUpdateAllElevated)) {
        throw $script:Strings['Cache.AdminRequired']
    }

    $busy = Get-WuInstallBusy
    $refuse = $null
    if ($busy -eq $true) { $refuse = 'Cache.BusyWu' }

    # The same named mutex Invoke-WinUpdateAll holds for a whole run: a
    # reset started meanwhile must be refused, and a run started during a
    # reset is refused in turn. $script:RunInProgress only saw runs in
    # this session; the scheduled task lives in another process.
    $mutex = $null
    if (-not $refuse) {
        $mutex = Enter-WinUpdateAllMutex
        if (-not $mutex) { $refuse = 'Cache.BusyRun' }
    }
    if ($refuse) {
        if ($mutex) { Unlock-WinUpdateAllMutex -Mutex $mutex }
        Write-Err $script:Strings[$refuse]
        $r = [pscustomobject]@{
            Type     = 'WinUpdateAll.CacheResetResult'
            Started  = $started.ToString('o')
            Ended    = (Get-Date).ToString('o')
            Services = @()
            Renamed  = @()
            Status   = 'refused'
            Error    = $script:Strings[$refuse]
        }
        $r.PSObject.TypeNames.Insert(0, 'WinUpdateAll.CacheResetResult')
        return $r
    }

    try {
        Write-Section $script:Strings['Cache.Title']

        # ------------------------------------------------------- services ---
        $serviceNames = @('wuauserv', 'bits', 'cryptsvc', 'msiserver')
        $before = @{}
        foreach ($n in $serviceNames) {
            $svc = Get-Service -Name $n -ErrorAction SilentlyContinue
            $st  = if ($svc) { [string]$svc.Status } else { $null }
            $before[$n] = $st
            $disp = if ($st) { $st } else { $script:Strings['Cache.ServiceMissing'] }
            Write-Step ($script:Strings['Cache.ServiceLineFmt'] -f $n, $disp)
            [void]$svcStates.Add([pscustomobject]@{ Name = $n; Before = $st; After = $null })
        }
        $running = @($serviceNames | Where-Object { $before[$_] -eq 'Running' })

        # Stop-Service -Force also stops the running services that depend on
        # the targets: record them (transitively) so they can be started again
        # too. The list keeps dependencies before dependents, which is also
        # the order they must be started in.
        $affected = New-Object System.Collections.ArrayList
        $seen     = @{}
        foreach ($n in $running) {
            [void]$affected.Add($n)
            $seen[$n] = $true
        }
        $queue = New-Object System.Collections.Queue
        foreach ($n in $running) { $queue.Enqueue($n) }
        while ($queue.Count -gt 0) {
            $cur  = [string]$queue.Dequeue()
            $csvc = Get-Service -Name $cur -ErrorAction SilentlyContinue
            foreach ($d in @($csvc.DependentServices)) {
                if ($null -eq $d) { continue }
                $dn  = [string]$d.Name
                $dst = [string]$d.Status
                if ($dst -eq 'Running' -and -not $seen.ContainsKey($dn)) {
                    $seen[$dn] = $true
                    [void]$affected.Add($dn)
                    $queue.Enqueue($dn)
                    [void]$svcStates.Add([pscustomobject]@{ Name = $dn; Before = $dst; After = $null })
                }
            }
        }

        # --------------------------------------------------------- folders ---
        $stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
        $folders = @(
            [pscustomobject]@{ From = (Join-Path $env:WINDIR 'SoftwareDistribution'); To = $null },
            [pscustomobject]@{ From = (Join-Path $env:WINDIR 'System32\catroot2');       To = $null }
        )
        foreach ($f in $folders) { $f.To = "$($f.From).bak-$stamp" }
        $existing = @($folders | Where-Object {
            Test-Path -LiteralPath $_.From -PathType Container })
        foreach ($f in $folders) {
            if (-not (Test-Path -LiteralPath $f.From -PathType Container)) {
                Write-Step ($script:Strings['Cache.MissingFolderFmt'] -f $f.From)
            }
        }

        # --------------------------------------------- one confirmation ---
        # Ask once, before anything is touched: a single No leaves the system
        # untouched, a single Yes runs every step. -Confirm is forwarded
        # explicitly because common parameters bound on this call do not reach
        # the private confirmation function on their own.
        $targetParts = @()
        if ($affected.Count) { $targetParts += ($affected -join ', ') }
        foreach ($f in $existing) { $targetParts += ('{0} -> {1}' -f $f.From, $f.To) }
        $target = $targetParts -join '; '

        $spArgs = @{
            Target = $target
            Action = $script:Strings['Cache.Action.All']
        }
        if ($PSBoundParameters.ContainsKey('Confirm')) {
            $spArgs['Confirm'] = [System.Management.Automation.SwitchParameter](
                [bool]$PSBoundParameters['Confirm'])
        }
        $confirmed = Confirm-WinUpdateAllCacheReset @spArgs

        if ($whatIf) {
            # Only the plan, in the conditional form: nothing here reads as a
            # step that already happened.
            if ($affected.Count) {
                Write-Step ($script:Strings['Cache.WhatIfStopFmt'] -f ($affected -join ', '))
            }
            foreach ($f in $existing) {
                Write-Step ($script:Strings['Cache.WhatIfRenameFmt'] -f $f.From, $f.To)
            }
            if ($affected.Count) {
                Write-Step ($script:Strings['Cache.WhatIfStartFmt'] -f ($affected -join ', '))
            }
            Write-Info $script:Strings['Cache.WhatIfNote']
            $status = 'what-if'
        }
        elseif (-not $confirmed) {
            Write-Info $script:Strings['Cache.Cancelled']
            $status = 'cancelled'
        }
        else {
            $failed = $false
            try {
                # ------------------------------------------------------ stop ---
                foreach ($n in $affected) {
                    Write-Step ($script:Strings['Cache.StoppingFmt'] -f $n)
                    try { Stop-Service -Name $n -Force -ErrorAction Stop } catch { }
                    # A service that does not stop in time aborts the command:
                    # renaming locked folders would fail anyway.
                    $stoppedOk = $false
                    for ($i = 0; $i -lt 60; $i++) {
                        Start-Sleep -Milliseconds 500
                        $svc = Get-Service -Name $n -ErrorAction SilentlyContinue
                        if ($svc -and $svc.Status -eq 'Stopped') { $stoppedOk = $true; break }
                    }
                    if (-not $stoppedOk) {
                        $errMsg = $script:Strings['Cache.StopTimeoutFmt'] -f $n, 30
                        Write-Err $errMsg
                        $failed = $true
                        break
                    }
                }

                # ----------------------------------------------------- rename ---
                if (-not $failed) {
                    foreach ($f in $existing) {
                        Write-Step ($script:Strings['Cache.RenamingFmt'] -f $f.From, $f.To)
                        try {
                            $leaf = Split-Path -Leaf $f.From
                            Rename-Item -LiteralPath $f.From -NewName "$leaf.bak-$stamp" -ErrorAction Stop
                            [void]$renamed.Add([pscustomobject]@{ From = $f.From; To = $f.To })
                        }
                        catch {
                            $errMsg = $script:Strings['Cache.RenameFailedFmt'] -f $f.From, $_.Exception.Message
                            Write-Err $errMsg
                            # A half-done rename must not stay that way: put
                            # back the folders already renamed in this call.
                            foreach ($r in @($renamed)) {
                                $leaf = Split-Path -Leaf $r.From
                                try {
                                    Rename-Item -LiteralPath $r.To -NewName $leaf -ErrorAction Stop
                                    # put back: no longer reported as renamed
                                    [void]$renamed.Remove($r)
                                }
                                catch {
                                    Write-Err ($script:Strings['Cache.RollbackFailedFmt'] -f $r.To, $leaf)
                                }
                            }
                            $failed = $true
                            break
                        }
                    }
                }
            }
            finally {
                # Restarting the services that were running is never optional:
                # it runs whatever happened above.
                foreach ($n in $affected) {
                    Write-Step ($script:Strings['Cache.StartingFmt'] -f $n)
                    try { Start-Service -Name $n -ErrorAction Stop } catch { }
                }
            }

            # ------------------------------------------- verify the restart ---
            if ($affected.Count) {
                $down = @()
                for ($i = 0; $i -lt 60; $i++) {
                    Start-Sleep -Milliseconds 500
                    $down = @($affected | Where-Object {
                        $sv = Get-Service -Name $_ -ErrorAction SilentlyContinue
                        (-not $sv) -or ($sv.Status -ne 'Running')
                    })
                    if (-not $down.Count) { break }
                }
                if ($down.Count) {
                    $msg = $script:Strings['Cache.StartTimeoutFmt'] -f $down[0], 30
                    Write-Err $msg
                    Write-Info ($script:Strings['Cache.StartManualFmt'] -f $down[0])
                    if (-not $failed) { $errMsg = $msg; $failed = $true }
                }
            }
            if ($failed) { $status = 'failed' }
        }

        # --------------------------------------------------------- report ---
        foreach ($s in $svcStates) {
            $svc = Get-Service -Name $s.Name -ErrorAction SilentlyContinue
            if ($svc) { $s.After = [string]$svc.Status }
        }

        if ($status -eq 'failed') {
            Write-Err ($script:Strings['Cache.FailedFmt'] -f $errMsg)
        }
        elseif ($status -eq 'done') {
            Write-Ok $script:Strings['Cache.Done']
        }

        $result = [pscustomobject]@{
            Type     = 'WinUpdateAll.CacheResetResult'
            Started  = $started.ToString('o')
            Ended    = (Get-Date).ToString('o')
            Services = @($svcStates.ToArray())
            Renamed  = @($renamed.ToArray())
            Status   = $status
            Error    = $errMsg
        }
        $result.PSObject.TypeNames.Insert(0, 'WinUpdateAll.CacheResetResult')
        return $result
    }
    finally {
        Unlock-WinUpdateAllMutex -Mutex $mutex
    }
}

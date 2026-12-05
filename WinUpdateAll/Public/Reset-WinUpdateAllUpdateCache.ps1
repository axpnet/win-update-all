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
        that were running before.

        The old folders are kept on purpose: delete the .bak-* folders by
        hand once updates work again.

        The command needs an elevated session (it does not relaunch
        itself through UAC) and refuses to run while a Windows Update
        install or a WinUpdateAll run is in progress. Every step goes
        through ShouldProcess: -WhatIf describes the plan and changes
        nothing, -Confirm:$false skips the prompts.

        It returns a WinUpdateAll.CacheResetResult object: Started and
        Ended (ISO 8601), per-service before/after status, the renamed
        folders, a Status ('done', 'what-if', 'refused' or 'failed') and
        Error.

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
    $stopped   = New-Object System.Collections.ArrayList

    # Starts the given services again; used by the normal last step and
    # by the failure paths that must restore what was stopped.
    $startServices = {
        param([string[]]$Names)
        foreach ($n in $Names) {
            Write-Step ($script:Strings['Cache.StartingFmt'] -f $n)
            try { Start-Service -Name $n -ErrorAction Stop } catch { }
        }
    }

    if (-not $whatIf -and -not (Test-WinUpdateAllElevated)) {
        throw $script:Strings['Cache.AdminRequired']
    }

    $busy = Get-WuInstallBusy
    $refuse = $null
    if ($busy -eq $true)           { $refuse = 'Cache.BusyWu' }
    elseif ($script:RunInProgress) { $refuse = 'Cache.BusyRun' }
    if ($refuse) {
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

    $failed = $false

    # ---------------------------------------------------------- stop ---
    if ($running.Count) {
        if ($PSCmdlet.ShouldProcess(($running -join ', '), $script:Strings['Cache.Action.Stop'])) {
            foreach ($n in $running) {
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
                    Write-Step $script:Strings['Cache.RestoreFmt']
                    & $startServices -Names @($stopped)
                    $status = 'failed'
                    $failed = $true
                    break
                }
                [void]$stopped.Add($n)
            }
        }
        elseif ($whatIf) {
            foreach ($n in $running) { Write-Step ($script:Strings['Cache.StoppingFmt'] -f $n) }
        }
    }

    # --------------------------------------------------------- rename ---
    $stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
    $folders = @(
        [pscustomobject]@{ From = (Join-Path $env:WINDIR 'SoftwareDistribution'); To = $null },
        [pscustomobject]@{ From = (Join-Path $env:WINDIR 'System32\catroot2');       To = $null }
    )
    foreach ($f in $folders) { $f.To = "$($f.From).bak-$stamp" }

    if (-not $failed) {
        $existing = @($folders | Where-Object {
            Test-Path -LiteralPath $_.From -PathType Container })
        foreach ($f in $folders) {
            if (-not (Test-Path -LiteralPath $f.From -PathType Container)) {
                Write-Step ($script:Strings['Cache.MissingFolderFmt'] -f $f.From)
            }
        }
        if ($existing.Count) {
            if ($PSCmdlet.ShouldProcess((($existing | ForEach-Object { $_.From }) -join '; '),
                                      $script:Strings['Cache.Action.Rename'])) {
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
                        Write-Step $script:Strings['Cache.RestoreFmt']
                        & $startServices -Names @($stopped)
                        $status = 'failed'
                        $failed = $true
                        break
                    }
                }
            }
            elseif ($whatIf) {
                foreach ($f in $existing) {
                    Write-Step ($script:Strings['Cache.RenamingFmt'] -f $f.From, $f.To)
                }
            }
        }
    }

    # ---------------------------------------------------------- start ---
    if (-not $failed -and $running.Count) {
        if ($PSCmdlet.ShouldProcess(($running -join ', '), $script:Strings['Cache.Action.Start'])) {
            & $startServices -Names @($stopped)
        }
        elseif ($whatIf) {
            foreach ($n in $running) { Write-Step ($script:Strings['Cache.StartingFmt'] -f $n) }
        }
    }

    # --------------------------------------------------------- report ---
    foreach ($s in $svcStates) {
        $svc = Get-Service -Name $s.Name -ErrorAction SilentlyContinue
        if ($svc) { $s.After = [string]$svc.Status }
    }

    if ($whatIf)    { $status = 'what-if' }
    if ($status -eq 'what-if') {
        Write-Info $script:Strings['Cache.WhatIfNote']
    }
    elseif ($status -eq 'failed') {
        Write-Err ($script:Strings['Cache.FailedFmt'] -f $errMsg)
    }
    else {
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

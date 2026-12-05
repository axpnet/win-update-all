function Invoke-Watched {
    <#
        Runs a block in a separate job and keeps the window alive: it prints
        the lines the job emits with the '::' prefix and, every 15 seconds, a
        heartbeat with the elapsed time. Once $LimitMinutes expires the job is
        stopped and the check returns to the caller instead of hanging forever.

        The job is a separate process, so Windows Update COM objects are born
        and die inside it and never cross the boundary. Start-Job is kept on
        purpose: a stuck COM call can be killed, which Start-ThreadJob cannot
        guarantee the same way.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][scriptblock]$Work,
        [object[]]$ArgumentList = @(),
        [double]$LimitMinutes = 0,  # fractional, so -SelfTest can exercise the timeout in seconds
        [double]$HeartbeatSeconds = 15,
        # Progress relay: when -ProgressId is positive, Write-Progress records
        # the job emits are re-drawn in the parent. The job must use activity
        # ids starting at 1; each maps to ProgressId + id - 1 under
        # ProgressParentId (0 = top level). 0 disables the relay.
        [int]$ProgressId = 0,
        [int]$ProgressParentId = 0
    )
    $results  = New-Object System.Collections.ArrayList
    $status   = New-Object System.Collections.ArrayList
    $timedOut = $false
    $failure  = $null
    # The job is a new process and does not inherit the encoding set at the top
    # of the script: it starts in OEM (CP850 with Italian settings). winget
    # writes UTF-8, so the lines the job echoes with '::' came out with the
    # accented letters mangled. Setting [Console]::OutputEncoding inside the
    # job process fixes it on both 5.1 and 7.
    $jobInit = { try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { } }
    try {
        $job = Start-Job -ScriptBlock $Work -InitializationScript $jobInit `
                        -ArgumentList $ArgumentList -ErrorAction Stop
    }
    catch {
        return [pscustomobject]@{ Output = @(); Status = @(); TimedOut = $false; Error = $_.Exception.Message; Seconds = 0 }
    }
    $sw   = [Diagnostics.Stopwatch]::StartNew()
    $next = $HeartbeatSeconds
    $progressSeen = 0
    $progressIds  = @{}
    # The job's output is read straight from its child job, never with
    # Receive-Job: on PowerShell 7 Receive-Job also draws the job's own
    # progress records on the host, whatever $ProgressPreference or
    # -ProgressAction say. That second copy has the job's ids (1, 2), so it
    # replaced the run bar and duplicated every relayed bar. Errors are read
    # from ChildJobs[0].Error below, as before.
    $outSeen = 0
    $drainOutput = {
        $out = $job.ChildJobs[0].Output
        $count = $out.Count
        for ($i = $outSeen; $i -lt $count; $i++) {
            $item = $out[$i]
            if (($item -is [string]) -and $item.StartsWith('::')) {
                $line = $item.Substring(2)
                Write-Info ("       " + $line)
                [void]$status.Add($line)
            }
            elseif ($null -ne $item) {
                [void]$results.Add($item)
            }
        }
        $outSeen = $count
    }
    while ($true) {
        . $drainOutput
        if ($ProgressId -gt 0 -and $job.ChildJobs.Count) {
            # Progress records live next to the output stream, not in it:
            # Receive-Job never returns them. They accumulate in
            # ChildJobs[0].Progress, so only the tail since the last poll is
            # new. The record fields are relayed unchanged; only the bar id
            # is remapped into the parent's id space.
            $records = $job.ChildJobs[0].Progress
            if ($null -ne $records) {
                for ($i = $progressSeen; $i -lt $records.Count; $i++) {
                    $rec  = $records[$i]
                    # Activity id 0 is PowerShell's own record (5.1: preparing
                    # modules for first use), not the job's: skip it.
                    if ([int]$rec.ActivityId -lt 1) { continue }
                    $rid  = $ProgressId + [int]$rec.ActivityId - 1
                    $progressIds[$rid] = [string]$rec.Activity
                    Write-ProgressBar -Activity ([string]$rec.Activity) `
                        -Status ([string]$rec.StatusDescription) `
                        -PercentComplete $rec.PercentComplete `
                        -CurrentOperation ([string]$rec.CurrentOperation) `
                        -Id $rid -ParentId $ProgressParentId
                }
                $progressSeen = $records.Count
            }
        }
        if ($job.State -ne 'Running') { break }
        if ($sw.Elapsed.TotalSeconds -ge $next) {
            Write-Info ("       " + ($script:Strings['Job.Heartbeat'] -f $Label, $sw.Elapsed))
            # dense at first, then sparse: a long install must not fill the
            # window and the log with heartbeats
            $next += if ($sw.Elapsed.TotalMinutes -lt 2) { 15 } else { 60 }
        }
        if ($LimitMinutes -gt 0 -and $sw.Elapsed.TotalMinutes -ge $LimitMinutes) { $timedOut = $true; break }
        Sync-ProgressBar
        Start-Sleep -Milliseconds 400
    }
    $sw.Stop()
    if ($timedOut) {
        Stop-Job -Job $job -ErrorAction SilentlyContinue
    }
    else {
        . $drainOutput
        $errs = @($job.ChildJobs[0].Error)
        # On PowerShell 7 a failed job leaves .Error empty; the reason is in
        # JobStateInfo.Reason instead. Windows PowerShell 5.1 fills .Error.
        if (-not $errs.Count -and $job.State -eq 'Failed') {
            $reason = $job.ChildJobs[0].JobStateInfo.Reason
            if ($reason) { $errs = @($reason) }
        }
        if ($errs.Count) { $failure = (($errs | ForEach-Object { $_.ToString() }) -join ' / ') }
    }
    # Drain any progress records emitted between the last poll and the end
    # of the job, then complete every bar this job opened: done, timed out
    # or failed alike.
    if ($ProgressId -gt 0 -and $job.ChildJobs.Count) {
        $records = $job.ChildJobs[0].Progress
        if ($null -ne $records) {
            for ($i = $progressSeen; $i -lt $records.Count; $i++) {
                $rec  = $records[$i]
                if ([int]$rec.ActivityId -lt 1) { continue }
                $rid  = $ProgressId + [int]$rec.ActivityId - 1
                $progressIds[$rid] = [string]$rec.Activity
                Write-ProgressBar -Activity ([string]$rec.Activity) `
                    -Status ([string]$rec.StatusDescription) `
                    -PercentComplete $rec.PercentComplete `
                    -CurrentOperation ([string]$rec.CurrentOperation) `
                    -Id $rid -ParentId $ProgressParentId
            }
        }
    }
    foreach ($rid in @($progressIds.Keys)) {
        Write-ProgressBar -Activity $progressIds[$rid] -Id ([int]$rid) `
            -ParentId $ProgressParentId -Completed
    }
    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{
        Output   = $results.ToArray()
        Status   = $status.ToArray()
        TimedOut = $timedOut
        Error    = $failure
        Seconds  = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    }
}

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
        [double]$HeartbeatSeconds = 15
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
    while ($true) {
        foreach ($item in @(Receive-Job -Job $job -ErrorAction SilentlyContinue)) {
            if (($item -is [string]) -and $item.StartsWith('::')) {
                $line = $item.Substring(2)
                Write-Info ("       " + $line)
                [void]$status.Add($line)
            }
            elseif ($null -ne $item) {
                [void]$results.Add($item)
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
        Start-Sleep -Milliseconds 400
    }
    $sw.Stop()
    if ($timedOut) {
        Stop-Job -Job $job -ErrorAction SilentlyContinue
    }
    else {
        foreach ($item in @(Receive-Job -Job $job -ErrorAction SilentlyContinue)) {
            if (($item -is [string]) -and $item.StartsWith('::')) {
                $line = $item.Substring(2)
                Write-Info ("       " + $line)
                [void]$status.Add($line)
            }
            elseif ($null -ne $item) {
                [void]$results.Add($item)
            }
        }
        $errs = @($job.ChildJobs[0].Error)
        # On PowerShell 7 a failed job leaves .Error empty; the reason is in
        # JobStateInfo.Reason instead. Windows PowerShell 5.1 fills .Error.
        if (-not $errs.Count -and $job.State -eq 'Failed') {
            $reason = $job.ChildJobs[0].JobStateInfo.Reason
            if ($reason) { $errs = @($reason) }
        }
        if ($errs.Count) { $failure = (($errs | ForEach-Object { $_.ToString() }) -join ' / ') }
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

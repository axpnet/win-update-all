function Write-ProgressBar {
    <#
        Single funnel for Write-Progress bars. Draws nothing when the run is
        quiet, when the host cannot show progress (redirected output, for
        example the scheduled task) or when the caller set
        $ProgressPreference = 'SilentlyContinue'. $script:ProgressUi is a
        test override: $null means auto-detect, $true/$false forces the
        decision. Progress records never reach the log file: they are a
        console-only rendering.

        The module keeps $ProgressPreference = 'SilentlyContinue' at script
        scope so cmdlets stay quiet; the local 'Continue' below only re-enables
        Write-Progress for the duration of this call.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Activity,
        [string]$Status = '',
        [Nullable[int]]$PercentComplete,
        [string]$CurrentOperation = '',
        [int]$Id = 1,
        [int]$ParentId = 0,
        [switch]$Completed
    )
    if ($script:Quiet) { return }
    $enabled = $script:ProgressUi
    if ($null -eq $enabled) {
        $enabled = $true
        try { if ([Console]::IsOutputRedirected) { $enabled = $false } } catch { $enabled = $false }
        if ($global:ProgressPreference -eq 'SilentlyContinue') { $enabled = $false }
    }
    if (-not $enabled) { return }
    $ProgressPreference = 'Continue'
    $wp = @{ Activity = $Activity; Id = $Id }
    if ($ParentId -gt 0) { $wp['ParentId'] = $ParentId }
    if ($Status)          { $wp['Status'] = $Status }
    if ($CurrentOperation){ $wp['CurrentOperation'] = $CurrentOperation }
    if ($null -ne $PercentComplete -and $PercentComplete -ge 0) {
        $wp['PercentComplete'] = [math]::Max(0, [math]::Min(100, [int]$PercentComplete))
    }
    if ($Completed) { $wp['Completed'] = $true }
    try { Write-Progress @wp } catch { }

    # PowerShell 7 draws a record only when it arrives at least ~200 ms
    # after the previous one: the last of a quick burst (a phase that ends
    # at once, then the next phase's bar) can stay undrawn until the next
    # record, which in a long silent phase means the bar shows the wrong
    # step for a minute. Remember the last state of every open bar so
    # Sync-ProgressBar can draw it again once the burst is over.
    if ($Completed) {
        [void]$script:ProgressLive.Remove($Id)
        if ($Id -eq $script:ProgressRootId -or $script:ProgressLive.Count -eq 0) {
            $script:ProgressLive.Clear()
            $script:ProgressDirty = $false
        }
    }
    else {
        $script:ProgressLive[$Id] = $wp
        $script:ProgressDirty     = $true
    }
    $script:ProgressLastDraw = [DateTime]::UtcNow
}

function Sync-ProgressBar {
    <#
        Draws the open bars again, parents first, when a record was written
        since the last sync and the last record is at least 250 ms old, so
        PowerShell 7's rate limit has let the redraw through. Cheap and
        idempotent: Invoke-Watched calls it on every poll.
    #>
    [CmdletBinding()]
    param()
    if (-not $script:ProgressDirty -or $script:ProgressLive.Count -eq 0) { return }
    if (([DateTime]::UtcNow - $script:ProgressLastDraw).TotalMilliseconds -lt 250) { return }
    $ProgressPreference = 'Continue'
    foreach ($id in @($script:ProgressLive.Keys | Sort-Object)) {
        $wp = $script:ProgressLive[$id]
        try { Write-Progress @wp } catch { }
    }
    $script:ProgressDirty    = $false
    $script:ProgressLastDraw = [DateTime]::UtcNow
}

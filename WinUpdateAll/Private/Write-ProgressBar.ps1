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
}

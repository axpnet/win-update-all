# WinUpdateAll - script entry point.
#
# This copy ships inside the module folder so the release zip and the
# PowerShell Gallery package contain it; the WinUpdateAll.ps1 at the
# repository root is a thin wrapper for source checkouts.
#
# Runs Invoke-WinUpdateAll and translates the WinUpdateAll.RunResult
# outcome into a process exit code, for use from Task Scheduler, other
# scripts or CI:
#
#   0  everything fine
#   1  something failed
#   2  nothing failed but a reboot is required
#   3  run aborted (no elevation, timeout of a phase, UAC cancelled,
#      or another WinUpdateAll run already in progress)
#
# Example:
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinUpdateAll.ps1 -Auto -Quiet -ReportPath .\run.json
#
# Requires Windows PowerShell 5.1 or PowerShell 7.

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Auto,
    [switch]$CheckOnly,
    [switch]$IncludeFeatureUpdates,
    [switch]$SkipDrivers,
    [switch]$IgnorePendingReboot,
    [switch]$SkipWinget,
    [switch]$SkipStore,
    [switch]$SkipWindowsUpdate,
    [switch]$SkipDefender,
    [switch]$SelfTest,
    [string[]]$Exclude,
    [string[]]$ExcludeKB,
    [string]$ReportPath,
    [switch]$Quiet,
    [switch]$ClearScreen,
    [switch]$SkipUpdateCheck,
    [string]$Language,
    [ValidateSet('auto', 'client', 'text')]
    [string]$WingetBackend
)

$ErrorActionPreference = 'Stop'
$modulePath = Join-Path $PSScriptRoot '..\WinUpdateAll.psd1'
Import-Module -Name $modulePath -Force -ErrorAction Stop

try {
    if ($SelfTest) {
        # Test-WinUpdateAll returns one result per check: exit 0 when no
        # check failed, 1 otherwise.
        $stArgs = @{}
        if ($PSBoundParameters.ContainsKey('Language')) { $stArgs['Language'] = $Language }
        $checks = @(Test-WinUpdateAll @stArgs)
        $failed = @($checks | Where-Object { $_.Result -eq 'fail' })
        exit $(if ($failed.Count -gt 0) { 1 } else { 0 })
    }

    $invokeArgs = @{}
    foreach ($kv in $PSBoundParameters.GetEnumerator()) {
        $invokeArgs[$kv.Key] = $kv.Value
    }
    # Common parameters are not reliably present in $PSBoundParameters;
    # forward the preference state explicitly. $WhatIfPreference is a
    # plain bool when set session-wide, so cast instead of .IsPresent.
    $invokeArgs['WhatIf']  = [System.Management.Automation.SwitchParameter]([bool]$WhatIfPreference)
    # Check the value, not ContainsKey: an upstream wrapper may bind
    # -Confirm:$false, which still shows up in $PSBoundParameters.
    $invokeArgs['Confirm'] = [System.Management.Automation.SwitchParameter]([bool]$PSBoundParameters['Confirm'])

    $result = Invoke-WinUpdateAll @invokeArgs
}
catch {
    Write-Error $_
    exit 1
}

# No result means the run never happened here: it either relaunched
# itself elevated (the child reports its own outcome) or elevation was
# refused/cancelled.
if ($null -eq $result) { exit 3 }

switch ([string]$result.Outcome) {
    'aborted'          { exit 3 }
    'failed'           { exit 1 }
    'reboot-required'  { exit 2 }
    default            { exit 0 }
}

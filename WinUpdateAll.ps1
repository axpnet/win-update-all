# WinUpdateAll - script entry point.
#
# Runs Invoke-WinUpdateAll and translates the WinUpdateAll.RunResult
# outcome into a process exit code, for use from Task Scheduler, other
# scripts or CI:
#
#   0  everything fine
#   1  something failed
#   2  nothing failed but a reboot is required
#   3  run aborted (no elevation, timeout of a phase, UAC cancelled)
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
    [string]$ReportPath,
    [switch]$Quiet,
    [string]$Language,
    [ValidateSet('auto', 'client', 'text')]
    [string]$WingetBackend
)

$ErrorActionPreference = 'Stop'
$modulePath = Join-Path $PSScriptRoot 'WinUpdateAll\WinUpdateAll.psd1'
Import-Module -Name $modulePath -Force -ErrorAction Stop

$invokeArgs = @{}
foreach ($kv in $PSBoundParameters.GetEnumerator()) {
    $invokeArgs[$kv.Key] = $kv.Value
}
# Common parameters (WhatIf/Confirm) are not reliably present in
# $PSBoundParameters; forward the preference state explicitly.
$invokeArgs['WhatIf']  = [System.Management.Automation.SwitchParameter]$WhatIfPreference.IsPresent
$invokeArgs['Confirm'] = [System.Management.Automation.SwitchParameter]$ConfirmPreference.IsPresent

try {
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

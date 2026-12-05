# WinUpdateAll - script entry point (source-checkout wrapper).
#
# The entry point that ships in the release zip and on the PowerShell
# Gallery lives inside the module folder:
#   WinUpdateAll\Scripts\WinUpdateAll.ps1
# This wrapper only forwards the arguments and lets the process exit
# code through, for running straight from a source checkout.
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

$entry = Join-Path $PSScriptRoot 'WinUpdateAll\Scripts\WinUpdateAll.ps1'
if (-not (Test-Path -LiteralPath $entry)) {
    Write-Error "WinUpdateAll entry script not found: $entry"
    exit 1
}

$forward = @{}
foreach ($kv in $PSBoundParameters.GetEnumerator()) {
    $forward[$kv.Key] = $kv.Value
}
# Common parameters are not reliably present in $PSBoundParameters;
# forward the preference state explicitly. $WhatIfPreference is a plain
# bool when set session-wide, so cast instead of .IsPresent.
$forward['WhatIf']  = [System.Management.Automation.SwitchParameter]([bool]$WhatIfPreference)
# Check the value, not ContainsKey: -Confirm:$false still shows up in
# $PSBoundParameters but must not re-enable confirmation downstream.
$forward['Confirm'] = [System.Management.Automation.SwitchParameter]([bool]$PSBoundParameters['Confirm'])

& $entry @forward
# 'exit' inside the called script ends only that script: hand its code on,
# otherwise this process always exits 0.
exit $LASTEXITCODE

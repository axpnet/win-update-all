# WinUpdateAll - updates Windows apps (winget), Microsoft Store apps,
# Windows Update and Microsoft Defender definitions.
#
# The module targets both Windows PowerShell 5.1 (Desktop edition) and
# PowerShell 7 (Core edition). Only Invoke-WinUpdateAll is exported;
# everything else is module-private.

$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'

$script:ModuleRoot   = $PSScriptRoot
$script:Report       = [ordered]@{}
$script:PhaseData    = [ordered]@{}
$script:RebootNeeded = $false
$script:RunFailed    = $false
$script:RunAborted   = $false
$script:UiReport     = 'not evaluated'
$script:LogFile      = $null
$script:Quiet        = $false
$script:QuietBuffer  = New-Object System.Collections.ArrayList
$script:ProgressUi   = $null
$script:ProgressRootId = 0
$script:ProgressLive   = @{}
$script:ProgressDirty  = $false
$script:ProgressLastDraw = [DateTime]::MinValue
$script:SelfTestResults = @()

# Localized strings. en-US is the base culture; it-IT carries the original
# wording. The .Strings.psd1 files are UTF-8 with BOM so Windows PowerShell
# 5.1 reads the accented characters correctly.
$script:Strings = $null
$stringsName  = 'WinUpdateAll.Strings.psd1'
$uiName       = [System.Globalization.CultureInfo]::CurrentUICulture.Name

# The culture resolver is needed before the Private files are loaded, so
# it is dot-sourced here; the Private sweep below re-defines it harmlessly.
. (Join-Path $PSScriptRoot 'Private\Resolve-WinUpdateAllCulture.ps1')

$cultureName = Resolve-WinUpdateAllCultureTable -Name $uiName
if ($cultureName) {
    $script:Strings = Import-LocalizedData -BaseDirectory $PSScriptRoot `
                                           -FileName $stringsName `
                                           -UICulture $cultureName
}
if (-not $script:Strings) {
    throw 'WinUpdateAll: localized string table not found.'
}
$script:CultureName = $cultureName

Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -File |
    Sort-Object -Property Name |
    ForEach-Object { . $_.FullName }

Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -File |
    Sort-Object -Property Name |
    ForEach-Object { . $_.FullName }

Export-ModuleMember -Function @(
    'Invoke-WinUpdateAll',
    'Get-WinUpdateAllConfig',
    'Set-WinUpdateAllConfig',
    'Get-WinUpdateAllStatus',
    'Test-WinUpdateAll',
    'Register-WinUpdateAllTask',
    'Unregister-WinUpdateAllTask',
    'New-WinUpdateAllShortcut',
    'Get-WinUpdateAllHistory',
    'Reset-WinUpdateAllUpdateCache'
)

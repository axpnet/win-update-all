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
$script:RebootNeeded = $false
$script:UiReport     = 'not evaluated'
$script:LogFile      = $null

# Localized strings. en-US is the base culture; it-IT carries the original
# wording. The .Strings.psd1 files are UTF-8 with BOM so Windows PowerShell
# 5.1 reads the accented characters correctly.
$script:Strings = $null
$stringsName  = 'WinUpdateAll.Strings.psd1'
$uiName       = [System.Globalization.CultureInfo]::CurrentUICulture.Name
$cultureName  = $null
foreach ($candidate in @($uiName, ($uiName -split '-')[0], 'en-US') | Select-Object -Unique) {
    if ($candidate -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot "$candidate\$stringsName"))) {
        $cultureName = $candidate
        break
    }
}
if ($cultureName) {
    $script:Strings = Import-LocalizedData -BaseDirectory $PSScriptRoot `
                                           -FileName $stringsName `
                                           -UICulture $cultureName
}
if (-not $script:Strings) {
    throw 'WinUpdateAll: localized string table not found.'
}

Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -File |
    Sort-Object -Property Name |
    ForEach-Object { . $_.FullName }

. (Join-Path $PSScriptRoot 'Public\Invoke-WinUpdateAll.ps1')

Export-ModuleMember -Function 'Invoke-WinUpdateAll'

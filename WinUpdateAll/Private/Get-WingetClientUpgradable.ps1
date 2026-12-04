function Get-WingetClientUpgradable {
    <#
        Structured winget scan through the Microsoft.WinGet.Client
        PowerShell module: Get-WinGetPackage returns objects instead of a
        localized fixed-width table, so no text parsing is needed.

        Returns $null when the module is not installed; the caller then
        falls back to the text parser. A failure inside the module
        propagates so the caller can fall back the same way.

        Rows use the same shape as ConvertFrom-WingetTable:
        Name, Id, From (installed), To (latest available), Source.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [string]$Source = 'winget'
    )
    $mod = Get-Module -ListAvailable -Name 'Microsoft.WinGet.Client' `
             -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $mod) { return $null }
    Import-Module -Name 'Microsoft.WinGet.Client' -Force -ErrorAction Stop

    $cmdArgs = @{ AcceptSourceAgreements = $true }
    if ($Source) { $cmdArgs['Source'] = $Source }
    $pkgs = @(Get-WinGetPackage @cmdArgs -ErrorAction Stop)

    $rows = @()
    foreach ($p in $pkgs) {
        if (-not $p.IsUpdateAvailable) { continue }
        $src = [string]$p.Source
        if ($Source -and $src -ne $Source) { continue }
        $to = $null
        if ($p.PSObject.Properties['AvailableVersions'] -and $p.AvailableVersions) {
            # The module's own formatter shows AvailableVersions[0] as
            # the available version.
            $to = [string]@($p.AvailableVersions)[0]
        }
        $from = [string]$(if ($p.PSObject.Properties['InstalledVersion']) {
            $p.InstalledVersion
        } else { $p.Version })
        $rows += [pscustomobject]@{
            Name   = [string]$p.Name
            Id     = [string]$p.Id
            From   = $from
            To     = $to
            Source = $src
        }
    }
    return [pscustomobject]@{ Rows = $rows }
}

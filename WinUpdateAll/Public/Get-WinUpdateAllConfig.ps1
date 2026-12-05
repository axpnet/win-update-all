function Get-WinUpdateAllConfig {
    <#
    .SYNOPSIS
        Shows the WinUpdateAll configuration: defaults merged with
        %APPDATA%\WinUpdateAll\config.json.

    .DESCRIPTION
        Returns an object with every supported key. Explicit parameters on
        Invoke-WinUpdateAll always override the file; this command only
        reads it. Unknown keys in the file are an error, not silently
        ignored.

    .PARAMETER Language
        UI culture override (for example 'it-IT', 'de-DE'). Falls back to
        en-US when unknown.

    .EXAMPLE
        Get-WinUpdateAllConfig
        Shows the effective configuration.

    .EXAMPLE
        Get-WinUpdateAllConfig -Language de-DE
        Same, with the German UI strings.
    #>
    [CmdletBinding()]
    param(
        [string]$Language
    )
    Set-WinUpdateAllCulture -Culture $Language
    $path = Get-WinUpdateAllConfigPath
    Write-Info ($script:Strings['Config.PathFmt'] -f $path)
    $cfg = Read-WinUpdateAllConfig -Path $path
    $fromFile = ($null -ne $cfg)
    if (-not $cfg) {
        $cfg = [ordered]@{
            exclude               = @()
            excludeKB             = @()
            skipDrivers           = $false
            includeFeatureUpdates = $false
            skipStore             = $false
            skipDefender          = $false
            logRetention          = 15
            language              = $null
            wingetBackend         = 'auto'
            checkForUpdate        = $true
            powershell            = '5.1'
        }
    }
    return [pscustomobject]@{
        Path                   = $path
        FromFile               = $fromFile
        Exclude                = @($cfg['exclude'])
        ExcludeKB              = @($cfg['excludeKB'])
        SkipDrivers            = [bool]$cfg['skipDrivers']
        IncludeFeatureUpdates  = [bool]$cfg['includeFeatureUpdates']
        SkipStore              = [bool]$cfg['skipStore']
        SkipDefender           = [bool]$cfg['skipDefender']
        LogRetention           = [int]$cfg['logRetention']
        Language               = $cfg['language']
        WingetBackend          = $cfg['wingetBackend']
        CheckForUpdate         = [bool]$cfg['checkForUpdate']
        PowerShell             = $cfg['powershell']
    }
}

function Get-WinUpdateAllConfigPath {
    <#
        Optional JSON configuration file. Missing file means defaults; a
        malformed file is an error the caller decides how to surface.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    return (Join-Path $env:APPDATA 'WinUpdateAll\config.json')
}

function Get-WinUpdateAllConfigKey {
    <#
        The only keys config.json may contain. Anything else is refused with
        a clear message instead of being silently ignored.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    return @('exclude', 'excludeKB', 'skipDrivers', 'includeFeatureUpdates', 'skipStore',
             'skipDefender', 'logRetention', 'language', 'wingetBackend',
             'checkForUpdate', 'powershell')
}

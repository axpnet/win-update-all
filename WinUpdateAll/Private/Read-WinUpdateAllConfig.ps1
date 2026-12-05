function Read-WinUpdateAllConfig {
    <#
        Reads config.json and returns an ordered dictionary with every known
        key populated (file values over defaults). Returns $null when the
        file does not exist. Throws on invalid JSON or unknown keys; the
        message is already localized.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param(
        [string]$Path = (Get-WinUpdateAllConfigPath)
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $raw = $null
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        throw ($script:Strings['Config.InvalidJsonFmt'] -f $_.Exception.Message)
    }
    if ($null -eq $raw) { $raw = [pscustomobject]@{} }
    $allowed = @(Get-WinUpdateAllConfigKey)
    $result  = [ordered]@{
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
    $props = @($raw.PSObject.Properties | ForEach-Object { $_.Name })
    $unknown = @($props | Where-Object { $allowed -notcontains $_ })
    if ($unknown.Count) {
        throw ($script:Strings['Config.UnknownKeysFmt'] -f ($unknown -join ', '), ($allowed -join ', '))
    }
    foreach ($k in $allowed) {
        $prop = $raw.PSObject.Properties[$k]
        if ($null -ne $prop -and $null -ne $prop.Value) {
            $result[$k] = $prop.Value
        }
    }
    if ($result['exclude'] -isnot [array]) { $result['exclude'] = @($result['exclude']) }
    if ($result['excludeKB'] -isnot [array]) { $result['excludeKB'] = @($result['excludeKB']) }
    return $result
}

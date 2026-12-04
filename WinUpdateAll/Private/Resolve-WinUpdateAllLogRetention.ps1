function Resolve-WinUpdateAllLogRetention {
    <#
        Normalizes the logRetention config value. JSON integers come back as
        Int64 on PowerShell 7 and Int32 on Windows PowerShell 5.1, so any
        integral value >= 1 is accepted. Anything else warns (localized)
        and falls back to 15.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [AllowNull()]$Value
    )
    $retention = 15
    $valid     = $false
    if ($Value -is [byte] -or $Value -is [int16] -or
        $Value -is [int] -or $Value -is [long]) {
        if ($Value -ge 1 -and $Value -le [int]::MaxValue) {
            $retention = [int]$Value
            $valid     = $true
        }
    }
    elseif (($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) -and
            $Value -ge 1 -and $Value -le [int]::MaxValue -and
            $Value -eq [math]::Floor([double]$Value)) {
        $retention = [int]$Value
        $valid     = $true
    }
    if (-not $valid -and $null -ne $Value) {
        Write-Warn ($script:Strings['Config.InvalidLogRetentionFmt'] -f $Value)
    }
    return $retention
}

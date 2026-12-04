function ConvertTo-WinUpdateAllLocalTime {
    <#
        Normalizes the timestamp shapes found in WinUpdateAll JSON reports to
        a local [datetime]:

          - ISO 8601 strings written by the current module ('o' format)
          - "\/Date(<ms>)\/" strings written by Windows PowerShell 5.1
            ConvertTo-Json (ms since the Unix epoch, UTC)
          - { value, DisplayHint, DateTime } objects seen in the wild
          - native [datetime]/[datetimeoffset] values

        Returns $null when the value cannot be read as a time.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object]$Value
    )
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) {
        # ToLocalTime would treat an Unspecified value as UTC; a bare
        # [datetime] is already local wall time.
        if ($Value.Kind -eq [DateTimeKind]::Utc) { return $Value.ToLocalTime() }
        return $Value
    }
    if ($Value -is [datetimeoffset]) { return $Value.LocalDateTime }
    if ($Value -is [string]) {
        $s = $Value.Trim()
        $m = [regex]::Match($s, '/Date\((-?\d+)')
        if ($m.Success) {
            return [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$m.Groups[1].Value).LocalDateTime
        }
        try {
            return [datetimeoffset]::Parse($s, [Globalization.CultureInfo]::InvariantCulture).LocalDateTime
        }
        catch { }
        try {
            $d = [datetime]::Parse($s, [Globalization.CultureInfo]::InvariantCulture)
            if ($d.Kind -eq [DateTimeKind]::Utc) { return $d.ToLocalTime() }
            return $d
        }
        catch { }
        return $null
    }
    if ($Value.PSObject.Properties['DateTime']) {
        return ConvertTo-WinUpdateAllLocalTime -Value $Value.DateTime
    }
    if ($Value.PSObject.Properties['value']) {
        return ConvertTo-WinUpdateAllLocalTime -Value $Value.value
    }
    return $null
}

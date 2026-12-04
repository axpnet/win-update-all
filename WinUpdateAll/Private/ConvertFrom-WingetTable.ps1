function ConvertFrom-WingetTable {
    <#
        Parses the raw text lines of `winget upgrade` output and returns the
        upgradable packages as rows with Name and Id properties.

        winget columns are fixed-width and the headers are localized, so the
        column offsets are taken from the header instead of splitting on
        spaces: names contain spaces, and some versions do too
        (for example "< 4.8.1.610").

        A line counts as a row when the Id column holds a non-empty value
        without spaces and text remains after that column. The check cannot
        rely on the last column: with --source the Source column is not
        printed, and the last one becomes the version, which may contain
        spaces. Lines that are blank, made only of spinner/separator
        characters (-, \, |, /) or too short are dropped, which also removes
        the table footer.
    #>
    [CmdletBinding()]
    [OutputType([psobject[]])]
    param(
        # AllowEmptyString: real winget output contains blank lines
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines
    )
    $sep = -1
    for ($i = 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -match '^\s*-{20,}\s*$') { $sep = $i; break }
    }
    if ($sep -lt 1) { return @() }

    $hdr   = $Lines[$sep - 1]
    $cols  = @([regex]::Matches($hdr, '\S+'))
    $idCol = @($cols | Where-Object { $_.Value -eq 'Id' } | Select-Object -First 1)
    if (-not $idCol.Count) { return @() }
    $idCol = $idCol[0]

    $idStart = $idCol.Index
    $idPos   = [array]::IndexOf($cols, $idCol)
    $next    = @($cols | Where-Object { $_.Index -gt $idStart } | Select-Object -First 1)
    $idEnd   = if ($next.Count) { $next[0].Index } else { $hdr.Length }

    # Columns after Id are Version, Available and (optionally) Source, in this
    # order on every winget version; only the headers are localized. From/To
    # are taken positionally so the parser does not depend on header names.
    $tailCols = @($cols | Select-Object -Skip ($idPos + 1))

    $rows = @()
    for ($i = $sep + 1; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line -match '^\s*[-\\|/\s]+$') { continue }
        if ($line.Length -le $idEnd) { continue }
        $len = [Math]::Min($idEnd - $idStart, $line.Length - $idStart)
        $id  = $line.Substring($idStart, $len).Trim()
        if ($id -eq '' -or $id -match '\s') { continue }
        if ($line.Substring($idEnd).Trim() -eq '') { continue }
        $fields = @()
        for ($j = 0; $j -lt $tailCols.Count; $j++) {
            $fStart = $tailCols[$j].Index
            $fEnd   = if ($j + 1 -lt $tailCols.Count) { $tailCols[$j + 1].Index } else { $line.Length }
            if ($line.Length -le $fStart) { $fields += $null; continue }
            $flen = [Math]::Min($fEnd - $fStart, $line.Length - $fStart)
            $fields += $line.Substring($fStart, $flen).Trim()
        }
        $rows += [pscustomobject]@{
            Name   = $line.Substring(0, $idStart).Trim()
            Id     = $id
            From   = if ($fields.Count -ge 1) { $fields[0] } else { $null }
            To     = if ($fields.Count -ge 2) { $fields[1] } else { $null }
            Source = if ($fields.Count -ge 3) { $fields[2] } else { $null }
        }
    }
    return $rows
}

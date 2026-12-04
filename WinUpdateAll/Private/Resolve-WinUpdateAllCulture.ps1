function Resolve-WinUpdateAllCultureTable {
    <#
        Maps a requested culture name to a shipped string-table folder.
        Order: exact match, the table sharing the same two-letter language
        (de-AT -> de-DE, pt-PT -> pt-BR), then en-US.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Name
    )

    $stringsName = 'WinUpdateAll.Strings.psd1'
    $shipped = @(Get-ChildItem -LiteralPath $script:ModuleRoot -Directory |
                 Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName $stringsName) } |
                 ForEach-Object { $_.Name })

    if ($Name) {
        foreach ($candidate in @($Name, ($Name -split '-')[0]) |
                     Where-Object { $_ } | Select-Object -Unique) {
            if ($shipped -contains $candidate) { return $candidate }
        }
        $lang = ($Name -split '-')[0]
        if ($lang) {
            $match = @($shipped | Where-Object { (($_ -split '-')[0]) -ieq $lang } |
                       Select-Object -First 1)
            if ($match.Count) { return $match[0] }
        }
    }
    if ($shipped -contains 'en-US') { return 'en-US' }
    return $null
}

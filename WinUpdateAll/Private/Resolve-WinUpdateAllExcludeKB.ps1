function Resolve-WinUpdateAllExcludeKB {
    <#
        Normalizes -ExcludeKB values to the upper-case 'KB<digits>' form the
        Windows Update search produces. Accepts 'KB5034441', 'kb5034441'
        and '5034441'; anything else throws a localized error so a typo
        cannot silently exclude nothing.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowNull()][AllowEmptyCollection()][string[]]$Value
    )
    $result = @()
    foreach ($v in @($Value)) {
        if ($null -eq $v) { continue }
        $m = [regex]::Match($v.Trim(), '^(?:KB)?(\d+)$', 'IgnoreCase')
        if (-not $m.Success) {
            throw ($script:Strings['Wu.ExcludeKBInvalidFmt'] -f $v)
        }
        $result += ('KB' + $m.Groups[1].Value)
    }
    return $result
}

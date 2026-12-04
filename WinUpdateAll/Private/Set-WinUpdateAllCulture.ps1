function Set-WinUpdateAllCulture {
    <#
        Overrides $script:Strings for the current run. Accepts a full culture
        name ('de-DE'), a neutral one ('de') or a related culture ('de-AT'):
        Resolve-WinUpdateAllCultureTable picks the closest shipped table and
        unknown values fall back to en-US with a notice instead of breaking
        the run.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Culture
    )
    if (-not $Culture) { return }
    $stringsFile = 'WinUpdateAll.Strings.psd1'
    $used = Resolve-WinUpdateAllCultureTable -Name $Culture
    if (-not $used) { return }
    if ($used -ne $Culture) {
        Write-Info ($script:Strings['Language.FallbackFmt'] -f $Culture, $used)
    }
    $loaded = $null
    try {
        $loaded = Import-LocalizedData -BaseDirectory $script:ModuleRoot `
                                   -FileName $stringsFile `
                                   -UICulture $used
    }
    catch { }
    if ($loaded) {
        $script:Strings     = $loaded
        $script:CultureName = $used
    }
}

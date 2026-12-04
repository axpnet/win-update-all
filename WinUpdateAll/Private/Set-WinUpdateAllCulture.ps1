function Set-WinUpdateAllCulture {
    <#
        Overrides $script:Strings for the current run. Accepts a full culture
        name ('de-DE'), a neutral one ('de') or anything else: unknown values
        fall back to en-US with a notice instead of breaking the run.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Culture
    )
    if (-not $Culture) { return }
    $stringsFile = 'WinUpdateAll.Strings.psd1'
    $candidates  = @($Culture, ($Culture -split '-')[0], 'en-US') |
                   Where-Object { $_ } | Select-Object -Unique
    $loaded = $null
    $used   = $null
    foreach ($c in $candidates) {
        $dir = Join-Path $script:ModuleRoot $c
        if (Test-Path -LiteralPath (Join-Path $dir $stringsFile)) {
            try {
                $loaded = Import-LocalizedData -BaseDirectory $script:ModuleRoot `
                                           -FileName $stringsFile `
                                           -UICulture $c
                $used = $c
                break
            }
            catch { }
        }
    }
    if ($loaded) {
        if ($used -ne $Culture -and $Culture -ne 'en-US') {
            Write-Info ($script:Strings['Language.FallbackFmt'] -f $Culture)
        }
        $script:Strings    = $loaded
        $script:CultureName = $used
    }
}

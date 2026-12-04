function Test-WingetTechMismatch {
    <#
        winget prints a localized sentence when it refuses to overwrite a
        package because the new version uses a different installation
        technology. The phrases below are winget's own output (not module
        strings), matched case-insensitively against the '::' status lines
        collected by Invoke-Watched.

        NEVER suggest 'winget upgrade --uninstall-previous' for this case:
        measured in the field, winget refuses it with the same error
        (-1978335090). The only way through is uninstall, then install.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()][AllowEmptyCollection()][string[]]$Status
    )
    $phrases = @(
        'different install technology',          # en-US
        'tecnologia di installazione',           # it-IT
        'unterschiedliche Installationstechnologie', # de-DE
        "technologie d'installation"             # fr-FR
    )
    foreach ($line in @($Status)) {
        if (-not $line) { continue }
        foreach ($p in $phrases) {
            if ($line.IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                return $true
            }
        }
    }
    return $false
}

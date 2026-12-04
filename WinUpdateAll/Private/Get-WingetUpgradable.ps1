function Get-WingetUpgradable {
    <#
        Returns .Lines (raw output, for display) and .Rows (Name/Id per
        upgradable package) parsed by ConvertFrom-WingetTable.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param([string]$Source = 'winget')
    $cmdArgs = @('upgrade', '--include-unknown', '--accept-source-agreements', '--disable-interactivity')
    if ($Source) { $cmdArgs += @('--source', $Source) }
    $out = @(& winget.exe @cmdArgs 2>&1 | Out-String -Stream)

    $rows = @(ConvertFrom-WingetTable -Lines $out)
    return [pscustomobject]@{ Lines = $out; Rows = $rows }
}

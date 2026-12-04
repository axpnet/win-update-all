function Get-WingetTextUpgradable {
    <#
        winget.exe text backend: runs `winget upgrade` and parses the
        fixed-width table with ConvertFrom-WingetTable. Returns .Lines
        (raw output, for display) and .Rows (parsed packages).
    ##>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [string]$Source = 'winget'
    )
    $cmdArgs = @('upgrade', '--include-unknown', '--accept-source-agreements', '--disable-interactivity')
    if ($Source) { $cmdArgs += @('--source', $Source) }
    $out = @(& winget.exe @cmdArgs 2>&1 | Out-String -Stream)

    $rows = @(ConvertFrom-WingetTable -Lines $out)
    return [pscustomobject]@{ Lines = $out; Rows = $rows }
}

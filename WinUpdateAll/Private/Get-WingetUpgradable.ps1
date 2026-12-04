function Get-WingetUpgradable {
    <#
        Returns .Lines (raw output, for display) and .Rows (Name/Id/From/To
        per upgradable package) parsed by ConvertFrom-WingetTable.
        -Exclude removes packages by exact Id before they reach the caller.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [string]$Source = 'winget',
        [string[]]$Exclude = @()
    )
    $cmdArgs = @('upgrade', '--include-unknown', '--accept-source-agreements', '--disable-interactivity')
    if ($Source) { $cmdArgs += @('--source', $Source) }
    $out = @(& winget.exe @cmdArgs 2>&1 | Out-String -Stream)

    $rows = @(ConvertFrom-WingetTable -Lines $out)
    if ($Exclude.Count) {
        $rows = @($rows | Where-Object { $Exclude -notcontains $_.Id })
    }
    return [pscustomobject]@{ Lines = $out; Rows = $rows }
}

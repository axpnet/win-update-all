function Get-WinUpdateAllImportPath {
    <#
        Path handed to 'Import-Module -Name' by the desktop shortcut and the
        scheduled task. A Gallery install lives in a version folder
        (<...>\Modules\WinUpdateAll\<version>) that Update-Module removes:
        importing the version-less parent folder makes PowerShell load the
        highest installed version, on both powershell.exe 5.1 and pwsh.
        A plain name is not enough because 5.1 does not search the PowerShell
        7 module folder, so a path is always kept. For a clone or an
        unzipped release (no version leaf) the .psd1 path is used as before.
    #>
    $leaf   = Split-Path -Leaf $script:ModuleRoot
    $parent = Split-Path -Parent $script:ModuleRoot
    $isVersion = $false
    try { $null = [version]$leaf; $isVersion = $true } catch { }
    if ($isVersion -and (Split-Path -Leaf $parent) -eq 'WinUpdateAll') {
        return $parent
    }
    return (Join-Path $script:ModuleRoot 'WinUpdateAll.psd1')
}

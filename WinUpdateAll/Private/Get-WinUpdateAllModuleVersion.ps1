function Get-WinUpdateAllModuleVersion {
    <#
        Running module version as a string, $null when it cannot be read.
        Used for the run result and the status object.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $m = Get-Module -Name 'WinUpdateAll' -ErrorAction SilentlyContinue
    if ($m -and $m.Version) { return $m.Version.ToString() }
    try {
        $mf = Test-ModuleManifest -Path (Join-Path $script:ModuleRoot 'WinUpdateAll.psd1') `
                                   -ErrorAction Stop
        if ($mf.Version) { return $mf.Version.ToString() }
    }
    catch { }
    return $null
}

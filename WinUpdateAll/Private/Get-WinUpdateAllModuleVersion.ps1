function Get-WinUpdateAllModuleVersion {
    <#
        Running module version as a string, $null when it cannot be read.
        Used for the run result and the status object.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    # The module this function belongs to, not Get-Module by name: with two
    # versions loaded in one session that returns both.
    $m = $ExecutionContext.SessionState.Module
    if ($m -and $m.Version -and $m.Version -ne [version]'0.0') { return $m.Version.ToString() }
    try {
        $mf = Test-ModuleManifest -Path (Join-Path $script:ModuleRoot 'WinUpdateAll.psd1') `
                                   -ErrorAction Stop
        if ($mf.Version) { return $mf.Version.ToString() }
    }
    catch { }
    return $null
}

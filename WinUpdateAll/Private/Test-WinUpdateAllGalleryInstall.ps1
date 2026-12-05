function Test-WinUpdateAllGalleryInstall {
    <#
        True when the module was installed from the PowerShell Gallery:
        Gallery installs carry PSGetModuleInfo.xml next to the manifest.
        A clone or an unzipped release does not, and the update notice
        points to the GitHub releases page instead of Update-Module.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    return (Test-Path -LiteralPath (Join-Path $script:ModuleRoot 'PSGetModuleInfo.xml'))
}

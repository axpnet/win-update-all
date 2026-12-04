function New-WuUpdateInstaller {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    <#
        Returns the Microsoft.Update IUpdateInstaller COM object. Kept as a
        separate seam so tests can substitute a fake installer; the real
        object only exists on Windows with the update agent present.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param()
    $s = New-Object -ComObject Microsoft.Update.Session
    return $s.CreateUpdateInstaller()
}

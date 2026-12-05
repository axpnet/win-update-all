function Get-WinUpdateAllRawUi {
    <#
        The host's RawUI, behind a function so tests can hand
        Initialize-WinUpdateAllUi a fake console.
    #>
    [CmdletBinding()]
    param()
    return $Host.UI.RawUI
}

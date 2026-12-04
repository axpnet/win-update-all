function Test-WinUpdateAllElevated {
    <#
        True when the current process token belongs to an administrator.
        Used by the scheduled-task cmdlets, which need elevation for
        RunLevel Highest tasks.
    #>
    [CmdletBinding()]
    param()
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

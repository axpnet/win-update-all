function Resolve-WinUpdateAllPath {
    <#
        Turns a possibly relative PowerShell path into an absolute one
        against the caller's current location ($PWD), not the process
        working directory. Returns the input unchanged when it cannot be
        resolved, so the caller's own error handling still applies.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path
    )
    if (-not $Path) { return $Path }
    try {
        return $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    }
    catch {
        return $Path
    }
}

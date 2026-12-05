function Unlock-WinUpdateAllMutex {
    <#
        Unlocks and disposes a mutex taken by Enter-WinUpdateAllMutex.
        Safe on $null and on a mutex that was never acquired by this
        thread: ReleaseMutex errors are swallowed on purpose, the goal is
        only that the named mutex ends up free.
    #>
    [CmdletBinding()]
    param(
        [System.Threading.Mutex]$Mutex
    )
    if ($null -eq $Mutex) { return }
    try { $Mutex.ReleaseMutex() } catch { }
    try { $Mutex.Dispose() } catch { }
}

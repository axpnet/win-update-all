function Enter-WinUpdateAllMutex {
    <#
        Tries to take the named mutex Global\WinUpdateAll.Run without
        waiting. Returns the Mutex when acquired, $null when another
        process holds it. An abandoned mutex counts as acquired: the
        previous owner died while holding it, so nobody is really running.

        The mutex is named so the guard works across processes: the
        scheduled task runs in a different process than an interactive
        session, where a script variable would be invisible.
    #>
    [CmdletBinding()]
    [OutputType([System.Threading.Mutex])]
    param()
    $mutex = New-Object System.Threading.Mutex($false, 'Global\WinUpdateAll.Run')
    $acquired = $false
    try {
        $acquired = $mutex.WaitOne(0)
    }
    catch [System.Threading.AbandonedMutexException] {
        $acquired = $true
    }
    catch {
        $mutex.Dispose()
        return $null
    }
    if (-not $acquired) {
        $mutex.Dispose()
        return $null
    }
    return $mutex
}

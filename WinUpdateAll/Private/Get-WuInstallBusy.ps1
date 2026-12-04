function Get-WuInstallBusy {
    <#
        Tri-state "is a Windows Update install running" signal based on
        IUpdateInstaller.IsBusy, the same property Invoke-WuPhase checks
        before installing.

        Returns $true or $false when the COM API answers, $null when it
        cannot be queried: callers must treat $null as "unknown", never
        guess. TiWorker/TrustedInstaller processes are NOT a valid signal
        here: they stay alive while idle, so their presence does not mean
        an install is in progress.
    #>
    [CmdletBinding()]
    [OutputType([Nullable[bool]])]
    param()
    try {
        $installer = New-WuUpdateInstaller -ErrorAction Stop
        return [bool]$installer.IsBusy
    }
    catch {
        return $null
    }
}

function Get-PendingRebootState {
    <#
        Two levels, and the distinction matters.

        Blocking: updates already applied that the reboot must complete.
        Only these may stop Windows Update, because reinstalling on top of
        them fails (0x8024200B) or stalls for a long time without finishing.

        Advisory: PendingFileRenameOperations. It is almost always the
        leftover of normal installers (Config.Msi\*.rbf, Temp\DEL*.tmp) and
        has nothing to do with Windows Update. Measured in the field: 102
        entries on a machine with the WU and CBS keys absent; present right
        after the reboot that had just completed a feature upgrade. Blocking
        Windows Update on this signal would skip it on perfectly healthy
        machines, possibly forever.

        Note on the COM API: with 4 updates in "reboot pending" the
        IUpdateInstaller.RebootRequiredBeforeInstallation property stayed
        False. It is not a reliable detector; these keys are.

        The registry paths are parameters so tests can point them at throwaway
        keys (for example under HKCU) instead of the real HKLM locations.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [string]$RebootRequiredPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired',
        [string]$RebootPendingPath  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
        [string]$SessionManagerPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager',
        [string]$PendingRenameValue = 'PendingFileRenameOperations'
    )
    $blocking = @()
    if (Test-Path -LiteralPath $RebootRequiredPath) {
        $blocking += $script:Strings['Reboot.Reason.Wu']
    }
    if (Test-Path -LiteralPath $RebootPendingPath) {
        $blocking += $script:Strings['Reboot.Reason.Cbs']
    }
    $advisory = @()
    $pfro = Get-ItemProperty -LiteralPath $SessionManagerPath `
                             -Name $PendingRenameValue -ErrorAction SilentlyContinue
    if ($pfro -and $pfro.$PendingRenameValue) {
        $n = @($pfro.$PendingRenameValue | Where-Object { $_ }).Count
        if ($n -gt 0) {
            $advisory += ($script:Strings['Reboot.AdvisoryFmt'] -f $n)
        }
    }
    return [pscustomobject]@{ Blocking = $blocking; Advisory = $advisory }
}

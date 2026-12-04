function Invoke-StorePhase {
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$SkipStore
    )
    Write-Section $script:Strings['Section.Store']
    if ($SkipStore) {
        Write-Warn $script:Strings['Store.Skipped']
        $script:Report[$script:Strings['Report.Store']] = $script:Strings['Report.Skipped']
        return
    }
    if ($CheckOnly) {
        Write-Warn $script:Strings['Store.CheckOnly']
        Write-Step $script:Strings['Store.CheckOnlyHint']
        $script:Report[$script:Strings['Report.Store']] = $script:Strings['Report.CheckOnlySkipped']
        return
    }

    # The MDM bridge requires elevation (without it, it answers "Access
    # denied") and can hang when the AppX deployment is busy: job with a
    # 5-minute cap.
    $run = Invoke-Watched -Label 'Store scan' -LimitMinutes 5 -Work {
        $mdm = Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' `
                               -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop
        $null = Invoke-CimMethod -InputObject $mdm -MethodName UpdateScanMethod -ErrorAction Stop
        'ok'
    }
    if ($run.TimedOut) {
        Write-Warn $script:Strings['Store.Timeout']
        $script:Report[$script:Strings['Report.Store']] = $script:Strings['Store.TimeoutReport']
    }
    elseif ($run.Error) {
        Write-Warn ($script:Strings['Store.FailedFmt'] -f $run.Error)
        $script:Report[$script:Strings['Report.Store']] = $script:Strings['Store.FailedReport']
    }
    else {
        Write-Ok $script:Strings['Store.Started']
        $script:Report[$script:Strings['Report.Store']] = $script:Strings['Store.StartedReport']
    }
}

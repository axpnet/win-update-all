function Invoke-DefenderPhase {
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$SkipDefender
    )
    Write-Section $script:Strings['Section.Defender']
    if ($SkipDefender) {
        Write-Warn $script:Strings['Defender.Skipped']
        $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Report.Skipped']
        return
    }
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        # explicit format: the console culture does not always match the
        # Windows culture and the date came out in US format
        $when = if ($mp.AntivirusSignatureLastUpdated) {
            $mp.AntivirusSignatureLastUpdated.ToLocalTime().ToString('dd/MM/yyyy HH:mm')
        }
        else { $script:Strings['Defender.DateUnknown'] }
        Write-Step ($script:Strings['Defender.StatusFmt'] -f $mp.AntivirusSignatureVersion, $when)
        if ($CheckOnly) {
            Write-Warn $script:Strings['Defender.CheckOnly']
            $script:Report[$script:Strings['Report.Defender']] =
                $script:Strings['Defender.ReportCheckOnlyFmt'] -f $mp.AntivirusSignatureVersion
        }
        else {
            # Update-MpSignature can wait for a long time without printing
            # anything.
            $run = Invoke-Watched -Label 'Defender definitions' -LimitMinutes 15 -Work {
                Update-MpSignature -ErrorAction Stop
                [string](Get-MpComputerStatus).AntivirusSignatureVersion
            }
            if ($run.TimedOut) {
                Write-Warn $script:Strings['Defender.Timeout']
                $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Defender.TimeoutReport']
            }
            elseif ($run.Error) {
                Write-Warn ($script:Strings['Defender.FailedFmt'] -f $run.Error)
                $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Defender.FailedReport']
            }
            else {
                # Section 3 may have already installed the definition via WU:
                # in that case Update-MpSignature changes nothing, and saying
                # "updated" would suggest work that did not happen.
                $ver = @($run.Output | Where-Object { $_ })[-1]
                if ($ver -eq $mp.AntivirusSignatureVersion) {
                    Write-Ok ($script:Strings['Defender.AlreadyFmt'] -f $ver)
                    $script:Report[$script:Strings['Report.Defender']] =
                        $script:Strings['Defender.ReportAlreadyFmt'] -f $ver
                }
                else {
                    Write-Ok ($script:Strings['Defender.UpdatedFmt'] -f $mp.AntivirusSignatureVersion, $ver)
                    $script:Report[$script:Strings['Report.Defender']] = "$ver"
                }
            }
        }
    }
    catch {
        Write-Warn ($script:Strings['Defender.UnavailableFmt'] -f $_.Exception.Message)
        $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Report.Skipped']
    }
}

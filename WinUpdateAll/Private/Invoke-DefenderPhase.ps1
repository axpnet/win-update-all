function Invoke-DefenderPhase {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSupportsShouldProcess', '')]
    [CmdletBinding()]
    param(
        [switch]$CheckOnly,
        [switch]$SkipDefender,
        [switch]$WhatIf
    )
    Write-Section $script:Strings['Section.Defender']
    $before = $null
    if ($SkipDefender) {
        Write-Warn $script:Strings['Defender.Skipped']
        $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Report.Skipped']
        $script:PhaseData['Defender'] = [pscustomobject]@{ Status = 'skipped'; Before = $null; After = $null }
        return
    }
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $before = [string]$mp.AntivirusSignatureVersion
        # explicit format: the console culture does not always match the
        # Windows culture and the date came out in US format
        $when = if ($mp.AntivirusSignatureLastUpdated) {
            $mp.AntivirusSignatureLastUpdated.ToLocalTime().ToString('dd/MM/yyyy HH:mm')
        }
        else { $script:Strings['Defender.DateUnknown'] }
        Write-Step ($script:Strings['Defender.StatusFmt'] -f $mp.AntivirusSignatureVersion, $when)
        if ($WhatIf -and -not $CheckOnly) {
            Write-Warn $script:Strings['Defender.WhatIf']
            $script:Report[$script:Strings['Report.Defender']] =
                $script:Strings['Defender.ReportWhatIfFmt'] -f $mp.AntivirusSignatureVersion
            $script:PhaseData['Defender'] = [pscustomobject]@{
                Status = 'what-if'; Before = $before; After = $before }
            return
        }
        if ($CheckOnly) {
            Write-Warn $script:Strings['Defender.CheckOnly']
            $script:Report[$script:Strings['Report.Defender']] =
                $script:Strings['Defender.ReportCheckOnlyFmt'] -f $mp.AntivirusSignatureVersion
            $script:PhaseData['Defender'] = [pscustomobject]@{
                Status = 'check-only'; Before = $before; After = $before }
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
                $script:PhaseData['Defender'] = [pscustomobject]@{
                    Status = 'timeout'; Before = $before; After = $null }
                $script:RunAborted = $true
            }
            elseif ($run.Error) {
                Write-Warn ($script:Strings['Defender.FailedFmt'] -f $run.Error)
                $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Defender.FailedReport']
                $script:PhaseData['Defender'] = [pscustomobject]@{
                    Status = 'failed'; Before = $before; After = $null; Error = [string]$run.Error }
                $script:RunFailed = $true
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
                    $script:PhaseData['Defender'] = [pscustomobject]@{
                        Status = 'already-up-to-date'; Before = $before; After = $ver }
                }
                else {
                    Write-Ok ($script:Strings['Defender.UpdatedFmt'] -f $mp.AntivirusSignatureVersion, $ver)
                    $script:Report[$script:Strings['Report.Defender']] = "$ver"
                    $script:PhaseData['Defender'] = [pscustomobject]@{
                        Status = 'updated'; Before = $before; After = $ver }
                }
            }
        }
    }
    catch {
        Write-Warn ($script:Strings['Defender.UnavailableFmt'] -f $_.Exception.Message)
        $script:Report[$script:Strings['Report.Defender']] = $script:Strings['Report.Skipped']
        $script:PhaseData['Defender'] = [pscustomobject]@{
            Status = 'unavailable'; Before = $before; After = $null; Error = $_.Exception.Message }
    }
}

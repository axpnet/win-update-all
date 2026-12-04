function Invoke-WinUpdateAll {
    <#
    .SYNOPSIS
        Updates Windows apps (winget), Microsoft Store apps, Windows Update
        and Microsoft Defender definitions.

    .DESCRIPTION
        Runs the four update phases in order, each in a watched job with a
        time limit and a heartbeat, so no phase can hang silently:

          1. Apps and programs            winget
          2. Microsoft Store apps         MDM/WinRT scan
          3. Windows Update               native COM API (Microsoft.Update.Session)
          4. Microsoft Defender           antivirus definitions

        If updates are already installed and waiting for the reboot, Windows
        Update is skipped: reinstalling on top of a pending reboot is the
        fastest way to get 0x8024200B and long fruitless waits. Only the
        RebootRequired and RebootPending keys block; PendingFileRenameOperations
        is almost always installer leftover and counts as a warning, not a
        block. The Windows version upgrade (for example "Windows 11, version
        26H2") is handled separately and is not installed unless asked: it
        takes tens of minutes and was invisible in the first version. The
        outcome is per single update, not one for the whole batch. Everything
        is also written to a log file.

        Without administrator privileges the command relaunches itself with
        UAC, except with -CheckOnly and -SelfTest.

    .PARAMETER Auto
        Installs everything without asking for confirmation.

    .PARAMETER CheckOnly
        Only checks; installs nothing.

    .PARAMETER IncludeFeatureUpdates
        Also installs the Windows version upgrade (feature update).

    .PARAMETER SkipDrivers
        Leaves drivers alone.

    .PARAMETER IgnorePendingReboot
        Forces Windows Update even with a pending reboot.

    .PARAMETER SkipWinget
        Skips the winget phase.

    .PARAMETER SkipStore
        Skips the Microsoft Store phase.

    .PARAMETER SkipWindowsUpdate
        Skips the Windows Update phase.

    .PARAMETER SkipDefender
        Skips the Microsoft Defender phase.

    .PARAMETER SelfTest
        Runs self-diagnostics; does not touch any update and does not require
        elevation.

    .EXAMPLE
        Invoke-WinUpdateAll
        Checks for updates and asks for confirmation before installing.

    .EXAMPLE
        Invoke-WinUpdateAll -Auto
        Updates everything automatically, no prompts.

    .EXAMPLE
        Invoke-WinUpdateAll -CheckOnly -Auto
        Reports what would be updated without installing anything.

    .EXAMPLE
        Invoke-WinUpdateAll -Auto -IncludeFeatureUpdates
        Also installs the Windows version upgrade (takes tens of minutes).

    .EXAMPLE
        Invoke-WinUpdateAll -SelfTest
        Runs the built-in diagnostics (console, job heartbeat, time limit,
        job output encoding). Does not touch updates.
    #>
    [CmdletBinding()]
    param(
        [switch]$Auto,
        [switch]$CheckOnly,
        [switch]$IncludeFeatureUpdates,
        [switch]$SkipDrivers,
        [switch]$IgnorePendingReboot,
        [switch]$SkipWinget,
        [switch]$SkipStore,
        [switch]$SkipWindowsUpdate,
        [switch]$SkipDefender,
        [switch]$SelfTest
    )

    Initialize-WinUpdateAllUi

    # ------------------------------------------------------------- elevation ---
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin  = (New-Object Security.Principal.WindowsPrincipal($identity)).IsInRole(
                    [Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdmin -and -not $CheckOnly -and -not $SelfTest) {
        $null = Invoke-WinUpdateAllSelfElevate -BoundParameters $PSBoundParameters
        return
    }

    # ------------------------------------------------------------------- log ---
    $script:LogDir = Join-Path $env:LOCALAPPDATA 'WinUpdateAll'
    if (-not (Test-Path -LiteralPath $script:LogDir)) {
        $null = New-Item -ItemType Directory -Path $script:LogDir -Force
    }
    $script:LogFile = Join-Path $script:LogDir ('WinUpdateAll_{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try { $null = Start-Transcript -Path $script:LogFile -Force }
    catch { $script:LogFile = $script:Strings['Ui.TranscriptMissing'] }
    Get-ChildItem -LiteralPath $script:LogDir -Filter 'WinUpdateAll_*.log' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -Skip 15 |
        Remove-Item -Force -ErrorAction SilentlyContinue

    $script:Report       = [ordered]@{}
    $script:RebootNeeded = $false

    # ------------------------------------------------------------- self test ---
    if ($SelfTest) {
        Invoke-WinUpdateAllSelfTest
        Write-Host ''
        Write-Host ($script:Strings['Ui.LogLine'] -f $script:LogFile) -ForegroundColor DarkGray
        Write-Host ''
        try { Stop-Transcript | Out-Null } catch { }
        if (-not $Auto) { $null = Read-Host $script:Strings['Ui.PressEnter'] }
        return
    }

    # In pwsh 7 Clear-Host moves the cursor through RawUI and with redirected
    # output raises "Invalid handle": it did not happen in 5.1
    try { Clear-Host } catch { }
    Write-Host ''
    Write-Host "  $($script:Strings['Ui.Banner'])" -ForegroundColor White
    Write-Host "  $env:COMPUTERNAME - $(Get-Date -Format 'dddd d MMMM yyyy, HH:mm')" -ForegroundColor DarkGray
    Write-Host "  $($script:Strings['Ui.LogLine'] -f $script:LogFile)" -ForegroundColor DarkGray
    if ($CheckOnly) { Write-Host "  $($script:Strings['Ui.ModeCheckOnly'])" -ForegroundColor Yellow }
    if ($Auto)      { Write-Host "  $($script:Strings['Ui.ModeAuto'])" -ForegroundColor Yellow }

    # ------------------------------------------------- pending reboot check ---
    $rebootState = Get-PendingRebootState
    $pending     = @($rebootState.Blocking)
    if ($pending.Count) {
        $script:RebootNeeded = $true
        Write-Host ''
        Write-Warn ($script:Strings['Reboot.Blocking.Warn'] -f ($pending -join ', '))
        Write-Host "       $($script:Strings['Reboot.Blocking.Hint1'])" -ForegroundColor DarkGray
        Write-Host "       $($script:Strings['Reboot.Blocking.Hint2'])" -ForegroundColor DarkGray
    }
    elseif (@($rebootState.Advisory).Count) {
        Write-Host ''
        Write-Step ($script:Strings['Reboot.Advisory'] -f (@($rebootState.Advisory) -join ', '))
        Write-Host "       $($script:Strings['Reboot.Advisory.Hint'])" -ForegroundColor DarkGray
    }

    Invoke-WingetPhase       -CheckOnly:$CheckOnly -Auto:$Auto -SkipWinget:$SkipWinget
    Invoke-StorePhase        -CheckOnly:$CheckOnly -SkipStore:$SkipStore
    Invoke-WuPhase           -CheckOnly:$CheckOnly -Auto:$Auto -SkipWindowsUpdate:$SkipWindowsUpdate `
                              -SkipDrivers:$SkipDrivers -IncludeFeatureUpdates:$IncludeFeatureUpdates `
                              -IgnorePendingReboot:$IgnorePendingReboot -PendingReboot:($pending.Count -gt 0)
    Invoke-DefenderPhase     -CheckOnly:$CheckOnly -SkipDefender:$SkipDefender

    # ============================================================== RIEPILOGO ===
    $rebootEnd = Get-PendingRebootState
    if (-not $script:RebootNeeded -and @($rebootEnd.Blocking).Count) { $script:RebootNeeded = $true }

    Write-Section $script:Strings['Section.Summary']
    foreach ($k in $script:Report.Keys) {
        Write-Host ("  {0,-18} {1}" -f $k, $script:Report[$k]) -ForegroundColor White
    }
    Write-Host ''
    Write-Host "  $($script:Strings['Ui.LogLine'] -f $script:LogFile)" -ForegroundColor DarkGray
    Write-Host ''
    if ($script:RebootNeeded) {
        Write-Host "  $($script:Strings['Summary.RebootNeeded'])" -ForegroundColor Yellow
        if (-not $CheckOnly -and -not $Auto) {
            if (Confirm-Action -Question $script:Strings['Summary.RebootConfirm'] -DefaultNo `
                               -CheckOnly:$CheckOnly -Auto:$Auto) {
                Write-Warn $script:Strings['Summary.RebootIn30']
                try { Stop-Transcript | Out-Null } catch { }
                shutdown /r /t 30 /c $script:Strings['Summary.RebootReason']
                return
            }
        }
    }
    elseif (@($rebootEnd.Advisory).Count) {
        Write-Host ("  $($script:Strings['Summary.AdvisoryFmt'] -f (@($rebootEnd.Advisory) -join ', '))") -ForegroundColor DarkGray
    }
    else {
        Write-Host "  $($script:Strings['Summary.NoReboot'])" -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host ("  $($script:Strings['Summary.FinishedFmt'] -f (Get-Date -Format 'HH:mm:ss'))") -ForegroundColor DarkGray
    Write-Host ''

    try { Stop-Transcript | Out-Null } catch { }
    if (-not $Auto) { $null = Read-Host $script:Strings['Ui.PressEnter'] }
}

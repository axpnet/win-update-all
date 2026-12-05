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
        UAC, except with -CheckOnly, -WhatIf and -SelfTest. Only one run
        at a time: a second concurrent run, for example the scheduled task
        while an interactive session is open, is refused (outcome
        'aborted', exit code 3 through WinUpdateAll.ps1).

        The command returns one WinUpdateAll.RunResult object on the
        pipeline: start/end time, machine, PowerShell version, per-phase
        status, per-package and per-update outcomes, Defender signature
        before/after, reboot state and the log path. Console output is
        unchanged; the object is for scripts and reports.

        An optional JSON config file lives at
        %APPDATA%\WinUpdateAll\config.json; explicit parameters always win
        over the file. See Get-WinUpdateAllConfig and Set-WinUpdateAllConfig.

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
        elevation. Same as Test-WinUpdateAll.

    .PARAMETER Exclude
        Winget package Ids to leave alone (exact match). Also settable via
        the "exclude" config key; the parameter wins when both are present.

    .PARAMETER ExcludeKB
        Windows Update KB numbers to leave alone: 'KB5034441',
        'kb5034441' and '5034441' are all accepted. Also settable via the
        "excludeKB" config key; the parameter wins when both are present.
        The exclusion applies to WinUpdateAll runs only: Windows Update
        keeps offering the update and its own state is not touched (the
        update is not hidden with IUpdate.IsHidden).

    .PARAMETER ReportPath
        Writes the run result to this file: .json for machine-readable
        output, .html for a single self-contained printable page. Any
        other extension is refused before the run starts. Relative paths
        resolve against the current location.

    .PARAMETER Quiet
        Only the summary stays on the console; every other line is written
        to the log file instead.

    .PARAMETER ClearScreen
        Clears the console before the run starts. The desktop shortcut
        passes it; without it the command leaves the screen as it is, so
        output already in the terminal stays visible.

    .PARAMETER Language
        UI culture override (for example 'it-IT', 'de-DE'). Unknown values
        fall back to en-US. Also settable via the "language" config key.

    .PARAMETER WingetBackend
        How the winget scan lists upgradable packages: 'auto' (default)
        uses the structured Microsoft.WinGet.Client module when installed
        and falls back to parsing winget's text output; 'client' and
        'text' force one side but still fall back rather than fail. The
        actual install always goes through winget.exe. Also settable via
        the "wingetBackend" config key.

    .PARAMETER SkipUpdateCheck
        Skips the once-a-day PowerShell Gallery check that prints a
        notice when a newer WinUpdateAll exists. Also settable via the
        "checkForUpdate" config key; this switch wins over the file.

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
        Invoke-WinUpdateAll -WhatIf -Auto
        Lists what would be installed; changes nothing and needs no admin.

    .EXAMPLE
        Invoke-WinUpdateAll -Auto -IncludeFeatureUpdates
        Also installs the Windows version upgrade (takes tens of minutes).

    .EXAMPLE
        Invoke-WinUpdateAll -Auto -Exclude 'Git.Git','7zip.7zip' -ReportPath .\run.html
        Skips two packages and writes an HTML report.

    .EXAMPLE
        Invoke-WinUpdateAll -Auto -ExcludeKB 'KB5034441','5030001'
        Skips two Windows updates by KB number.

    .EXAMPLE
        Invoke-WinUpdateAll -SelfTest
        Runs the built-in diagnostics (console, job heartbeat, time limit,
        job output encoding). Does not touch updates.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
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
        [switch]$SelfTest,
        [string[]]$Exclude,
        [string[]]$ExcludeKB,
        [string]$ReportPath,
        [switch]$Quiet,
        [string]$Language,
        [ValidateSet('auto', 'client', 'text')]
        [string]$WingetBackend,
        [switch]$SkipUpdateCheck,
        [switch]$ClearScreen
    )

    # ------------------------------------------------------------- config ---
    # Read before anything prints: the language key decides the UI culture.
    $cfg       = $null
    $cfgErr    = $null
    try   { $cfg = Read-WinUpdateAllConfig }
    catch { $cfgErr = $_.Exception.Message }

    $effLanguage = if ($PSBoundParameters.ContainsKey('Language')) { $Language } else { $null }
    if (-not $effLanguage -and $cfg) { $effLanguage = $cfg['language'] }
    Set-WinUpdateAllCulture -Culture $effLanguage

    Initialize-WinUpdateAllUi -ResizeConsole:$ClearScreen
    if ($cfgErr) { Write-Warn $cfgErr }

    # ReportPath is validated before anything runs: an unknown extension
    # used to write nothing and still print "Report written". Relative
    # paths resolve against the caller's $PWD, not the process cwd.
    $effReportPath = $null
    if ($ReportPath) {
        $reportExt = [IO.Path]::GetExtension($ReportPath)
        if ($reportExt -notin @('.json', '.html')) {
            $badExt = if ($reportExt) { $reportExt } else { $ReportPath }
            throw ($script:Strings['Report.BadExtensionFmt'] -f $badExt)
        }
        $effReportPath = Resolve-WinUpdateAllPath -Path $ReportPath
    }

    # Effective values: an explicitly bound parameter always beats config.
    $effExclude    = if ($PSBoundParameters.ContainsKey('Exclude')) { @($Exclude) }
                     elseif ($cfg) { @($cfg['exclude']) } else { @() }
    $effExcludeKB  = if ($PSBoundParameters.ContainsKey('ExcludeKB')) {
                         @(Resolve-WinUpdateAllExcludeKB -Value $ExcludeKB) }
                     elseif ($cfg) {
                         @(Resolve-WinUpdateAllExcludeKB -Value @($cfg['excludeKB'])) }
                     else { @() }
    $effSkipDrivers = if ($PSBoundParameters.ContainsKey('SkipDrivers')) { [bool]$SkipDrivers }
                      elseif ($cfg) { [bool]$cfg['skipDrivers'] } else { $false }
    $effFeature    = if ($PSBoundParameters.ContainsKey('IncludeFeatureUpdates')) { [bool]$IncludeFeatureUpdates }
                     elseif ($cfg) { [bool]$cfg['includeFeatureUpdates'] } else { $false }
    $effSkipStore  = if ($PSBoundParameters.ContainsKey('SkipStore')) { [bool]$SkipStore }
                     elseif ($cfg) { [bool]$cfg['skipStore'] } else { $false }
    $effSkipDef    = if ($PSBoundParameters.ContainsKey('SkipDefender')) { [bool]$SkipDefender }
                     elseif ($cfg) { [bool]$cfg['skipDefender'] } else { $false }
    $effWingetBackend = if ($PSBoundParameters.ContainsKey('WingetBackend')) { $WingetBackend }
                        elseif ($cfg -and $cfg['wingetBackend']) { [string]$cfg['wingetBackend'] }
                        else { 'auto' }
    if ($effWingetBackend -notin @('auto', 'client', 'text')) {
        Write-Warn ($script:Strings['Config.InvalidWingetBackendFmt'] -f $effWingetBackend)
        $effWingetBackend = 'auto'
    }
    $effCheckUpdate = if ($PSBoundParameters.ContainsKey('SkipUpdateCheck')) { -not [bool]$SkipUpdateCheck }
                       elseif ($cfg) { [bool]$cfg['checkForUpdate'] } else { $true }
    $cfgRetention  = if ($cfg) { $cfg['logRetention'] } else { $null }
    $retention     = Resolve-WinUpdateAllLogRetention -Value $cfgRetention
    # $WhatIfPreference is a plain bool when set session-wide ($true), not a
    # SwitchParameter: .IsPresent would read $null and the run would go ahead
    # for real. Cast to bool so both forms count.
    $whatIf        = [bool]$WhatIfPreference

    # ------------------------------------------------------------- elevation ---
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin  = (New-Object Security.Principal.WindowsPrincipal($identity)).IsInRole(
                    [Security.Principal.WindowsBuiltInRole]::Administrator)

    # WhatIf is read-only like CheckOnly: no point in a UAC prompt for a dry run.
    if (-not $isAdmin -and -not $CheckOnly -and -not $SelfTest -and -not $whatIf) {
        $null = Invoke-WinUpdateAllSelfElevate -BoundParameters $PSBoundParameters
        return
    }

    # ------------------------------------------------------------------- log ---
    $script:LogDir = Join-Path $env:LOCALAPPDATA 'WinUpdateAll'
    if (-not (Test-Path -LiteralPath $script:LogDir)) {
        # The log folder is WinUpdateAll's own state, not a change -WhatIf
        # previews: create it anyway, or a first -WhatIf run has no log.
        $null = New-Item -ItemType Directory -Path $script:LogDir -Force -WhatIf:$false
    }
    $script:LogFile = Join-Path $script:LogDir ('WinUpdateAll_{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try { $null = Start-Transcript -Path $script:LogFile -Force }
    catch { $script:LogFile = $script:Strings['Ui.TranscriptMissing'] }
    Get-ChildItem -LiteralPath $script:LogDir -Filter 'WinUpdateAll_*.log' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -Skip $retention |
        Remove-Item -Force -ErrorAction SilentlyContinue

    $script:Report       = [ordered]@{}
    $script:PhaseData    = [ordered]@{}
    $script:RebootNeeded = $false
    $script:RunFailed    = $false
    $script:RunAborted   = $false
    $script:Quiet        = [bool]$Quiet
    $script:QuietBuffer  = New-Object System.Collections.ArrayList

    # ------------------------------------------------------------- self test ---
    if ($SelfTest) {
        Invoke-WinUpdateAllSelfTest
        Write-Info ''
        Write-Info ($script:Strings['Ui.LogLine'] -f $script:LogFile)
        Write-Info ''
        try { Stop-Transcript | Out-Null } catch { }
        if (-not $Auto) { $null = Read-Host $script:Strings['Ui.PressEnter'] }
        return
    }

    $startTime = Get-Date

    # Only on request (the desktop shortcut asks for it): run from a terminal
    # the command must not wipe what the user had on screen. In pwsh 7
    # Clear-Host moves the cursor through RawUI and with redirected output
    # raises "Invalid handle": it did not happen in 5.1.
    if ($ClearScreen) { try { Clear-Host } catch { } }
    Write-Info ''
    Write-Info "  $($script:Strings['Ui.Banner'])" -Color White
    Write-Info "  $env:COMPUTERNAME - $(Get-Date -Format 'dddd d MMMM yyyy, HH:mm')"
    Write-Info "  $($script:Strings['Ui.LogLine'] -f $script:LogFile)"
    if ($CheckOnly) { Write-Info "  $($script:Strings['Ui.ModeCheckOnly'])" -Color Yellow }
    if ($whatIf)    { Write-Info "  $($script:Strings['Ui.ModeWhatIf'])" -Color Yellow }
    if ($Auto)      { Write-Info "  $($script:Strings['Ui.ModeAuto'])" -Color Yellow }
    if ($Quiet)     { Write-Info "  $($script:Strings['Ui.ModeQuiet'])" }

    # ------------------------------------------------- pending reboot check ---
    $rebootState = Get-PendingRebootState
    $pending     = @($rebootState.Blocking)
    if ($pending.Count) {
        $script:RebootNeeded = $true
        Write-Warn ($script:Strings['Reboot.Blocking.Warn'] -f ($pending -join ', '))
        Write-Info "       $($script:Strings['Reboot.Blocking.Hint1'])"
        Write-Info "       $($script:Strings['Reboot.Blocking.Hint2'])"
    }
    elseif (@($rebootState.Advisory).Count) {
        Write-Step ($script:Strings['Reboot.Advisory'] -f (@($rebootState.Advisory) -join ', '))
        Write-Info "       $($script:Strings['Reboot.Advisory.Hint'])"
    }

    # The named mutex is the "one run at a time" guard: it also sees a run
    # started by the scheduled task, which lives in another process where
    # a script variable would be invisible. It is taken after the UAC
    # relaunch decision, so the non-elevated parent never holds it while
    # the elevated child runs, and released in finally whatever happens.
    # A refused run ends 'aborted', which the script entry point maps to
    # exit code 3.
    $runMutex = Enter-WinUpdateAllMutex
    if (-not $runMutex) {
        Write-Err $script:Strings['Ui.RunBusy']
        $script:RunAborted = $true
    }
    else {
        # Overall progress bar: one root activity "WinUpdateAll", status
        # "Phase n of 4: <name>", percent = phases completed. Each phase's
        # own bars hang under it through $script:ProgressRootId. Completed
        # in finally so error and abort paths close it too. Write-ProgressBar
        # itself decides whether anything is drawn at all.
        $script:ProgressRootId = 1
        try {
            Write-ProgressBar -Activity $script:Strings['Progress.Activity'] -Id $script:ProgressRootId `
                -Status ($script:Strings['Progress.PhaseFmt'] -f 1, 4, $script:Strings['Report.AppWinget']) `
                -PercentComplete 0
            Invoke-WingetPhase       -CheckOnly:$CheckOnly -Auto:$Auto -SkipWinget:$SkipWinget `
                                      -WhatIf:$whatIf -Exclude $effExclude -WingetBackend $effWingetBackend
            Write-ProgressBar -Activity $script:Strings['Progress.Activity'] -Id $script:ProgressRootId `
                -Status ($script:Strings['Progress.PhaseFmt'] -f 2, 4, $script:Strings['Report.Store']) `
                -PercentComplete 25
            Invoke-StorePhase        -CheckOnly:$CheckOnly -SkipStore:$effSkipStore -WhatIf:$whatIf
            Write-ProgressBar -Activity $script:Strings['Progress.Activity'] -Id $script:ProgressRootId `
                -Status ($script:Strings['Progress.PhaseFmt'] -f 3, 4, $script:Strings['Report.Wu']) `
                -PercentComplete 50
            Invoke-WuPhase           -CheckOnly:$CheckOnly -Auto:$Auto -SkipWindowsUpdate:$SkipWindowsUpdate `
                                      -SkipDrivers:$effSkipDrivers -IncludeFeatureUpdates:$effFeature `
                                      -IgnorePendingReboot:$IgnorePendingReboot -WhatIf:$whatIf `
                                      -ExcludeKB $effExcludeKB `
                                      -PendingReboot:($pending.Count -gt 0)
            Write-ProgressBar -Activity $script:Strings['Progress.Activity'] -Id $script:ProgressRootId `
                -Status ($script:Strings['Progress.PhaseFmt'] -f 4, 4, $script:Strings['Report.Defender']) `
                -PercentComplete 75
            Invoke-DefenderPhase     -CheckOnly:$CheckOnly -SkipDefender:$effSkipDef -WhatIf:$whatIf
        }
        finally {
            Write-ProgressBar -Activity $script:Strings['Progress.Activity'] -Id $script:ProgressRootId `
                -Completed
            $script:ProgressRootId = 0
            Unlock-WinUpdateAllMutex -Mutex $runMutex
        }
    }

    # ------------------------------------- module update notice ---
    # Notify only: the module never updates itself. The Gallery is asked at
    # most once a day (cached), a failed check changes nothing, and the
    # notice is one summary line after the phases.
    $moduleVersion = Get-WinUpdateAllModuleVersion
    $latestModule  = $null
    if ($effCheckUpdate) {
        try { $latestModule = Get-WinUpdateAllLatestVersion } catch { $latestModule = $null }
    }
    if ($latestModule -and $moduleVersion) {
        $newer = $false
        try { $newer = ([version]$latestModule) -gt ([version]$moduleVersion) }
        catch { }
        if ($newer) {
            $action = if (Test-WinUpdateAllGalleryInstall) {
                'Update-Module WinUpdateAll'
            }
            else {
                'https://github.com/axpnet/win-update-all/releases'
            }
            Write-Info ("  " + ($script:Strings['Update.AvailableFmt'] -f $latestModule, $action)) `
                       -Color Yellow -ToConsole
        }
    }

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
        if (-not $CheckOnly -and -not $Auto -and -not $whatIf) {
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

    # --------------------------------------------------------- run result ---
    $outcome = if ($script:RunAborted)     { 'aborted' }
               elseif ($script:RunFailed) { 'failed' }
               elseif ($script:RebootNeeded) { 'reboot-required' }
               else { 'success' }

    $phaseObj = [pscustomobject]@{}
    foreach ($k in $script:Report.Keys) {
        $phaseObj | Add-Member -NotePropertyName $k -NotePropertyValue $script:Report[$k]
    }

    $wingetPkgs = @()
    $wuEntries  = @()
    $defender   = $null
    $wingetBackendUsed = $null
    if ($script:PhaseData['Winget']) {
        if ($script:PhaseData['Winget'].PSObject.Properties['Packages']) {
            $wingetPkgs = @($script:PhaseData['Winget'].Packages)
        }
        if ($script:PhaseData['Winget'].PSObject.Properties['Backend']) {
            $wingetBackendUsed = $script:PhaseData['Winget'].Backend
        }
    }
    if ($script:PhaseData['WindowsUpdate'] -and
        $script:PhaseData['WindowsUpdate'].PSObject.Properties['Entries']) {
        $wuEntries = @($script:PhaseData['WindowsUpdate'].Entries)
    }
    if ($script:PhaseData['Defender']) { $defender = $script:PhaseData['Defender'] }

    # Same ToString as the status PendingReboot: without it Format-List *
    # prints the nested object as @{...; Blocking=System.Object[]; ...}.
    # It is a method, not a property, so the JSON report is unchanged.
    $rebootResult = [pscustomobject]@{
        Required = [bool]$script:RebootNeeded
        Blocking = @($rebootEnd.Blocking)
        Advisory = @($rebootEnd.Advisory)
    }
    $rebootResult | Add-Member -MemberType ScriptMethod -Name ToString -Force -Value {
        'Required=' + $this.Required +
        '; Blocking=' + (@($this.Blocking) -join ', ') +
        '; Advisory=' + (@($this.Advisory) -join ', ')
    }

    # Timestamps are stored as ISO 8601 strings: Windows PowerShell 5.1
    # ConvertTo-Json writes [datetime] in a different shape than PowerShell 7,
    # and Get-WinUpdateAllHistory must read reports written by both.
    $result = [pscustomobject]@{
        Type               = 'WinUpdateAll.RunResult'
        Started            = $startTime.ToString('o')
        Ended              = (Get-Date).ToString('o')
        Machine            = $env:COMPUTERNAME
        PowerShellVersion  = $PSVersionTable.PSVersion.ToString()
        Phases             = $phaseObj
        WingetPackages     = $wingetPkgs
        WingetBackend      = $wingetBackendUsed
        WindowsUpdates     = $wuEntries
        Defender           = $defender
        Reboot             = $rebootResult
        LogPath            = $script:LogFile
        ReportPath         = $effReportPath
        ModuleVersion      = $moduleVersion
        LatestModuleVersion = $latestModule
        Outcome            = $outcome
    }
    $result.PSObject.TypeNames.Insert(0, 'WinUpdateAll.RunResult')

    if ($effReportPath) {
        try {
            Export-WinUpdateAllReport -Result $result -Path $effReportPath
            Write-Info ($script:Strings['Report.WrittenFmt'] -f $effReportPath)
        }
        catch {
            Write-Err ($script:Strings['Wu.ErrorFmt'] -f $_.Exception.Message)
            $script:RunFailed = $true
            $result.Outcome = 'failed'
        }
    }

    try { Stop-Transcript | Out-Null } catch { }

    # -Quiet: everything that was not the summary lands in the log file.
    # The buffer can also hold lines kept off the console on purpose (the
    # winget "nothing found" raw output), so it is flushed whenever non-empty.
    if ($script:QuietBuffer.Count -gt 0 -and
        $script:LogFile -and (Test-Path -LiteralPath $script:LogFile)) {
        try {
            $detail = @()
            if ($script:Quiet) { $detail += $script:Strings['Ui.QuietDetailHeader'] }
            $detail += $script:QuietBuffer.ToArray()
            Add-Content -LiteralPath $script:LogFile -Value $detail -Encoding UTF8
        }
        catch { }
    }

    if (-not $Auto -and -not $whatIf) { $null = Read-Host $script:Strings['Ui.PressEnter'] }
    return $result
}

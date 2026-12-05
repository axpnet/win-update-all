function Register-WinUpdateAllTask {
    <#
    .SYNOPSIS
        Registers a scheduled task that runs Invoke-WinUpdateAll unattended.

    .DESCRIPTION
        Creates a task running
        'Invoke-WinUpdateAll -Auto -Quiet -ReportPath <report>' with the
        highest privileges, only on AC power by default. Feature updates
        are never enabled unless you pass -IncludeFeatureUpdates
        explicitly.

        The task uses -LogonType Interactive: it runs only while you are
        logged on and never stores a password. If the machine reboots or
        nobody is logged on at the scheduled time, the run is skipped.
        Running whether or not someone is logged on would mean registering
        the task as SYSTEM (or with a stored credential); that is a
        deliberate non-default because it widens what unattended code can
        touch.

        Test the registration with -WhatIf first; nothing is created then.

    .PARAMETER TaskName
        Task name (default 'WinUpdateAll').

    .PARAMETER At
        When to run: a one-time date/time, or with -Daily the time of day
        to repeat every day.

    .PARAMETER Daily
        Repeat daily at the time given by -At instead of once.

    .PARAMETER ReportPath
        Where the JSON/HTML report goes. Default:
        %LOCALAPPDATA%\WinUpdateAll\Reports\WinUpdateAll-report.json

    .PARAMETER IncludeFeatureUpdates
        Also install the Windows version upgrade. Off by default on
        purpose: it takes tens of minutes.

    .PARAMETER Force
        Overwrite an existing task with the same name.

    .PARAMETER Language
        UI culture for the task's runs.

    .PARAMETER PowerShell
        Which shell the task starts: '5.1' (default) or '7'
        (pwsh.exe, resolved on PATH or the standard install path). Also
        settable via the "powershell" config key; this parameter wins.
        '7' refuses with an error when pwsh.exe is not installed.

    .EXAMPLE
        Register-WinUpdateAllTask -At '2026-12-07 03:00' -WhatIf
        Shows what would be registered.

    .EXAMPLE
        Register-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -At '03:00' -Daily
        Runs every night at 03:00.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string]$TaskName = 'WinUpdateAll',
        [Parameter(Mandatory)][datetime]$At,
        [switch]$Daily,
        [string]$ReportPath,
        [switch]$IncludeFeatureUpdates,
        [switch]$Force,
        [string]$Language,
        [ValidateSet('5.1', '7')]
        [string]$PowerShell
    )
    Set-WinUpdateAllCulture -Culture $Language

    if (-not $ReportPath) {
        $ReportPath = Join-Path $env:LOCALAPPDATA 'WinUpdateAll\Reports\WinUpdateAll-report.json'
    }

    # The task runs with RunLevel Highest, so registration needs an
    # elevated session. -WhatIf stays usable unelevated.
    if (-not [bool]$WhatIfPreference -and -not (Test-WinUpdateAllElevated)) {
        throw $script:Strings['Task.AdminRequired']
    }

    $importPath = Get-WinUpdateAllImportPath
    if (-not $PowerShell) {
        try { $cfg = Read-WinUpdateAllConfig } catch { $cfg = $null }
        if ($cfg -and $cfg['powershell'] -in @('5.1', '7')) { $PowerShell = $cfg['powershell'] }
    }
    if (-not $PowerShell) { $PowerShell = '5.1' }
    $psExe = Resolve-WinUpdateAllPowerShellExe -PowerShell $PowerShell
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command',
                 "Import-Module -Name '$($importPath -replace "'", "''")'; " +
                 "Invoke-WinUpdateAll -Auto -Quiet -ReportPath '$($ReportPath -replace "'", "''")'" +
                 $(if ($IncludeFeatureUpdates) { ' -IncludeFeatureUpdates' } else { '' }))
    $actionLine = "$psExe " + ($argList -join ' ')

    if (-not $PSCmdlet.ShouldProcess($TaskName, $script:Strings['Task.Action.Register'])) {
        Write-Info ($script:Strings['Task.WhatIfRegisterFmt'] -f $TaskName, $actionLine)
        return
    }

    $action = New-ScheduledTaskAction -Execute $psExe -Argument ($argList -join ' ')

    if ($Daily) {
        $trigger = New-ScheduledTaskTrigger -Daily -At $At.TimeOfDay
    }
    else {
        $trigger = New-ScheduledTaskTrigger -Once -At $At
    }

    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries:$false
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" `
                -LogonType Interactive -RunLevel Highest

    $reportDir = Split-Path -Parent $ReportPath
    if (-not (Test-Path -LiteralPath $reportDir)) {
        $null = New-Item -ItemType Directory -Path $reportDir -Force
    }

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Settings $settings -Principal $principal -Force:$Force -ErrorAction Stop | Out-Null
    Write-Info ($script:Strings['Task.RegisteredFmt'] -f $TaskName, $At)
}

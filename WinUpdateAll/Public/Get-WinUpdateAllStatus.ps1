function Get-WinUpdateAllStatus {
    <#
    .SYNOPSIS
        Read-only snapshot of everything WinUpdateAll cares about.

    .DESCRIPTION
        Collects, without installing or changing anything: pending-reboot
        state (blocking and advisory, with reasons), the Windows Update
        service state and start type, the last successful Windows Update install date,
        the Defender signature version and its age, the winget version,
        free space on the system drive and whether a Windows Update
        install is already running.

        Returns one object; it is also formatted as a table on the console.

    .PARAMETER Language
        UI culture override (for example 'it-IT', 'de-DE'). Falls back to
        en-US when unknown.

    .PARAMETER SkipUpdateCheck
        Skips the once-a-day PowerShell Gallery check behind
        LatestModuleVersion. The "checkForUpdate" config key opts out too.

    .EXAMPLE
        Get-WinUpdateAllStatus
        Shows the current state of the machine.

    .EXAMPLE
        Get-WinUpdateAllStatus | Format-List
        Full property view.
    #>
    [CmdletBinding()]
    param(
        [string]$Language,
        [switch]$SkipUpdateCheck
    )
    Set-WinUpdateAllCulture -Culture $Language

    $reboot = Get-PendingRebootState

    # ToString keeps Format-List * readable: without it the nested object
    # prints as @{Required=...; Blocking=System.Object[]; ...}.
    $pendingReboot = [pscustomobject]@{
        Required = (@($reboot.Blocking).Count -gt 0)
        Blocking = @($reboot.Blocking)
        Advisory = @($reboot.Advisory)
    }
    $pendingReboot | Add-Member -MemberType ScriptMethod -Name ToString -Force -Value {
        'Required=' + $this.Required +
        '; Blocking=' + (@($this.Blocking) -join ', ') +
        '; Advisory=' + (@($this.Advisory) -join ', ')
    }

    $wuService = 'unknown'
    $wuServiceStartType = 'unknown'
    try {
        $svc = Get-Service -Name 'wuauserv' -ErrorAction Stop
        $wuService = [string]$svc.Status
        if ($svc.StartType) { $wuServiceStartType = [string]$svc.StartType }
    }
    catch { }

    $lastWu = $null
    try {
        $s       = New-Object -ComObject Microsoft.Update.Session
        $searcher = $s.CreateUpdateSearcher()
        $count   = [int]$searcher.GetTotalHistoryCount()
        $take    = [Math]::Min(50, $count)
        if ($take -gt 0) {
            # QueryHistory is newest first: index 0 is the most recent entry.
            $hist = $searcher.QueryHistory(0, $take)
            $items = for ($i = 0; $i -lt $hist.Count; $i++) {
                $e = $hist.Item($i)
                [pscustomobject]@{
                    # IUpdateHistoryEntry.Date is UTC with Kind Unspecified:
                    # mark it UTC, then show it in local time.
                    Date       = [datetime]::SpecifyKind([datetime]$e.Date, 'Utc').ToLocalTime()
                    Operation  = [int]$e.Operation
                    ResultCode = [int]$e.ResultCode
                }
            }
            $sel = Select-LastSuccessfulInstall -History @($items)
            if ($sel) { $lastWu = [datetime]$sel.Date }
        }
    }
    catch { }

    $defender = $null
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $ageDays = $null
        if ($mp.AntivirusSignatureLastUpdated) {
            $ageDays = [math]::Round(((Get-Date) - $mp.AntivirusSignatureLastUpdated.ToLocalTime()).TotalDays, 1)
        }
        $defender = [pscustomobject]@{
            SignatureVersion = [string]$mp.AntivirusSignatureVersion
            LastUpdated      = $mp.AntivirusSignatureLastUpdated
            AgeDays          = $ageDays
        }
    }
    catch { }

    $wingetVersion = 'not found'
    try {
        $v = & winget.exe --version 2>$null
        if ($v) { $wingetVersion = ([string]($v | Select-Object -First 1)).Trim() }
    }
    catch { }

    $disk = $null
    try {
        $sys = $env:SystemDrive
        $ld  = Get-CimInstance -ClassName Win32_LogicalDisk `
                 -Filter "DeviceID='$sys'" -ErrorAction Stop | Select-Object -First 1
        if ($ld) {
            $disk = [pscustomobject]@{
                Drive      = $sys
                FreeGB     = [math]::Round($ld.FreeSpace / 1GB, 1)
                SizeGB     = [math]::Round($ld.Size / 1GB, 1)
                FreePct    = [math]::Round(100.0 * $ld.FreeSpace / $ld.Size, 1)
            }
        }
    }
    catch { }

    # A Windows Update install in progress is reported by
    # IUpdateInstaller.IsBusy: $true/$false, or $null when the COM API
    # cannot be queried (unknown, not a guess). The TiWorker /
    # TrustedInstaller processes stay alive while idle, so they are only
    # an advisory signal, never proof of an install.
    $wuRunning = Get-WuInstallBusy
    $servicingActive = $false
    try {
        $procs = @(Get-Process -Name 'TiWorker','TrustedInstaller' -ErrorAction SilentlyContinue)
        $servicingActive = ($procs.Count -gt 0)
    }
    catch { }

    # Same once-a-day Gallery check as Invoke-WinUpdateAll: cached answer,
    # config opt-out, -SkipUpdateCheck wins, failures stay silent.
    $moduleVersion = Get-WinUpdateAllModuleVersion
    $latestModule  = $null
    $checkUpdate   = $true
    try {
        $cfg = Read-WinUpdateAllConfig
        if ($cfg) { $checkUpdate = [bool]$cfg['checkForUpdate'] }
    }
    catch { }
    if ($PSBoundParameters.ContainsKey('SkipUpdateCheck')) {
        $checkUpdate = -not [bool]$SkipUpdateCheck
    }
    if ($checkUpdate) {
        try { $latestModule = Get-WinUpdateAllLatestVersion } catch { $latestModule = $null }
    }

    $result = [pscustomobject]@{
        Type                     = 'WinUpdateAll.Status'
        CheckedAt                = Get-Date
        Machine                  = $env:COMPUTERNAME
        PendingReboot            = $pendingReboot
        WindowsUpdateService     = $wuService
        WindowsUpdateServiceStartType = $wuServiceStartType
        LastSuccessfulWuInstall  = $lastWu
        Defender                 = $defender
        WingetVersion            = $wingetVersion
        SystemDrive              = $disk
        WuInstallRunning         = $wuRunning
        ServicingProcessActive   = $servicingActive
        ModuleVersion            = $moduleVersion
        LatestModuleVersion      = $latestModule
    }
    $result.PSObject.TypeNames.Insert(0, 'WinUpdateAll.Status')
    return $result
}

function Unregister-WinUpdateAllTask {
    <#
    .SYNOPSIS
        Removes a scheduled task created by Register-WinUpdateAllTask.

    .DESCRIPTION
        Deletes the named task. -WhatIf shows what would happen without
        touching Task Scheduler.

    .PARAMETER TaskName
        Task name (default 'WinUpdateAll').

    .EXAMPLE
        Unregister-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string]$TaskName = 'WinUpdateAll'
    )
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) {
        Write-Warn ($script:Strings['Task.NotFoundFmt'] -f $TaskName)
        return
    }
    if (-not $PSCmdlet.ShouldProcess($TaskName, $script:Strings['Task.Action.Unregister'])) {
        Write-Info ($script:Strings['Task.WhatIfUnregisterFmt'] -f $TaskName)
        return
    }
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
    Write-Info ($script:Strings['Task.UnregisteredFmt'] -f $TaskName)
}

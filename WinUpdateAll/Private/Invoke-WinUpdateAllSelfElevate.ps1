function Invoke-WinUpdateAllSelfElevate {
    <#
        Relaunches the module command with UAC elevation, passing every bound
        switch. Returns $true when the elevated process was started; $false
        when the user cancelled the UAC prompt or the launch failed.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$BoundParameters
    )
    Write-Host $script:Strings['Elev.Required'] -ForegroundColor Yellow

    $psd1Path = Join-Path $script:ModuleRoot 'WinUpdateAll.psd1'
    $quoted   = "'" + ($psd1Path -replace "'", "''") + "'"
    $switches = @()
    foreach ($kv in $BoundParameters.GetEnumerator()) {
        if ($kv.Value -is [switch] -and $kv.Value.IsPresent) {
            $switches += ('-{0}' -f $kv.Key)
        }
    }
    $command = 'Import-Module -Name {0}; Invoke-WinUpdateAll {1}' -f $quoted, ($switches -join ' ')

    try {
        Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs `
                      -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass',
                                      '-Command', ('"{0}"' -f $command))
        return $true
    }
    catch {
        Write-Host ($script:Strings['Elev.Failed'] -f $_.Exception.Message) -ForegroundColor Red
        Write-Host $script:Strings['Elev.Cancelled'] -ForegroundColor Red
        Start-Sleep -Seconds 4
        return $false
    }
}

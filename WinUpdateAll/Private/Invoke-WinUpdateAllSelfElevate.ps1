function Invoke-WinUpdateAllSelfElevate {
    <#
        Relaunches the module command with UAC elevation, passing every bound
        parameter: switches as -Name, valued parameters as -Name 'value'
        (single-quoted, inner quotes doubled). Returns $true when the
        elevated process was started; $false when the user cancelled the
        UAC prompt or the launch failed.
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
        $name = [string]$kv.Key
        $val  = $kv.Value
        if ($val -is [switch] -or $val -is [System.Management.Automation.SwitchParameter]) {
            if ($val.IsPresent) { $switches += ('-{0}' -f $name) }
            continue
        }
        if ($null -eq $val -or "$val" -eq '') { continue }
        if ($val -is [array]) {
            # One -Name 'a','b' per parameter: repeating -Name is rejected
            # by the parameter binder ("specified more than once").
            $items = foreach ($item in @($val)) {
                "'" + (([string]$item) -replace "'", "''") + "'"
            }
            $switches += ('-{0} {1}' -f $name, ($items -join ','))
        }
        else {
            $raw = [string]$val
            # The elevated process may start in a different working
            # directory: hand it an absolute path resolved against the
            # caller's $PWD.
            if ($name -eq 'ReportPath') { $raw = Resolve-WinUpdateAllPath -Path $raw }
            $esc = $raw -replace "'", "''"
            $switches += ('-{0} ''{1}''' -f $name, $esc)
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

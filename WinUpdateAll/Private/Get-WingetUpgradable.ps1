function Get-WingetUpgradable {
    <#
        Returns .Lines (raw output, for display), .Rows (Name/Id/From/To
        per upgradable package) and .Backend ('client' or 'text'), the
        winget backend that produced the rows.

        Backend 'auto' (default) prefers the structured
        Microsoft.WinGet.Client module and falls back to parsing
        `winget upgrade` text output when the module is missing or fails;
        'client' and 'text' force one side but still fall back rather than
        fail the scan. -Exclude removes packages by exact Id before they
        reach the caller, whichever backend ran.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Source = 'winget',
        [string[]]$Exclude = @(),
        [ValidateSet('auto', 'client', 'text')]
        [string]$Backend = 'auto'
    )
    $backendUsed = 'text'
    $scan = $null

    if ($Backend -ne 'text') {
        $clientErr = $null
        try {
            $client = Get-WingetClientUpgradable -Source $Source -ErrorAction Stop
        }
        catch {
            $clientErr = $_.Exception.Message
            $client   = $null
        }
        if ($null -ne $client) {
            $scan        = [pscustomobject]@{ Lines = @(); Rows = @($client.Rows) }
            $backendUsed = 'client'
        }
        elseif ($Backend -eq 'client' -or $clientErr) {
            $why = if ($clientErr) { $clientErr } else { $script:Strings['Winget.ClientMissing'] }
            Write-Warn ($script:Strings['Winget.BackendFallbackFmt'] -f $why)
        }
    }

    if ($null -eq $scan) {
        $scan = Get-WingetTextUpgradable -Source $Source
    }

    $rows = @($scan.Rows)
    if ($Exclude.Count) {
        $rows = @($rows | Where-Object { $Exclude -notcontains $_.Id })
    }

    if ($backendUsed -eq 'client') {
        # No raw table exists for the client backend: synthesize one
        # display line per package so the phase output stays readable.
        $lines = @($rows | ForEach-Object {
            $script:Strings['Winget.ClientRowFmt'] -f $_.Name, $_.Id, $_.From, $_.To })
    }
    else {
        $lines = @($scan.Lines)
    }

    return [pscustomobject]@{ Lines = $lines; Rows = $rows; Backend = $backendUsed }
}

function Export-WinUpdateAllReport {
    <#
        Writes the RunResult object as JSON or as a single self-contained
        HTML page, chosen by the file extension. The HTML has inline CSS
        only: no external resources, readable when printed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)][string]$Path
    )
    $ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        $null = New-Item -ItemType Directory -Path $dir -Force
    }
    if ($ext -eq '.json') {
        ($Result | ConvertTo-Json -Depth 8) | Set-Content -LiteralPath $Path -Encoding UTF8
        return
    }
    if ($ext -ne '.html') {
        Write-Err ($script:Strings['Report.BadExtensionFmt'] -f $ext)
        return
    }

    function ConvertTo-HtmlSafe([object]$v) {
        if ($null -eq $v) { return '' }
        return [System.Net.WebUtility]::HtmlEncode([string]$v)
    }
    function Cell($v) { return '<td>' + (ConvertTo-HtmlSafe $v) + '</td>' }
    function Head($vals) { return '      <tr>' + (($vals | ForEach-Object { '<th>' + (ConvertTo-HtmlSafe $_) + '</th>' }) -join '') + '</tr>' }
    function Row($vals) { return '      <tr>' + (($vals | ForEach-Object { Cell $_ }) -join '') + '</tr>' }

    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('<!DOCTYPE html>')
    $null = $sb.AppendLine('<html lang="en"><head><meta charset="utf-8">')
    $null = $sb.AppendLine('<title>WinUpdateAll report</title>')
    $null = $sb.AppendLine('<style>')
    $null = $sb.AppendLine('body{font-family:Segoe UI,Arial,sans-serif;margin:2em;color:#1a1a1a}')
    $null = $sb.AppendLine('h1{font-size:1.4em} h2{font-size:1.1em;margin-top:1.6em;border-bottom:1px solid #ccc}')
    $null = $sb.AppendLine('table{border-collapse:collapse;margin-top:.5em}')
    $null = $sb.AppendLine('th,td{border:1px solid #bbb;padding:.25em .7em;text-align:left;font-size:.9em}')
    $null = $sb.AppendLine('th{background:#eef} .ok{color:#0a7d2c} .ko{color:#b00020} .muted{color:#666}')
    $null = $sb.AppendLine('@media print{body{margin:0}}')
    $null = $sb.AppendLine('</style></head><body>')
    $null = $sb.AppendLine('<h1>WinUpdateAll report</h1>')

    $null = $sb.AppendLine('<h2>Run</h2><table>')
    $null = $sb.AppendLine((Row @('Outcome', $Result.Outcome)))
    $null = $sb.AppendLine((Row @('Started',   $Result.Started)))
    $null = $sb.AppendLine((Row @('Ended',     $Result.Ended)))
    $null = $sb.AppendLine((Row @('Machine',   $Result.Machine)))
    $null = $sb.AppendLine((Row @('PowerShell',$Result.PowerShellVersion)))
    $null = $sb.AppendLine((Row @('Log',       $Result.LogPath)))
    if ($Result.ReportPath) { $null = $sb.AppendLine((Row @('Report', $Result.ReportPath))) }
    $null = $sb.AppendLine('</table>')

    $null = $sb.AppendLine('<h2>Phases</h2><table><tr><th>Phase</th><th>Status</th></tr>')
    foreach ($k in $Result.Phases.PSObject.Properties) {
        $null = $sb.AppendLine((Row @($k.Name, $k.Value)))
    }
    $null = $sb.AppendLine('</table>')

    $pkgs = @($Result.WingetPackages)
    if ($pkgs.Count) {
        $null = $sb.AppendLine('<h2>Winget packages</h2><table>')
        $null = $sb.AppendLine((Head @('Id','Name','From','To','Result')))
        foreach ($p in $pkgs) { $null = $sb.AppendLine((Row @($p.Id,$p.Name,$p.From,$p.To,$p.Result))) }
        $null = $sb.AppendLine('</table>')
    }

    $wu = @($Result.WindowsUpdates)
    if ($wu.Count) {
        $null = $sb.AppendLine('<h2>Windows Update</h2><table>')
        $null = $sb.AppendLine((Head @('Title','KB','Kind','ResultCode','HResult')))
        foreach ($u in $wu) { $null = $sb.AppendLine((Row @($u.Title,$u.KB,$u.Kind,$u.ResultCode,$u.HResult))) }
        $null = $sb.AppendLine('</table>')
    }

    $d = $Result.Defender
    if ($d) {
        $null = $sb.AppendLine('<h2>Defender</h2><table>')
        $null = $sb.AppendLine((Row @('Before',$d.Before)))
        $null = $sb.AppendLine((Row @('After', $d.After)))
        $null = $sb.AppendLine((Row @('Status',$d.Status)))
        $null = $sb.AppendLine('</table>')
    }

    $r = $Result.Reboot
    if ($r) {
        $null = $sb.AppendLine('<h2>Reboot</h2><table>')
        $null = $sb.AppendLine((Row @('Required', $r.Required)))
        foreach ($b in @($r.Blocking)) { $null = $sb.AppendLine((Row @('Blocking', $b))) }
        foreach ($a in @($r.Advisory)) { $null = $sb.AppendLine((Row @('Advisory', $a))) }
        $null = $sb.AppendLine('</table>')
    }

    $null = $sb.AppendLine('</body></html>')
    [IO.File]::WriteAllText($Path, $sb.ToString(), (New-Object Text.UTF8Encoding($false)))
}

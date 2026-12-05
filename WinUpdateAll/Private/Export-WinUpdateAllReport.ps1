function Export-WinUpdateAllReport {
    <#
        Writes the RunResult object as JSON or as a single self-contained
        HTML page, chosen by the file extension. The HTML has inline CSS
        only: no external resources, readable when printed. Labels come
        from the active string table, so the page follows -Language.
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
        # Timestamps must serialize identically under Windows PowerShell 5.1
        # and PowerShell 7: normalize any leftover [datetime] to ISO 8601.
        $out = $Result
        foreach ($name in 'Started', 'Ended') {
            $prop = $out.PSObject.Properties[$name]
            if ($prop -and ($prop.Value -is [datetime] -or $prop.Value -is [datetimeoffset])) {
                $prop.Value = ([datetimeoffset]$prop.Value).ToString('o')
            }
        }
        # WriteAllText with an explicitly BOM-less UTF8Encoding: Set-Content
        # -Encoding UTF8 writes a BOM on Windows PowerShell 5.1 but not on
        # PowerShell 7, and the report bytes must be identical on both.
        $json = [string]($out | ConvertTo-Json -Depth 8)
        [IO.File]::WriteAllText($Path, $json, (New-Object Text.UTF8Encoding($false)))
        return
    }
    if ($ext -ne '.html') {
        throw ($script:Strings['Report.BadExtensionFmt'] -f $ext)
    }

    function S([string]$key) { return [string]$script:Strings[$key] }
    function ConvertTo-HtmlSafe([object]$v) {
        if ($null -eq $v) { return '' }
        return [System.Net.WebUtility]::HtmlEncode([string]$v)
    }
    function Format-ReportTime([object]$v) {
        $t = ConvertTo-WinUpdateAllLocalTime -Value $v
        if ($null -ne $t) { return $t.ToString('yyyy-MM-dd HH:mm:ss') }
        return [string]$v
    }
    function Cell($v) { return '<td>' + (ConvertTo-HtmlSafe $v) + '</td>' }
    function Head($vals) { return '      <tr>' + (($vals | ForEach-Object { '<th>' + (ConvertTo-HtmlSafe $_) + '</th>' }) -join '') + '</tr>' }
    function Row($vals) { return '      <tr>' + (($vals | ForEach-Object { Cell $_ }) -join '') + '</tr>' }

    $lang = if ($script:CultureName) { $script:CultureName } else { 'en' }
    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('<!DOCTYPE html>')
    $null = $sb.AppendLine('<html lang="' + $lang + '"><head><meta charset="utf-8">')
    $null = $sb.AppendLine('<title>' + (ConvertTo-HtmlSafe (S 'Html.Title')) + '</title>')
    $null = $sb.AppendLine('<style>')
    $null = $sb.AppendLine('body{font-family:Segoe UI,Arial,sans-serif;margin:2em;color:#1a1a1a}')
    $null = $sb.AppendLine('h1{font-size:1.4em} h2{font-size:1.1em;margin-top:1.6em;border-bottom:1px solid #ccc}')
    $null = $sb.AppendLine('table{border-collapse:collapse;margin-top:.5em}')
    $null = $sb.AppendLine('th,td{border:1px solid #bbb;padding:.25em .7em;text-align:left;font-size:.9em}')
    $null = $sb.AppendLine('th{background:#eef} .ok{color:#0a7d2c} .ko{color:#b00020} .muted{color:#666}')
    $null = $sb.AppendLine('@media print{body{margin:0}}')
    $null = $sb.AppendLine('</style></head><body>')
    $null = $sb.AppendLine('<h1>' + (ConvertTo-HtmlSafe (S 'Html.Title')) + '</h1>')

    $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.Run')) + '</h2><table>')
    $null = $sb.AppendLine((Row @((S 'Html.Outcome'),     $Result.Outcome)))
    $null = $sb.AppendLine((Row @((S 'Html.Started'),     (Format-ReportTime $Result.Started))))
    $null = $sb.AppendLine((Row @((S 'Html.Ended'),       (Format-ReportTime $Result.Ended))))
    $null = $sb.AppendLine((Row @((S 'Html.Machine'),     $Result.Machine)))
    $null = $sb.AppendLine((Row @((S 'Html.PowerShell'),  $Result.PowerShellVersion)))
    if ($Result.PSObject.Properties['ModuleVersion']) {
        $null = $sb.AppendLine((Row @((S 'Html.ModuleVersion'), $Result.ModuleVersion)))
    }
    if ($Result.PSObject.Properties['LatestModuleVersion'] -and $Result.LatestModuleVersion) {
        $null = $sb.AppendLine((Row @((S 'Html.LatestModuleVersion'), $Result.LatestModuleVersion)))
    }
    $null = $sb.AppendLine((Row @((S 'Html.Log'),         $Result.LogPath)))
    if ($Result.ReportPath) { $null = $sb.AppendLine((Row @((S 'Html.ReportFile'), $Result.ReportPath))) }
    $null = $sb.AppendLine('</table>')

    $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.Phases')) + '</h2><table><tr><th>' +
                           (ConvertTo-HtmlSafe (S 'Html.Phase')) + '</th><th>' +
                           (ConvertTo-HtmlSafe (S 'Html.Status')) + '</th></tr>')
    foreach ($k in $Result.Phases.PSObject.Properties) {
        $null = $sb.AppendLine((Row @($k.Name, $k.Value)))
    }
    $null = $sb.AppendLine('</table>')

    $pkgs = @($Result.WingetPackages)
    if ($pkgs.Count) {
        $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.WingetPackages')) + '</h2><table>')
        $null = $sb.AppendLine((Head @((S 'Html.Id'),(S 'Html.Name'),(S 'Html.From'),(S 'Html.To'),(S 'Html.Result'))))
        foreach ($p in $pkgs) { $null = $sb.AppendLine((Row @($p.Id,$p.Name,$p.From,$p.To,$p.Result))) }
        $null = $sb.AppendLine('</table>')
    }

    $wu = @($Result.WindowsUpdates)
    if ($wu.Count) {
        $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.WindowsUpdate')) + '</h2><table>')
        $null = $sb.AppendLine((Head @((S 'Html.UpdateTitle'),(S 'Html.KB'),(S 'Html.Kind'),(S 'Html.ResultCode'),(S 'Html.HResult'))))
        foreach ($u in $wu) { $null = $sb.AppendLine((Row @($u.Title,$u.KB,$u.Kind,$u.ResultCode,$u.HResult))) }
        $null = $sb.AppendLine('</table>')
    }

    $d = $Result.Defender
    if ($d) {
        $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.Defender')) + '</h2><table>')
        $null = $sb.AppendLine((Row @((S 'Html.Before'),$d.Before)))
        $null = $sb.AppendLine((Row @((S 'Html.After'), $d.After)))
        $null = $sb.AppendLine((Row @((S 'Html.Status'),$d.Status)))
        $null = $sb.AppendLine('</table>')
    }

    $r = $Result.Reboot
    if ($r) {
        $null = $sb.AppendLine('<h2>' + (ConvertTo-HtmlSafe (S 'Html.Reboot')) + '</h2><table>')
        $null = $sb.AppendLine((Row @((S 'Html.Required'), $r.Required)))
        foreach ($b in @($r.Blocking)) { $null = $sb.AppendLine((Row @((S 'Html.Blocking'), $b))) }
        foreach ($a in @($r.Advisory)) { $null = $sb.AppendLine((Row @((S 'Html.Advisory'), $a))) }
        $null = $sb.AppendLine('</table>')
    }

    $null = $sb.AppendLine('</body></html>')
    [IO.File]::WriteAllText($Path, $sb.ToString(), (New-Object Text.UTF8Encoding($false)))
}

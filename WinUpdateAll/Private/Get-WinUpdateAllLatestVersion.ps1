function Get-WinUpdateAllLatestVersion {
    <#
        Latest stable WinUpdateAll version on the PowerShell Gallery, or
        $null when the check cannot produce an answer. The result is cached
        in %LOCALAPPDATA%\WinUpdateAll\update-check.json and the Gallery is
        asked at most once every 24 hours. Every failure (offline, proxy,
        timeout, parse error) is silent except for Write-Verbose, and the
        attempt time is cached too, so an offline machine does not pay the
        timeout on every run.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $cachePath = Join-Path $env:LOCALAPPDATA 'WinUpdateAll\update-check.json'
    $nowUtc    = (Get-Date).ToUniversalTime()

    if (Test-Path -LiteralPath $cachePath) {
        try {
            $cache = Get-Content -LiteralPath $cachePath -Raw -ErrorAction Stop |
                       ConvertFrom-Json -ErrorAction Stop
            # checkedUtc comes back as a string on 5.1 but ConvertFrom-Json
            # on 7 turns ISO dates into [datetime]: handle both, and never
            # trust a re-serialized local-looking string.
            $ageHours = $null
            $cv = $cache.checkedUtc
            if ($cv -is [datetime]) {
                $dt = $cv
                if ($dt.Kind -eq 'Local')     { $dt = $dt.ToUniversalTime() }
                elseif ($dt.Kind -eq 'Unspecified') { $dt = [datetime]::SpecifyKind($dt, 'Utc') }
                $ageHours = ($nowUtc - $dt).TotalHours
            }
            else {
                try {
                    $ageHours = ($nowUtc - ([datetimeoffset]::Parse([string]$cv)).UtcDateTime).TotalHours
                }
                catch { $ageHours = $null }
            }
            if ($null -ne $ageHours -and $ageHours -lt 24) {
                if ($cache.version) { return [string]$cache.version }
                return $null
            }
        }
        catch { }
    }

    $version = $null
    try {
        # Windows PowerShell 5.1 defaults to TLS 1.0/1.1, which the Gallery
        # refuses: add TLS 1.2 without dropping the protocols already set.
        try {
            [Net.ServicePointManager]::SecurityProtocol =
                [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        }
        catch { }
        $response = Invoke-WebRequest `
            -Uri "https://www.powershellgallery.com/api/v2/FindPackagesById()?id='WinUpdateAll'" `
            -TimeoutSec 5 -UseBasicParsing -ErrorAction Stop
        [xml]$feed = [string]$response.Content
        $ns = New-Object Xml.XmlNamespaceManager($feed.NameTable)
        $ns.AddNamespace('a', 'http://www.w3.org/2005/Atom')
        $ns.AddNamespace('m', 'http://schemas.microsoft.com/ado/2007/08/dataservices/metadata')
        $ns.AddNamespace('d', 'http://schemas.microsoft.com/ado/2007/08/dataservices')
        $best = $null
        foreach ($entry in $feed.SelectNodes('//a:entry', $ns)) {
            $vNode = $entry.SelectSingleNode('./m:properties/d:Version', $ns)
            if (-not $vNode) { continue }
            $preNode = $entry.SelectSingleNode('./m:properties/d:IsPrerelease', $ns)
            if ($preNode -and ([string]$preNode.InnerText).Trim().ToLowerInvariant() -eq 'true') { continue }
            $ver = $null
            try { $ver = [version]([string]$vNode.InnerText).Trim() } catch { continue }
            if ($null -eq $best -or $ver -gt $best) {
                $best    = $ver
                $version = ([string]$vNode.InnerText).Trim()
            }
        }
    }
    catch {
        Write-Verbose ("WinUpdateAll update check failed: " + $_.Exception.Message)
    }

    try {
        $dir = Split-Path -Parent $cachePath
        if (-not (Test-Path -LiteralPath $dir)) {
            $null = New-Item -ItemType Directory -Path $dir -Force -WhatIf:$false
        }
        $payload = [ordered]@{ version = $version; checkedUtc = $nowUtc.ToString('o') }
        [IO.File]::WriteAllText($cachePath, ($payload | ConvertTo-Json -Compress),
                                (New-Object Text.UTF8Encoding($false)))
    }
    catch { }

    return $version
}

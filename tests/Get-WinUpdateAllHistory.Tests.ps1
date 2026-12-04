BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
    $script:HistoryDir = Join-Path $env:TEMP 'winupdateall-history-tests'
    $null = New-Item -ItemType Directory -Path $script:HistoryDir -Force

    # Three report shapes that must all parse:
    #  - new:    Started/Ended are ISO 8601 strings (written by the fixed module)
    #  - ps51:   the \/Date(ms)\/ string Windows PowerShell 5.1 used to write
    #  - legacy: the { value, DisplayHint, DateTime } object shape
    $base = @{
        Type = 'WinUpdateAll.RunResult'; Machine = 'X'; PowerShellVersion = '5.1'
        Phases = @{ Winget = 'ok' }; WingetPackages = @(); WindowsUpdates = @()
        Defender = $null
        Reboot = @{ Required = $false; Blocking = @(); Advisory = @() }
        LogPath = 'x.log'; ReportPath = ''; Outcome = 'success'
    }
    $new = $base.Clone(); $new['Started'] = '2026-12-04T15:30:00.0000000+01:00'; $new['Ended'] = '2026-12-04T15:45:00.0000000+01:00'
    $new['Machine'] = 'NEW'; $new['Outcome'] = 'success'
    ($new | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath (Join-Path $script:HistoryDir 'new.json') -Encoding UTF8

    $ps51 = $base.Clone(); $ps51['Started'] = '\/Date(1796394600000)\/'; $ps51['Ended'] = '\/Date(1796395500000)\/'
    $ps51['Machine'] = 'PS51'; $ps51['Outcome'] = 'success'
    ($ps51 | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath (Join-Path $script:HistoryDir 'ps51.json') -Encoding UTF8

    $legacy = $base.Clone()
    $legacy['Started'] = @{ value = '\/Date(1796394600000)\/'; DisplayHint = 2; DateTime = '2026-12-04T15:30:00.0000000+01:00' }
    $legacy['Ended']   = @{ value = '\/Date(1796395500000)\/'; DisplayHint = 2; DateTime = '2026-12-04T15:45:00.0000000+01:00' }
    $legacy['Machine'] = 'LEGACY'; $legacy['Outcome'] = 'failed'
    ($legacy | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath (Join-Path $script:HistoryDir 'legacy.json') -Encoding UTF8
}

AfterAll {
    Remove-Item -LiteralPath $script:HistoryDir -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Get-WinUpdateAllHistory timestamp shapes' {

    It 'parses ISO strings, \/Date()\/ strings and legacy objects' {
        $entries = @(Get-WinUpdateAllHistory -Path $script:HistoryDir -Last 10)
        $entries.Count | Should -Be 3
        $byMachine = @{}
        foreach ($e in $entries) { $byMachine[$e.Machine] = $e }
        $byMachine['NEW'].Time    | Should -BeOfType ([datetime])
        $byMachine['PS51'].Time   | Should -BeOfType ([datetime])
        $byMachine['LEGACY'].Time | Should -BeOfType ([datetime])
        $byMachine['LEGACY'].Outcome | Should -Be 'failed'
        # \/Date(1796394600000)\/ is 2026-12-04T15:30:00Z rendered in local time
        $expected = [DateTimeOffset]::FromUnixTimeMilliseconds(1796394600000).LocalDateTime
        $byMachine['PS51'].Time | Should -Be $expected
        $byMachine['NEW'].Time   | Should -Be ([datetimeoffset]'2026-12-04T15:30:00.0000000+01:00').LocalDateTime
    }
}

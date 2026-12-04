BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
    $script:ReportDir = Join-Path $env:TEMP 'winupdateall-report-tests'
    $null = New-Item -ItemType Directory -Path $script:ReportDir -Force
}

AfterAll {
    Remove-Item -LiteralPath $script:ReportDir -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Export-WinUpdateAllReport' {

    It 'writes Started and Ended as ISO 8601 strings in the JSON report' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:TEMP 'winupdateall-report-tests'
            $result = [pscustomobject]@{
                Type              = 'WinUpdateAll.RunResult'
                Started           = [datetime]'2026-12-04T15:30:00'
                Ended             = [datetime]'2026-12-04T15:45:00'
                Machine           = 'TESTPC'
                PowerShellVersion = '7.0.0'
                Phases            = [pscustomobject]@{ Winget = 'ok' }
                WingetPackages    = @()
                WindowsUpdates    = @()
                Defender          = $null
                Reboot            = [pscustomobject]@{ Required = $false; Blocking = @(); Advisory = @() }
                LogPath           = 'x.log'
                ReportPath        = ''
                Outcome           = 'success'
            }
            $json = Join-Path $dir 'run.json'
            Export-WinUpdateAllReport -Result $result -Path $json
            # Assert on the raw text: ConvertFrom-Json turns ISO strings back
            # into [datetime], hiding what was actually written.
            $raw = Get-Content -LiteralPath $json -Raw
            $raw | Should -Match '"Started"\s*:\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}'
            $raw | Should -Match '"Ended"\s*:\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}'
            $raw | Should -Not -Match '/Date\('
        }
    }

    It 'prints dates as yyyy-MM-dd HH:mm:ss in the HTML report' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:TEMP 'winupdateall-report-tests'
            $result = [pscustomobject]@{
                Type              = 'WinUpdateAll.RunResult'
                Started           = [datetime]'2026-12-04T15:30:00'
                Ended             = [datetime]'2026-12-04T15:45:00'
                Machine           = 'TESTPC'
                PowerShellVersion = '7.0.0'
                Phases            = [pscustomobject]@{ Winget = 'ok' }
                WingetPackages    = @()
                WindowsUpdates    = @()
                Defender          = $null
                Reboot            = [pscustomobject]@{ Required = $false; Blocking = @(); Advisory = @() }
                LogPath           = 'x.log'
                ReportPath        = ''
                Outcome           = 'success'
            }
            $html = Join-Path $dir 'run.html'
            Export-WinUpdateAllReport -Result $result -Path $html
            $t = Get-Content -LiteralPath $html -Raw
            $t | Should -Match '2026-12-04 15:30:00'
            $t | Should -Match '2026-12-04 15:45:00'
        }
    }

    It 'throws on an extension that is neither .json nor .html' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:TEMP 'winupdateall-report-tests'
            $result = [pscustomobject]@{
                Type = 'WinUpdateAll.RunResult'; Outcome = 'success'
                Started = ''; Ended = ''; Machine = 'TESTPC'
                PowerShellVersion = '7.0.0'
                Phases = [pscustomobject]@{}; WingetPackages = @()
                WindowsUpdates = @(); Defender = $null
                Reboot = [pscustomobject]@{ Required = $false; Blocking = @(); Advisory = @() }
                LogPath = 'x.log'; ReportPath = ''
            }
            { Export-WinUpdateAllReport -Result $result -Path (Join-Path $dir 'run.txt') } |
                Should -Throw
            { Export-WinUpdateAllReport -Result $result -Path (Join-Path $dir 'run') } |
                Should -Throw
        }
    }

    It 'writes JSON and HTML as UTF-8 without BOM' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:TEMP 'winupdateall-report-tests'
            $result = [pscustomobject]@{
                Type              = 'WinUpdateAll.RunResult'
                Started           = '2026-12-04T15:30:00.0000000+01:00'
                Ended             = '2026-12-04T15:45:00.0000000+01:00'
                Machine           = 'TESTPC'
                PowerShellVersion = '7.0.0'
                Phases            = [pscustomobject]@{ Winget = 'ok' }
                WingetPackages    = @()
                WindowsUpdates    = @()
                Defender          = $null
                Reboot            = [pscustomobject]@{ Required = $false; Blocking = @(); Advisory = @() }
                LogPath           = 'x.log'
                ReportPath        = ''
                Outcome           = 'success'
            }
            foreach ($name in @('run-nobom.json', 'run-nobom.html')) {
                $p = Join-Path $dir $name
                Export-WinUpdateAllReport -Result $result -Path $p
                $bytes = [IO.File]::ReadAllBytes($p)
                ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) |
                    Should -BeFalse -Because "$name starts with a UTF-8 BOM"
            }
        }
    }

    It 'localizes the HTML labels and sets the lang attribute' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:TEMP 'winupdateall-report-tests'
            $savedStrings = $script:Strings
            try {
                Set-WinUpdateAllCulture -Culture 'it-IT'
                $result = [pscustomobject]@{
                    Type              = 'WinUpdateAll.RunResult'
                    Started           = '2026-12-04T15:30:00.0000000+01:00'
                    Ended             = '2026-12-04T15:45:00.0000000+01:00'
                    Machine           = 'TESTPC'
                    PowerShellVersion = '7.0.0'
                    Phases            = [pscustomobject]@{ Winget = 'ok' }
                    WingetPackages    = @()
                    WindowsUpdates    = @()
                    Defender          = $null
                    Reboot            = [pscustomobject]@{ Required = $false; Blocking = @(); Advisory = @() }
                    LogPath           = 'x.log'
                    ReportPath        = ''
                    Outcome           = 'success'
                }
                $html = Join-Path $dir 'run-it.html'
                Export-WinUpdateAllReport -Result $result -Path $html
                $t = Get-Content -LiteralPath $html -Raw
                $t | Should -Match 'lang="it'
                $t | Should -Match '>Esito<'
                $t | Should -Not -Match '>Outcome<'
            }
            finally {
                $script:Strings = $savedStrings
            }
        }
    }
}

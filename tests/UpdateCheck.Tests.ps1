BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
    InModuleScope WinUpdateAll {
        $script:WuaTestFeedXml = @'
<feed xmlns="http://www.w3.org/2005/Atom"
      xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata"
      xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices">
  <entry><m:properties><d:Version>0.1.1</d:Version><d:IsPrerelease>false</d:IsPrerelease></m:properties></entry>
  <entry><m:properties><d:Version>0.2.1</d:Version><d:IsPrerelease>false</d:IsPrerelease></m:properties></entry>
  <entry><m:properties><d:Version>9.9.9-rc1</d:Version><d:IsPrerelease>true</d:IsPrerelease></m:properties></entry>
</feed>
'@
    }
}

Describe 'Get-WinUpdateAllLatestVersion' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:SavedLocal = $env:LOCALAPPDATA
            $env:LOCALAPPDATA = Join-Path $TestDrive ('la-' + [guid]::NewGuid().ToString('N'))
            $script:TimeOutSeen = $null
            $script:UriSeen    = $null
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $env:LOCALAPPDATA = $script:SavedLocal
        }
    }

    It 'returns the newest non-prerelease version and asks with a 5s timeout' {
        InModuleScope WinUpdateAll {
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:WuaTestFeedXml } }
            $v = Get-WinUpdateAllLatestVersion
            $v | Should -Be '0.2.1'
            Should -Invoke Invoke-WebRequest -ParameterFilter { $TimeoutSec -eq 5 } `
                -Times 1 -Exactly
            Should -Invoke Invoke-WebRequest -ParameterFilter { $Uri -match 'powershellgallery' } `
                -Times 1 -Exactly
        }
    }

    It 'enables TLS 1.2 without dropping existing protocols' {
        InModuleScope WinUpdateAll {
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:WuaTestFeedXml } }
            $null = Get-WinUpdateAllLatestVersion
            ([Net.ServicePointManager]::SecurityProtocol -band
                [Net.SecurityProtocolType]::Tls12) | Should -Not -Be 0
        }
    }

    It 'serves the cached answer without a second request' {
        InModuleScope WinUpdateAll {
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:WuaTestFeedXml } }
            $null = Get-WinUpdateAllLatestVersion
            $null = Get-WinUpdateAllLatestVersion
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }
    }

    It 'asks again once the cached check is older than 24 hours' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path $env:LOCALAPPDATA 'WinUpdateAll'
            $null = New-Item -ItemType Directory -Path $dir -Force
            $old = [datetimeoffset]::UtcNow.AddHours(-25)
            @{ version = '0.0.1'; checkedUtc = $old.ToString('o') } |
                ConvertTo-Json -Compress |
                Set-Content -LiteralPath (Join-Path $dir 'update-check.json') -Encoding UTF8
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:WuaTestFeedXml } }
            $v = Get-WinUpdateAllLatestVersion
            $v | Should -Be '0.2.1'
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }
    }

    It 'returns $null silently and caches the attempt when the request fails' {
        InModuleScope WinUpdateAll {
            Mock Invoke-WebRequest { throw 'offline' }
            $v = $null
            try { $v = Get-WinUpdateAllLatestVersion } catch { $script:LatestErr = $_ }
            $script:LatestErr | Should -BeNullOrEmpty
            $v | Should -BeNullOrEmpty
            $cache = Join-Path $env:LOCALAPPDATA 'WinUpdateAll\update-check.json'
            Test-Path -LiteralPath $cache | Should -BeTrue
            # the failed attempt is cached too: no second request within 24h
            $null = Get-WinUpdateAllLatestVersion
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }
    }

    It 'returns $null on an unparseable feed' {
        InModuleScope WinUpdateAll {
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = 'not xml at all' } }
            Get-WinUpdateAllLatestVersion | Should -BeNullOrEmpty
        }
    }
}

Describe 'Test-WinUpdateAllGalleryInstall' {

    It 'is true only when PSGetModuleInfo.xml sits next to the manifest' {
        InModuleScope WinUpdateAll {
            Mock Test-Path { $true }
            Test-WinUpdateAllGalleryInstall | Should -BeTrue
            Mock Test-Path { $false }
            Test-WinUpdateAllGalleryInstall | Should -BeFalse
        }
    }
}

Describe 'Invoke-WinUpdateAll module update notice' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:SavedLocal = $env:LOCALAPPDATA
            $env:LOCALAPPDATA = Join-Path $TestDrive 'localappdata-run'
            $script:Quiet       = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:HostLines   = New-Object System.Collections.ArrayList
            $script:PhaseData   = [ordered]@{}
            $script:Report      = [ordered]@{}
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline, $Separator)
                $null = $ForegroundColor, $NoNewline, $Separator
                [void]$script:HostLines.Add("$Object")
            }
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { }
            Mock Invoke-StorePhase { }
            Mock Invoke-WuPhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { '99.9.9' }
            $script:SavedStrings = $script:Strings
            Set-WinUpdateAllCulture -Culture 'en-US'
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $env:LOCALAPPDATA = $script:SavedLocal
            $script:Quiet       = $false
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:HostLines   = $null
            $script:PhaseData   = $null
            $script:Report      = $null
            $script:Strings     = $script:SavedStrings
        }
    }

    It 'prints the Update-Module hint for a Gallery install and fills the result' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllGalleryInstall { $true }
            $r = Invoke-WinUpdateAll -WhatIf -Auto
            $r.ModuleVersion | Should -Be $ExecutionContext.SessionState.Module.Version.ToString()
            $r.LatestModuleVersion | Should -Be '99.9.9'
            $text = ($script:HostLines -join "`n")
            $text | Should -Match 'WinUpdateAll 99\.9\.9 is available: Update-Module WinUpdateAll'
        }
    }

    It 'points to GitHub releases for a non-Gallery install' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllGalleryInstall { $false }
            $null = Invoke-WinUpdateAll -WhatIf -Auto
            $text = ($script:HostLines -join "`n")
            $text | Should -Match 'github\.com/.+/releases'
            $text | Should -Not -Match 'Update-Module WinUpdateAll'
        }
    }

    It 'stays silent when the running version is not older' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllGalleryInstall { $true }
            Mock Get-WinUpdateAllLatestVersion { Get-WinUpdateAllModuleVersion }
            $null = Invoke-WinUpdateAll -WhatIf -Auto
            ($script:HostLines -join "`n") | Should -Not -Match 'is available'
        }
    }

    It 'creates its own log folder also under -WhatIf' {
        InModuleScope WinUpdateAll {
            $env:LOCALAPPDATA = Join-Path $TestDrive ('la-whatif-' + [guid]::NewGuid().ToString('N'))
            $r = Invoke-WinUpdateAll -WhatIf -Auto -SkipUpdateCheck
            Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'WinUpdateAll') | Should -BeTrue
            $r.LogPath | Should -BeLike (Join-Path $env:LOCALAPPDATA 'WinUpdateAll\*')
        }
    }

    It '-SkipUpdateCheck wins and never asks the Gallery' {
        InModuleScope WinUpdateAll {
            $r = Invoke-WinUpdateAll -WhatIf -Auto -SkipUpdateCheck
            $r.LatestModuleVersion | Should -BeNullOrEmpty
            Should -Invoke Get-WinUpdateAllLatestVersion -Times 0 -Exactly
        }
    }

    It 'the checkForUpdate config key opts out' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig {
                [ordered]@{
                    exclude = @(); excludeKB = @(); skipDrivers = $false
                    includeFeatureUpdates = $false; skipStore = $false
                    skipDefender = $false; logRetention = 15; language = $null
                    wingetBackend = 'auto'; checkForUpdate = $false; powershell = '5.1'
                }
            }
            $r = Invoke-WinUpdateAll -WhatIf -Auto
            $r.LatestModuleVersion | Should -BeNullOrEmpty
            Should -Invoke Get-WinUpdateAllLatestVersion -Times 0 -Exactly
        }
    }

    It 'writes ModuleVersion and LatestModuleVersion to the JSON and HTML reports' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllGalleryInstall { $true }
            $json = Join-Path $TestDrive 'run.json'
            $html = Join-Path $TestDrive 'run.html'
            $null = Invoke-WinUpdateAll -WhatIf -Auto -ReportPath $json -Language 'en-US'
            $null = Invoke-WinUpdateAll -WhatIf -Auto -ReportPath $html -Language 'en-US'
            (Get-Content -LiteralPath $json -Raw | ConvertFrom-Json).LatestModuleVersion | Should -Be '99.9.9'
            (Get-Content -LiteralPath $html -Raw) | Should -Match 'Latest module version'
            (Get-Content -LiteralPath $html -Raw) | Should -Match '99\.9\.9'
        }
    }
}

Describe 'Get-WinUpdateAllStatus module versions' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:SavedLocal = $env:LOCALAPPDATA
            $env:LOCALAPPDATA = Join-Path $TestDrive 'localappdata-status'
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $env:LOCALAPPDATA = $script:SavedLocal
        }
    }

    It 'exposes ModuleVersion and LatestModuleVersion' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig { $null }
            Mock Get-WinUpdateAllLatestVersion { '99.9.9' }
            $s = Get-WinUpdateAllStatus
            $s.ModuleVersion | Should -Be $ExecutionContext.SessionState.Module.Version.ToString()
            $s.LatestModuleVersion | Should -Be '99.9.9'
        }
    }

    It 'the checkForUpdate config key opts out' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig { @{ checkForUpdate = $false } }
            Mock Get-WinUpdateAllLatestVersion { '99.9.9' }
            $s = Get-WinUpdateAllStatus
            $s.LatestModuleVersion | Should -BeNullOrEmpty
            Should -Invoke Get-WinUpdateAllLatestVersion -Times 0 -Exactly
        }
    }

    It '-SkipUpdateCheck never asks the Gallery' {
        InModuleScope WinUpdateAll {
            Mock Get-WinUpdateAllLatestVersion { '99.9.9' }
            $s = Get-WinUpdateAllStatus -SkipUpdateCheck
            $s.LatestModuleVersion | Should -BeNullOrEmpty
            Should -Invoke Get-WinUpdateAllLatestVersion -Times 0 -Exactly
        }
    }
}

Describe 'Get-WinUpdateAllModuleVersion' {

    It 'reports the running module even when two versions are loaded' {
        $expected = (Import-PowerShellDataFile (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1')).ModuleVersion
        InModuleScope WinUpdateAll -Parameters @{ Expected = $expected } {
            param($Expected)
            # Get-Module by name returns every loaded version: the running
            # one must come from the module that owns the function.
            Mock Get-Module {
                [pscustomobject]@{ Name = 'WinUpdateAll'; Version = [version]'0.2.0' }
                [pscustomobject]@{ Name = 'WinUpdateAll'; Version = [version]'9.9.9' }
            }
            Get-WinUpdateAllModuleVersion | Should -Be $Expected
        }
    }
}

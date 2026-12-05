BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Reset-WinUpdateAllUpdateCache' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:SvcStatus    = @{
                wuauserv  = 'Running'
                bits      = 'Running'
                cryptsvc  = 'Stopped'
                msiserver = 'Running'
            }
            $script:StoppedCalls = New-Object System.Collections.ArrayList
            $script:StartedCalls = New-Object System.Collections.ArrayList
            $script:RenamedCalls = New-Object System.Collections.ArrayList
            $script:RunInProgress = $false
            $script:WindirBackup  = $env:WINDIR
            $script:TestWindir    = Join-Path ([IO.Path]::GetTempPath()) ('wua-cache-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path (Join-Path $script:TestWindir 'SoftwareDistribution') -Force
            $null = New-Item -ItemType Directory -Path (Join-Path $script:TestWindir 'System32\catroot2') -Force
            $env:WINDIR = $script:TestWindir

            # Mocks are registered by dot-sourcing this inside each It's
            # InModuleScope: a Mock created in BeforeEach would not see the
            # $script: state set here.
            $script:RegisterCacheMocks = {
                Mock Get-WuInstallBusy { $false }
                Mock Get-Service {
                    param($Name, $ErrorAction)
                    $null = $ErrorAction
                    $key = [string](@($Name) | Select-Object -First 1)
                    $st  = $script:SvcStatus[$key]
                    if ($null -ne $st) {
                        return [pscustomobject]@{ Name = $key; Status = $st }
                    }
                    return $null
                }
                Mock Stop-Service {
                    param($Name, $Force, $ErrorAction)
                    $null = $Force, $ErrorAction
                    $key = [string](@($Name) | Select-Object -First 1)
                    $script:SvcStatus[$key] = 'Stopped'
                    [void]$script:StoppedCalls.Add($key)
                }
                Mock Start-Service {
                    param($Name, $ErrorAction)
                    $null = $ErrorAction
                    $key = [string](@($Name) | Select-Object -First 1)
                    $script:SvcStatus[$key] = 'Running'
                    [void]$script:StartedCalls.Add($key)
                }
                Mock Start-Sleep { param($Milliseconds, $ErrorAction)
                    $null = $Milliseconds, $ErrorAction }
            }
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $env:WINDIR = $script:WindirBackup
            Remove-Item -LiteralPath $script:TestWindir -Recurse -Force -ErrorAction SilentlyContinue
            $script:RegisterCacheMocks = $null
        }
    }

    It 'under -WhatIf changes nothing and reports what-if' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            $result = Reset-WinUpdateAllUpdateCache -WhatIf

            $result.Status | Should -Be 'what-if'
            $result.Type   | Should -Be 'WinUpdateAll.CacheResetResult'
            $script:StoppedCalls.Count | Should -Be 0
            $script:StartedCalls.Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'SoftwareDistribution') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'System32\catroot2') | Should -BeTrue
            Get-ChildItem -LiteralPath $script:TestWindir -Recurse -Directory |
                Where-Object Name -like '*.bak-*' | Should -BeNullOrEmpty
        }
    }

    It 'stops services, renames the folders and starts the services again' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'done'
            @($script:StoppedCalls) | Should -Be @('wuauserv', 'bits', 'msiserver')
            # cryptsvc was already stopped: it must not be started again
            @($script:StartedCalls) | Should -Be @('wuauserv', 'bits', 'msiserver')
            @($result.Renamed).Count | Should -Be 2
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'SoftwareDistribution') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'System32\catroot2') | Should -BeFalse
            $bak = @(Get-ChildItem -LiteralPath $script:TestWindir -Recurse -Directory |
                     Where-Object Name -like '*.bak-*')
            $bak.Count | Should -Be 2
            foreach ($svc in @($result.Services)) {
                $svc.After | Should -Not -BeNullOrEmpty
            }
        }
    }

    It 'skips a missing folder with a note instead of failing' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            Remove-Item -LiteralPath (Join-Path $script:TestWindir 'System32\catroot2') -Recurse -Force
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'done'
            @($result.Renamed).Count | Should -Be 1
            $result.Renamed[0].From | Should -Match 'SoftwareDistribution$'
        }
    }

    It 'refuses while a Windows Update install is busy' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            Mock Get-WuInstallBusy { $true }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'refused'
            $result.Error   | Should -Be $script:Strings['Cache.BusyWu']
            $script:StoppedCalls.Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'SoftwareDistribution') | Should -BeTrue
        }
    }

    It 'refuses while a WinUpdateAll run is in progress' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            $script:RunInProgress = $true
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'refused'
            $result.Error   | Should -Be $script:Strings['Cache.BusyRun']
            $script:StoppedCalls.Count | Should -Be 0
        }
    }

    It 'requires elevation outside -WhatIf' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $false }
            $err = $null
            try { Reset-WinUpdateAllUpdateCache -Confirm:$false }
            catch { $err = $_.Exception.Message }
            $err | Should -Be $script:Strings['Cache.AdminRequired']
            $script:StoppedCalls.Count | Should -Be 0
        }
    }

    It 'on a service stop timeout it restarts what was stopped and fails' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            # msiserver never reports Stopped: the stop times out
            Mock Stop-Service {
                param($Name, $Force, $ErrorAction)
                $null = $Force, $ErrorAction
                $key = [string](@($Name) | Select-Object -First 1)
                if ($key -ne 'msiserver') { $script:SvcStatus[$key] = 'Stopped' }
                [void]$script:StoppedCalls.Add($key)
            }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'failed'
            $result.Error   | Should -Match 'msiserver'
            # wuauserv and bits were stopped before the timeout: restarted
            @($script:StartedCalls) | Should -Contain 'wuauserv'
            @($script:StartedCalls) | Should -Contain 'bits'
        }
    }

    It 'on a rename failure it restores the services and fails' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            Mock Rename-Item { param($LiteralPath, $NewName, $ErrorAction)
                $null = $LiteralPath, $NewName, $ErrorAction
                throw 'folder locked' }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'failed'
            $result.Error   | Should -Match 'SoftwareDistribution'
            @($script:StartedCalls) | Should -Contain 'wuauserv'
            @($script:StartedCalls) | Should -Contain 'bits'
            Test-Path -LiteralPath (Join-Path $script:TestWindir 'SoftwareDistribution') | Should -BeTrue
        }
    }
}

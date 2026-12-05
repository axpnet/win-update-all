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
            $script:ConfirmCalls  = 0
            $script:StepLines     = New-Object System.Collections.ArrayList
            $script:RenameCalls   = New-Object System.Collections.ArrayList
            $script:ErrLines      = New-Object System.Collections.ArrayList
            $script:SvcDependents = @{}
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
                        $deps = @()
                        if ($script:SvcDependents.ContainsKey($key)) {
                            $deps = @($script:SvcDependents[$key] | ForEach-Object {
                                [pscustomobject]@{ Name = $_; Status = [string]$script:SvcStatus[$_] }
                            })
                        }
                        return [pscustomobject]@{ Name = $key; Status = $st; DependentServices = $deps }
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

    It 'under -WhatIf prints only the plan in the conditional form' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Write-Step {
                param($Text, $ToConsole)
                $null = $ToConsole
                [void]$script:StepLines.Add([string]$Text)
            }
            $result = Reset-WinUpdateAllUpdateCache -WhatIf

            $result.Status | Should -Be 'what-if'
            $lines = @($script:StepLines)

            # the plan: which services would stop and start again
            $lines | Should -Contain ($script:Strings['Cache.WhatIfStopFmt'] -f 'wuauserv, bits, msiserver')
            $lines | Should -Contain ($script:Strings['Cache.WhatIfStartFmt'] -f 'wuauserv, bits, msiserver')

            # which folders would be renamed: two conditional lines
            $renFmt = $script:Strings['Cache.WhatIfRenameFmt']
            $renRx  = '^' + [regex]::Escape($renFmt).Replace('\{0}', '.+').Replace('\{1}', '.+') + '$'
            $renLines = @($lines | Where-Object { $_ -match $renRx })
            $renLines.Count | Should -Be 2
            foreach ($l in $renLines) { $l | Should -Match 'bak-' }

            # no present-tense step lines: they would read as if they ran
            foreach ($n in @('wuauserv', 'bits', 'msiserver')) {
                $lines | Should -Not -Contain ($script:Strings['Cache.StoppingFmt'] -f $n)
                $lines | Should -Not -Contain ($script:Strings['Cache.StartingFmt'] -f $n)
            }
            $renStepPrefix = ($script:Strings['Cache.RenamingFmt'] -split '\{0\}')[0]
            @($lines | Where-Object { $_ -like "$renStepPrefix*" }).Count | Should -Be 0
        }
    }

    It 'asks for confirmation once and reports cancelled when declined' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            $script:ConfirmCalls = 0
            Mock Confirm-WinUpdateAllCacheReset {
                param($Target, $Action)
                $null = $Target, $Action
                $script:ConfirmCalls++
                return $false
            }
            $result = Reset-WinUpdateAllUpdateCache

            $result.Status | Should -Be 'cancelled'
            $script:ConfirmCalls | Should -Be 1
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
            $script:ConfirmCalls = 0
            Mock Confirm-WinUpdateAllCacheReset {
                param($Target, $Action)
                $null = $Target, $Action
                $script:ConfirmCalls++
                return $true
            }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            # one confirmation covers the whole reset
            $script:ConfirmCalls | Should -Be 1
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

    It 'restarts running dependents of the stopped services, dependencies first' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            # dep-svc depends on wuauserv: Stop-Service -Force stops it too
            $script:SvcStatus['dep-svc']    = 'Running'
            $script:SvcDependents['wuauserv'] = @('dep-svc')
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'done'
            $started = @($script:StartedCalls)
            $wi = [array]::IndexOf($started, 'wuauserv')
            $di = [array]::IndexOf($started, 'dep-svc')
            $di | Should -BeGreaterThan $wi
            $dep = @($result.Services | Where-Object Name -eq 'dep-svc')
            $dep.Count | Should -Be 1
            $dep[0].Before | Should -Be 'Running'
            $dep[0].After  | Should -Be 'Running'
        }
    }

    It 'on a rename failure rolls back the folders already renamed' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            Mock Rename-Item {
                param($LiteralPath, $NewName, $ErrorAction)
                $null = $ErrorAction
                [void]$script:RenameCalls.Add([pscustomobject]@{
                    Path = [string]$LiteralPath; New = [string]$NewName })
                if ([string]$LiteralPath -notlike '*.bak-*' -and
                    [string]$LiteralPath -like '*catroot2') {
                    throw 'folder locked'
                }
            }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'failed'
            $result.Error   | Should -Match 'catroot2'
            # SoftwareDistribution was renamed first: it must be renamed back
            $back = @($script:RenameCalls | Where-Object {
                $_.Path -like '*.bak-*' -and $_.New -eq 'SoftwareDistribution' })
            $back.Count | Should -Be 1
            @($script:StartedCalls) | Should -Contain 'wuauserv'
        }
    }

    It 'names the .bak folder to fix by hand when the roll-back fails' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            Mock Write-Err {
                param($Text)
                [void]$script:ErrLines.Add([string]$Text)
            }
            Mock Rename-Item {
                param($LiteralPath, $NewName, $ErrorAction)
                $null = $NewName, $ErrorAction
                # catroot2 fails forward, and every .bak path fails the roll-back
                if ([string]$LiteralPath -like '*catroot2' -or
                    [string]$LiteralPath -like '*.bak-*') {
                    throw 'folder locked'
                }
            }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'failed'
            $allErr = ($script:ErrLines -join "`n")
            $allErr | Should -Match 'SoftwareDistribution\.bak-'
        }
    }

    It 'fails when a service that was running does not come back up' {
        InModuleScope WinUpdateAll {
            . $script:RegisterCacheMocks
            Mock Test-WinUpdateAllElevated { $true }
            # wuauserv never reaches Running again after the restart
            Mock Start-Service {
                param($Name, $ErrorAction)
                $null = $ErrorAction
                $key = [string](@($Name) | Select-Object -First 1)
                $script:SvcStatus[$key] = $(if ($key -eq 'wuauserv') { 'StartPending' } else { 'Running' })
                [void]$script:StartedCalls.Add($key)
            }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'failed'
            $result.Error   | Should -Match 'wuauserv'
            @($script:StartedCalls) | Should -Contain 'wuauserv'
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

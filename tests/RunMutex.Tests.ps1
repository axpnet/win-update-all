BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Global\WinUpdateAll.Run mutex' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:MutexJob = $null
            $script:WaitForMutexHeld = {
                $sw = [Diagnostics.Stopwatch]::StartNew()
                while ($sw.Elapsed.TotalSeconds -lt 30) {
                    $m = Enter-WinUpdateAllMutex
                    if ($null -eq $m) { return $true }
                    Unlock-WinUpdateAllMutex -Mutex $m
                    Start-Sleep -Milliseconds 200
                }
                return $false
            }
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            if ($script:MutexJob) {
                Stop-Job -Job $script:MutexJob -ErrorAction SilentlyContinue
                Remove-Job -Job $script:MutexJob -Force -ErrorAction SilentlyContinue
                $script:MutexJob = $null
            }
            $script:WaitForMutexHeld = $null
        }
    }

    It 'Reset-WinUpdateAllUpdateCache refuses while another process holds the mutex' {
        InModuleScope WinUpdateAll {
            $script:MutexJob = Start-Job -ScriptBlock {
                $m = New-Object System.Threading.Mutex($false, 'Global\WinUpdateAll.Run')
                $null = $m.WaitOne()
                Start-Sleep -Seconds 120
            }
            (& $script:WaitForMutexHeld) | Should -BeTrue

            Mock Get-WuInstallBusy { $false }
            Mock Test-WinUpdateAllElevated { $true }
            $result = Reset-WinUpdateAllUpdateCache -Confirm:$false

            $result.Status | Should -Be 'refused'
            $result.Error   | Should -Be $script:Strings['Cache.BusyRun']
        }
    }

    It 'Invoke-WinUpdateAll aborts while another process holds the mutex' {
        InModuleScope WinUpdateAll {
            $script:MutexJob = Start-Job -ScriptBlock {
                $m = New-Object System.Threading.Mutex($false, 'Global\WinUpdateAll.Run')
                $null = $m.WaitOne()
                Start-Sleep -Seconds 120
            }
            (& $script:WaitForMutexHeld) | Should -BeTrue

            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            $script:PhaseRan = $false
            Mock Invoke-WingetPhase { $script:PhaseRan = $true }
            Mock Invoke-StorePhase { $script:PhaseRan = $true }
            Mock Invoke-WuPhase { $script:PhaseRan = $true }
            Mock Invoke-DefenderPhase { $script:PhaseRan = $true }
            Mock Get-WinUpdateAllLatestVersion { $null }

            $result = Invoke-WinUpdateAll -WhatIf -Auto

            $result.Outcome | Should -Be 'aborted'
            $script:PhaseRan | Should -BeFalse
        }
    }

    It 'releases the mutex after a run that throws' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { throw 'phase exploded' }
            Mock Invoke-StorePhase { }
            Mock Invoke-WuPhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { $null }

            { Invoke-WinUpdateAll -WhatIf -Auto } | Should -Throw 'phase exploded'

            $m = Enter-WinUpdateAllMutex
            ($null -ne $m) | Should -BeTrue
            Unlock-WinUpdateAllMutex -Mutex $m
        }
    }

    It 'treats an abandoned mutex as acquired' {
        InModuleScope WinUpdateAll {
            $script:MutexJob = Start-Job -ScriptBlock {
                $m = New-Object System.Threading.Mutex($false, 'Global\WinUpdateAll.Run')
                $null = $m.WaitOne()
                Start-Sleep -Seconds 120
            }
            (& $script:WaitForMutexHeld) | Should -BeTrue

            # Killing the holder abandons the mutex: the next waiter gets it.
            Stop-Job -Job $script:MutexJob
            Remove-Job -Job $script:MutexJob -Force
            $script:MutexJob = $null

            $m = $null
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.Elapsed.TotalSeconds -lt 20 -and $null -eq $m) {
                $m = Enter-WinUpdateAllMutex
                if ($null -eq $m) { Start-Sleep -Milliseconds 300 }
            }
            ($null -ne $m) | Should -BeTrue
            if ($m) { Unlock-WinUpdateAllMutex -Mutex $m }
        }
    }

    It 'Reset-WinUpdateAllUpdateCache releases the mutex after a run' {
        InModuleScope WinUpdateAll {
            $script:WindirBackup = $env:WINDIR
            $script:TestWindir   = Join-Path ([IO.Path]::GetTempPath()) ('wua-mtx-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path (Join-Path $script:TestWindir 'SoftwareDistribution') -Force
            $null = New-Item -ItemType Directory -Path (Join-Path $script:TestWindir 'System32\catroot2') -Force
            $env:WINDIR = $script:TestWindir
            try {
                Mock Get-WuInstallBusy { $false }
                Mock Test-WinUpdateAllElevated { $true }
                Mock Get-Service {
                    param($Name, $ErrorAction)
                    $null = $Name, $ErrorAction
                    return $null
                }
                Mock Stop-Service { }
                Mock Start-Service { }
                Mock Start-Sleep { param($Milliseconds, $ErrorAction) $null = $Milliseconds, $ErrorAction }

                $result = Reset-WinUpdateAllUpdateCache -WhatIf
                $result.Status | Should -Be 'what-if'

                $m = Enter-WinUpdateAllMutex
                ($null -ne $m) | Should -BeTrue
                Unlock-WinUpdateAllMutex -Mutex $m
            }
            finally {
                $env:WINDIR = $script:WindirBackup
                Remove-Item -LiteralPath $script:TestWindir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'scheduled task elevation' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:CalledRegister   = $false
            $script:CalledUnregister = $false
        }
    }

    It 'refuses to register a task when not elevated' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $false }
            Mock New-ScheduledTaskAction { $script:CalledRegister = $true }
            Mock New-ScheduledTaskTrigger { }
            Mock New-ScheduledTaskSettingsSet { }
            Mock New-ScheduledTaskPrincipal { }
            Mock Register-ScheduledTask { $script:CalledRegister = $true }

            { Register-WinUpdateAllTask -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json" } |
                Should -Throw
            $script:CalledRegister | Should -BeFalse
        }
    }

    It 'registers the task when elevated' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $true }
            Mock New-ScheduledTaskAction { $script:CalledRegister = $true }
            Mock New-ScheduledTaskTrigger { }
            Mock New-ScheduledTaskSettingsSet { }
            Mock New-ScheduledTaskPrincipal { }
            Mock Register-ScheduledTask { }

            # the ScheduledTasks cmdlets cannot be fully mocked (their
            # parameter types are validated), so reaching New-ScheduledTaskAction
            # is proof the elevation gate let the call through
            try { Register-WinUpdateAllTask -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json" } catch { }
            $script:CalledRegister | Should -BeTrue
        }
    }

    It 'does not demand elevation for -WhatIf' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $false }
            { Register-WinUpdateAllTask -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json" -WhatIf } |
                Should -Not -Throw
        }
    }

    It 'refuses to remove a task registered with highest privileges when not elevated' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $false }
            Mock Get-ScheduledTask {
                [pscustomobject]@{ TaskName = 'WinUpdateAll'
                                   Principal = [pscustomobject]@{ RunLevel = 'Highest' } }
            }
            Mock Unregister-ScheduledTask { $script:CalledUnregister = $true }

            { Unregister-WinUpdateAllTask } | Should -Throw
            $script:CalledUnregister | Should -BeFalse
        }
    }

    It 'removes a limited-privilege task without elevation' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $false }
            Mock Get-ScheduledTask {
                [pscustomobject]@{ TaskName = 'WinUpdateAll'
                                   Principal = [pscustomobject]@{ RunLevel = 'Limited' } }
            }
            Mock Unregister-ScheduledTask { $script:CalledUnregister = $true }

            { Unregister-WinUpdateAllTask } | Should -Not -Throw
            $script:CalledUnregister | Should -BeTrue
        }
    }

    It 'does not demand elevation for unregister -WhatIf' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $false }
            Mock Get-ScheduledTask {
                [pscustomobject]@{ TaskName = 'WinUpdateAll'
                                   Principal = [pscustomobject]@{ RunLevel = 'Highest' } }
            }
            { Unregister-WinUpdateAllTask -WhatIf } | Should -Not -Throw
        }
    }
}

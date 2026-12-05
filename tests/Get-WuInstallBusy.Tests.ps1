BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Get-WuInstallBusy' {

    It 'returns $true when the installer reports IsBusy' {
        InModuleScope WinUpdateAll {
            Mock New-WuUpdateInstaller { [pscustomobject]@{ IsBusy = $true } }
            Get-WuInstallBusy | Should -BeTrue
        }
    }

    It 'returns $false when the installer reports not busy' {
        InModuleScope WinUpdateAll {
            Mock New-WuUpdateInstaller { [pscustomobject]@{ IsBusy = $false } }
            Get-WuInstallBusy | Should -BeFalse
        }
    }

    It 'returns $null when the COM API cannot be queried' {
        InModuleScope WinUpdateAll {
            Mock New-WuUpdateInstaller { throw 'COM unavailable' }
            $null -eq (Get-WuInstallBusy) | Should -BeTrue
        }
    }
}

Describe 'Get-WinUpdateAllStatus install signal' {

    It 'reports WuInstallRunning from IsBusy and exposes ServicingProcessActive separately' {
        InModuleScope WinUpdateAll {
            Mock New-WuUpdateInstaller { [pscustomobject]@{ IsBusy = $true } }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $s.WuInstallRunning | Should -BeTrue
            $s.PSObject.Properties['ServicingProcessActive'] | Should -Not -BeNullOrEmpty
            $s.ServicingProcessActive | Should -BeOfType ([bool])
        }
    }

    It 'reports WuInstallRunning as $null, not a guess, when IsBusy cannot be read' {
        InModuleScope WinUpdateAll {
            Mock New-WuUpdateInstaller { throw 'COM unavailable' }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $null -eq $s.WuInstallRunning | Should -BeTrue
        }
    }
}

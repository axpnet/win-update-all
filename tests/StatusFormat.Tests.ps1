BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Get-WinUpdateAllStatus console format' {

    It 'ships a format view for WinUpdateAll.Status' {
        $fmt = @(Get-FormatData -TypeName 'WinUpdateAll.Status' -ErrorAction SilentlyContinue)
        $fmt.Count | Should -BeGreaterThan 0
    }

    It 'renders the nested objects readably instead of @{...}' {
        $fake = [pscustomobject]@{
            Type                    = 'WinUpdateAll.Status'
            CheckedAt               = Get-Date
            Machine                 = 'TESTPC'
            PendingReboot           = [pscustomobject]@{
                Required = $true
                Blocking = @('Windows Update')
                Advisory = @()
            }
            WindowsUpdateService    = 'Running'
            LastSuccessfulWuInstall = [datetime]'2026-12-04T10:00:00'
            Defender                = [pscustomobject]@{
                SignatureVersion = '1.2.3'
                LastUpdated      = [datetime]'2026-12-04T09:00:00'
                AgeDays          = 0.5
            }
            WingetVersion           = '1.9.0'
            SystemDrive             = [pscustomobject]@{
                Drive   = 'C:'
                FreeGB  = 100.0
                SizeGB  = 500.0
                FreePct = 20.0
            }
            WuInstallRunning        = $false
        }
        $fake.PSObject.TypeNames.Insert(0, 'WinUpdateAll.Status')
        $text = $fake | Out-String
        $text | Should -Not -Match '@\{'
        $text | Should -Match 'PendingReboot'
        $text | Should -Match 'Windows Update'
    }
}

Describe 'Get-WinUpdateAllStatus Windows Update service' {

    It 'exposes the start type and explains a stopped on-demand service' {
        InModuleScope WinUpdateAll {
            Mock Get-Service {
                [pscustomobject]@{ Name = 'wuauserv'; Status = 'Stopped'; StartType = 'Manual' }
            }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $s.WindowsUpdateService | Should -Be 'Stopped'
            $s.WindowsUpdateServiceStartType | Should -Be 'Manual'
            ($s | Out-String) | Should -Match 'starts on demand'
        }
    }

    It 'flags a disabled Windows Update service as a real problem' {
        InModuleScope WinUpdateAll {
            Mock Get-Service {
                [pscustomobject]@{ Name = 'wuauserv'; Status = 'Stopped'; StartType = 'Disabled' }
            }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $s.WindowsUpdateService | Should -Be 'Stopped'
            $s.WindowsUpdateServiceStartType | Should -Be 'Disabled'
            ($s | Out-String) | Should -Match 'DISABLED'
        }
    }

    It 'leaves a running service plain' {
        InModuleScope WinUpdateAll {
            Mock Get-Service {
                [pscustomobject]@{ Name = 'wuauserv'; Status = 'Running'; StartType = 'Automatic' }
            }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $s.WindowsUpdateService | Should -Be 'Running'
            $s.WindowsUpdateServiceStartType | Should -Be 'Automatic'
            $text = $s | Out-String
            $text | Should -Match 'Running'
            $text | Should -Not -Match 'starts on demand'
            $text | Should -Not -Match 'DISABLED'
        }
    }

    It 'renders PendingReboot readably under Format-List *' {
        InModuleScope WinUpdateAll {
            Mock Get-PendingRebootState {
                [pscustomobject]@{
                    Blocking = @('Windows Update')
                    Advisory = @('2 pending file renames')
                }
            }
            Mock Get-WinUpdateAllLatestVersion { $null }
            $s = Get-WinUpdateAllStatus
            $text = $s | Format-List * | Out-String
            $text | Should -Not -Match 'System\.Object\[\]'
            $text | Should -Match 'Windows Update'
            $text | Should -Match '2 pending file renames'
        }
    }
}

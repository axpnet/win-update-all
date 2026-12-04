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

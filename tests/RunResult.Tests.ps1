BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Invoke-WinUpdateAll run result Reboot' {

    It 'renders Reboot like the status PendingReboot and keeps the JSON shape' {
        InModuleScope WinUpdateAll {
            $savedLocal = $env:LOCALAPPDATA
            try {
                $env:LOCALAPPDATA = Join-Path $TestDrive 'localappdata'
                Mock Read-WinUpdateAllConfig { $null }
                Mock Initialize-WinUpdateAllUi { }
                Mock Start-Transcript { }
                Mock Stop-Transcript { }
                Mock Get-PendingRebootState {
                    [pscustomobject]@{
                        Blocking = @('Windows Update')
                        Advisory = @('2 pending file renames')
                    }
                }
                Mock Invoke-WingetPhase { }
                Mock Invoke-StorePhase { }
                Mock Invoke-WuPhase { }
                Mock Invoke-DefenderPhase { }
                Mock Get-WinUpdateAllLatestVersion { $null }

                $r = Invoke-WinUpdateAll -WhatIf -Auto

                $r.Reboot.ToString() |
                    Should -Be 'Required=True; Blocking=Windows Update; Advisory=2 pending file renames'
                $text = $r | Format-List * | Out-String
                $text | Should -Not -Match 'System\.Object\[\]'
                $text | Should -Match 'Required=True'

                # The JSON report shape must not change: ToString is a
                # method, not a property, so it must not serialize.
                $parsed = ($r | ConvertTo-Json -Depth 8) | ConvertFrom-Json
                @($parsed.Reboot.PSObject.Properties.Name | Sort-Object) |
                    Should -Be @('Advisory', 'Blocking', 'Required')
                $parsed.Reboot.Required | Should -BeTrue
                @($parsed.Reboot.Blocking) | Should -Be @('Windows Update')
                @($parsed.Reboot.Advisory) | Should -Be @('2 pending file renames')
            }
            finally {
                $env:LOCALAPPDATA = $savedLocal
            }
        }
    }
}

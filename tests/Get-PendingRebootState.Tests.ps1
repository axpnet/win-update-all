BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Get-PendingRebootState' {
    BeforeAll {
        $script:TestRegBase = 'HKCU:\SOFTWARE\WinUpdateAllTests'
    }

    BeforeEach {
        Remove-Item -LiteralPath $script:TestRegBase -Recurse -Force -ErrorAction SilentlyContinue
    }
    AfterAll {
        Remove-Item -LiteralPath $script:TestRegBase -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'reports nothing when no key exists' {
        InModuleScope WinUpdateAll {
            $p = @{
                WuKey  = 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired'
                CbsKey = 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending'
                SmKey  = 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
            }
            $state = Get-PendingRebootState -RebootRequiredPath $p.WuKey `
                                            -RebootPendingPath  $p.CbsKey `
                                            -SessionManagerPath $p.SmKey
            @($state.Blocking).Count  | Should -Be 0
            @($state.Advisory).Count  | Should -Be 0
        }
    }

    It 'reports advisory only for PendingFileRenameOperations and does not block' {
        $sm = 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
        $null = New-Item -Path $sm -Force
        $null = New-ItemProperty -Path $sm -Name PendingFileRenameOperations `
                   -PropertyType MultiString -Value @('C:\a.tmp', '', 'C:\b.tmp') -Force
        InModuleScope WinUpdateAll {
            $state = Get-PendingRebootState -RebootRequiredPath 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' `
                                            -RebootPendingPath  'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' `
                                            -SessionManagerPath 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
            @($state.Blocking).Count | Should -Be 0
            @($state.Advisory).Count | Should -Be 1
        }
    }

    It 'reports blocking for the Windows Update RebootRequired key' {
        $null = New-Item -Path 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' -Force
        InModuleScope WinUpdateAll {
            $state = Get-PendingRebootState -RebootRequiredPath 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' `
                                            -RebootPendingPath  'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' `
                                            -SessionManagerPath 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
            @($state.Blocking).Count | Should -Be 1
            @($state.Advisory).Count | Should -Be 0
        }
    }

    It 'reports blocking for the CBS RebootPending key' {
        $null = New-Item -Path 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' -Force
        InModuleScope WinUpdateAll {
            $state = Get-PendingRebootState -RebootRequiredPath 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' `
                                            -RebootPendingPath  'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' `
                                            -SessionManagerPath 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
            @($state.Blocking).Count | Should -Be 1
        }
    }

    It 'reports both blocking reasons and the advisory together' {
        $null = New-Item -Path 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' -Force
        $null = New-Item -Path 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' -Force
        $sm = 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
        $null = New-Item -Path $sm -Force
        $null = New-ItemProperty -Path $sm -Name PendingFileRenameOperations `
                   -PropertyType MultiString -Value @('C:\a.tmp') -Force
        InModuleScope WinUpdateAll {
            $state = Get-PendingRebootState -RebootRequiredPath 'HKCU:\SOFTWARE\WinUpdateAllTests\RebootRequired' `
                                            -RebootPendingPath  'HKCU:\SOFTWARE\WinUpdateAllTests\RebootPending' `
                                            -SessionManagerPath 'HKCU:\SOFTWARE\WinUpdateAllTests\SessionManager'
            @($state.Blocking).Count | Should -Be 2
            @($state.Advisory).Count | Should -Be 1
        }
    }
}

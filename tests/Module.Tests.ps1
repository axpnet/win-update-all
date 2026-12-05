BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'WinUpdateAll module' {

    It 'imports cleanly' {
        { Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force -ErrorAction Stop } |
            Should -Not -Throw
    }

    It 'exports the public commands' {
        $exported = @(Get-Command -Module WinUpdateAll -ErrorAction Stop | ForEach-Object Name | Sort-Object)
        $expected = @(
            'Get-WinUpdateAllConfig', 'Get-WinUpdateAllHistory', 'Get-WinUpdateAllStatus',
            'Invoke-WinUpdateAll', 'New-WinUpdateAllShortcut',
            'Register-WinUpdateAllTask', 'Reset-WinUpdateAllUpdateCache',
            'Set-WinUpdateAllConfig',
            'Test-WinUpdateAll', 'Unregister-WinUpdateAllTask'
        )
        $exported | Should -Be $expected
    }

    It 'has the expected switches on the public command' {
        $cmd = Get-Command Invoke-WinUpdateAll
        $switches = @($cmd.Parameters.Keys | Where-Object { $cmd.Parameters[$_].ParameterType -eq [switch] })
        foreach ($expected in @('Auto', 'CheckOnly', 'IncludeFeatureUpdates', 'SkipDrivers',
                               'IgnorePendingReboot', 'SkipWinget', 'SkipStore',
                               'SkipWindowsUpdate', 'SkipDefender', 'SelfTest', 'Quiet')) {
            $switches | Should -Contain $expected
        }
    }

    It 'supports WhatIf and Confirm on Invoke-WinUpdateAll' {
        $cmd = Get-Command Invoke-WinUpdateAll
        $cmd.Parameters.Keys | Should -Contain 'WhatIf'
        $cmd.Parameters.Keys | Should -Contain 'Confirm'
    }
}

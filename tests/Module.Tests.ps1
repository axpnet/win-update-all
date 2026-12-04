BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'WinUpdateAll module' {

    It 'imports cleanly' {
        { Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force -ErrorAction Stop } |
            Should -Not -Throw
    }

    It 'exports exactly the public command' {
        $exported = @(Get-Command -Module WinUpdateAll -ErrorAction Stop | ForEach-Object Name)
        $exported | Should -Be @('Invoke-WinUpdateAll')
    }

    It 'has the expected switches on the public command' {
        $cmd = Get-Command Invoke-WinUpdateAll
        $switches = @($cmd.Parameters.Keys | Where-Object { $cmd.Parameters[$_].ParameterType -eq [switch] })
        foreach ($expected in @('Auto', 'CheckOnly', 'IncludeFeatureUpdates', 'SkipDrivers',
                               'IgnorePendingReboot', 'SkipWinget', 'SkipStore',
                               'SkipWindowsUpdate', 'SkipDefender', 'SelfTest')) {
            $switches | Should -Contain $expected
        }
    }
}

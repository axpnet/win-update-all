BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Initialize-WinUpdateAllUi resize gating' {

    It 'reports the found size and skips the resize without -ResizeConsole' {
        InModuleScope WinUpdateAll {
            $savedWt = $env:WT_SESSION
            $savedStrings = $script:Strings
            Remove-Item Env:WT_SESSION -ErrorAction SilentlyContinue
            Set-WinUpdateAllCulture -Culture 'en-US'
            try {
                Initialize-WinUpdateAllUi
                $script:UiReport | Should -Match 'resize skipped'
                # the self-test check still sees a "window WxH -> WxH" pair
                $script:UiReport | Should -Match 'window \d+x\d+ -> \d+x\d+'
            }
            finally {
                if ($savedWt) { $env:WT_SESSION = $savedWt }
                $script:Strings = $savedStrings
            }
        }
    }

    It 'does not carry the skip marker when -ResizeConsole is passed' {
        InModuleScope WinUpdateAll {
            $savedWt = $env:WT_SESSION
            $savedStrings = $script:Strings
            Remove-Item Env:WT_SESSION -ErrorAction SilentlyContinue
            Set-WinUpdateAllCulture -Culture 'en-US'
            try {
                Initialize-WinUpdateAllUi -ResizeConsole
                $script:UiReport | Should -Not -Match 'resize skipped'
            }
            finally {
                if ($savedWt) { $env:WT_SESSION = $savedWt }
                $script:Strings = $savedStrings
            }
        }
    }
}

Describe 'Initialize-WinUpdateAllUi on a window narrower than 165 columns' {

    It 'fits the buffer to the window it got and shows column 0' {
        InModuleScope WinUpdateAll {
            $savedWt = $env:WT_SESSION
            $savedStrings = $script:Strings
            Remove-Item Env:WT_SESSION -ErrorAction SilentlyContinue
            Set-WinUpdateAllCulture -Culture 'en-US'
            # A console that cannot go past 140 columns (smaller screen,
            # remote session) and whose view starts at column 1, as seen on
            # a Windows 11 machine: "packend winget", "inUpdateAll [...]".
            $fake = [pscustomobject]@{
                WindowSize            = New-Object System.Management.Automation.Host.Size 120, 30
                BufferSize            = New-Object System.Management.Automation.Host.Size 120, 3000
                MaxWindowSize         = New-Object System.Management.Automation.Host.Size 140, 50
                MaxPhysicalWindowSize = New-Object System.Management.Automation.Host.Size 140, 50
                WindowPosition        = New-Object System.Management.Automation.Host.Coordinates 1, 0
            }
            Mock Get-WinUpdateAllRawUi { $fake }
            try {
                Initialize-WinUpdateAllUi -ResizeConsole
                $fake.WindowSize.Width     | Should -Be 140
                $fake.BufferSize.Width     | Should -Be 140
                $fake.WindowPosition.X     | Should -Be 0
            }
            finally {
                if ($savedWt) { $env:WT_SESSION = $savedWt }
                $script:Strings = $savedStrings
            }
        }
    }
}

Describe 'Invoke-WinUpdateAll passes -ResizeConsole only with -ClearScreen' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:UiResize = $null
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi {
                param($ResizeConsole)
                $script:UiResize = [bool]$ResizeConsole
            }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { }
            Mock Invoke-StorePhase { }
            Mock Invoke-WuPhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { $null }
        }
    }

    It 'leaves window and buffer alone on a normal run' {
        InModuleScope WinUpdateAll {
            $null = Invoke-WinUpdateAll -WhatIf -Auto
            $script:UiResize | Should -BeFalse
        }
    }

    It 'resizes when the run owns its window (-ClearScreen)' {
        InModuleScope WinUpdateAll {
            $null = Invoke-WinUpdateAll -WhatIf -Auto -ClearScreen
            $script:UiResize | Should -BeTrue
        }
    }
}

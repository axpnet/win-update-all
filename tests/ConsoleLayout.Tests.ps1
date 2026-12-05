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

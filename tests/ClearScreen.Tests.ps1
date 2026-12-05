BeforeAll {
    $script:repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:moduleDir = Join-Path $script:repoRoot 'WinUpdateAll'
    Import-Module (Join-Path $script:moduleDir 'WinUpdateAll.psd1') -Force
}

Describe 'Invoke-WinUpdateAll screen clearing' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Cleared = 0
            Mock Clear-Host { $script:Cleared++ }
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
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

    It 'leaves the console alone when run from a terminal' {
        InModuleScope WinUpdateAll {
            $null = Invoke-WinUpdateAll -WhatIf -Auto
            $script:Cleared | Should -Be 0
        }
    }

    It 'clears the console with -ClearScreen' {
        InModuleScope WinUpdateAll {
            $null = Invoke-WinUpdateAll -WhatIf -Auto -ClearScreen
            $script:Cleared | Should -Be 1
        }
    }

    It 'gives the desktop shortcut -ClearScreen' {
        $dir = Join-Path $TestDrive 'shortcut'
        New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -Confirm:$false
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $dir 'x.lnk'))
        $lnk.Arguments | Should -BeLike '*Invoke-WinUpdateAll -ClearScreen*'
    }

    It 'accepts -ClearScreen in the script entry points' {
        foreach ($p in @((Join-Path $script:repoRoot 'WinUpdateAll.ps1'),
                         (Join-Path $script:moduleDir 'Scripts\WinUpdateAll.ps1'))) {
            (Get-Command -Name $p).Parameters.Keys | Should -Contain 'ClearScreen'
        }
    }
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Resolve-WinUpdateAllPowerShellExe' {

    It 'returns the Windows PowerShell 5.1 path for 5.1' {
        InModuleScope WinUpdateAll {
            $exe = Resolve-WinUpdateAllPowerShellExe -PowerShell '5.1'
            $exe | Should -BeLike '*\powershell.exe'
            $exe | Should -Match 'WindowsPowerShell'
        }
    }

    It 'prefers pwsh.exe from PATH for 7' {
        InModuleScope WinUpdateAll {
            Mock Get-Command {
                [pscustomobject]@{ Name = 'pwsh'; Source = 'C:\Tools\pwsh.exe'; CommandType = 'Application' }
            }
            Resolve-WinUpdateAllPowerShellExe -PowerShell '7' | Should -Be 'C:\Tools\pwsh.exe'
        }
    }

    It 'falls back to the standard install path for 7' {
        InModuleScope WinUpdateAll {
            $standard = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
            Mock Get-Command { $null }
            Mock Test-Path { $true }
            Resolve-WinUpdateAllPowerShellExe -PowerShell '7' | Should -Be $standard
        }
    }

    It 'refuses 7 with a localized error when pwsh.exe is nowhere' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { $null }
            Mock Test-Path { $false }
            { Resolve-WinUpdateAllPowerShellExe -PowerShell '7' } |
                Should -Throw '*pwsh.exe*'
        }
    }
}

Describe 'New-WinUpdateAllShortcut -PowerShell' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:SavedLocal = $env:LOCALAPPDATA
            $env:LOCALAPPDATA = Join-Path $TestDrive 'localappdata-ps'
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $env:LOCALAPPDATA = $script:SavedLocal
        }
    }

    It 'targets powershell.exe by default' {
        $dir = Join-Path $TestDrive 'sc-default'
        New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -Confirm:$false
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $dir 'x.lnk'))
        $lnk.TargetPath | Should -Match 'powershell\.exe$'
        $lnk.TargetPath | Should -Match 'WindowsPowerShell'
    }

    It 'targets pwsh.exe with -PowerShell 7' {
        InModuleScope WinUpdateAll {
            Mock Get-Command {
                [pscustomobject]@{ Name = 'pwsh'; Source = 'C:\Tools\pwsh.exe'; CommandType = 'Application' }
            }
            $dir = Join-Path $TestDrive 'sc-ps7'
            New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -PowerShell '7' -Confirm:$false
        }
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $TestDrive 'sc-ps7\x.lnk'))
        $lnk.TargetPath | Should -Be 'C:\Tools\pwsh.exe'
    }

    It '-WhatIf shows the executable that would be used' {
        InModuleScope WinUpdateAll {
            Mock Get-Command {
                [pscustomobject]@{ Name = 'pwsh'; Source = 'C:\Tools\pwsh.exe'; CommandType = 'Application' }
            }
            $script:InfoLines = New-Object System.Collections.ArrayList
            Mock Write-Info { param($Text) [void]$script:InfoLines.Add($Text) }
            New-WinUpdateAllShortcut -Path (Join-Path $TestDrive 'sc-whatif') `
                                      -Name 'x.lnk' -PowerShell '7' -WhatIf
            ($script:InfoLines -join "`n") | Should -Match 'C:\\Tools\\pwsh\.exe'
        }
    }

    It 'creates nothing and throws when 7 is asked for but pwsh.exe is missing' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { $null }
            Mock Test-Path { $false }
            $dir = Join-Path $TestDrive 'sc-missing'
            { New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -PowerShell '7' -Confirm:$false } |
                Should -Throw '*pwsh.exe*'
            Test-Path -LiteralPath $dir | Should -BeFalse
        }
    }

    It 'honours the powershell config key when the parameter is absent' {
        InModuleScope WinUpdateAll {
            Mock Get-Command {
                [pscustomobject]@{ Name = 'pwsh'; Source = 'C:\Tools\pwsh.exe'; CommandType = 'Application' }
            }
            Mock Read-WinUpdateAllConfig {
                [ordered]@{ powershell = '7' }
            }
            $dir = Join-Path $TestDrive 'sc-config'
            New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -Confirm:$false
        }
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $TestDrive 'sc-config\x.lnk'))
        $lnk.TargetPath | Should -Be 'C:\Tools\pwsh.exe'
    }

    It 'lets the parameter win over the config key' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { $null }
            Mock Read-WinUpdateAllConfig {
                [ordered]@{ powershell = '7' }
            }
            $dir = Join-Path $TestDrive 'sc-override'
            New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -PowerShell '5.1' -Confirm:$false
        }
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $TestDrive 'sc-override\x.lnk'))
        $lnk.TargetPath | Should -Match 'WindowsPowerShell'
    }
}

Describe 'Register-WinUpdateAllTask -PowerShell' {

    It 'uses pwsh.exe for -PowerShell 7' {
        InModuleScope WinUpdateAll {
            $script:TaskExe = $null
            Mock Test-WinUpdateAllElevated { $true }
            Mock Get-Command {
                [pscustomobject]@{ Name = 'pwsh'; Source = 'C:\Tools\pwsh.exe'; CommandType = 'Application' }
            }
            Mock New-ScheduledTaskAction {
                param($Execute, $Argument)
                $null = $Argument
                $script:TaskExe = $Execute
            }
            Mock New-ScheduledTaskTrigger { }
            Mock New-ScheduledTaskSettingsSet { }
            Mock New-ScheduledTaskPrincipal { }
            Mock Register-ScheduledTask { }
            try {
                Register-WinUpdateAllTask -TaskName 'WinUpdateAll-Test' `
                    -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json" -PowerShell '7'
            }
            catch { }
            $script:TaskExe | Should -Be 'C:\Tools\pwsh.exe'
        }
    }

    It 'refuses 7 with a localized error and registers nothing' {
        InModuleScope WinUpdateAll {
            Mock Test-WinUpdateAllElevated { $true }
            Mock Get-Command { $null }
            Mock Test-Path { $false }
            Mock New-ScheduledTaskAction { }
            Mock New-ScheduledTaskTrigger { }
            Mock New-ScheduledTaskSettingsSet { }
            Mock New-ScheduledTaskPrincipal { }
            Mock Register-ScheduledTask { }
            { Register-WinUpdateAllTask -TaskName 'WinUpdateAll-Test' `
                -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json" -PowerShell '7' } |
                Should -Throw '*pwsh.exe*'
            Should -Invoke New-ScheduledTaskAction -Times 0 -Exactly
        }
    }
}

Describe 'powershell and checkForUpdate config keys' {

    It 'defaults to powershell 5.1 and update check on' {
        $cfg = Get-WinUpdateAllConfig
        $cfg.PowerShell | Should -Be '5.1'
        $cfg.CheckForUpdate | Should -BeTrue
    }

    It 'Set-WinUpdateAllConfig accepts and prints the new keys' {
        $out = Set-WinUpdateAllConfig -PowerShell '7' -CheckForUpdate:$false -WhatIf 6>&1 | Out-String
        $out | Should -Match '"powershell"\s*:\s*"7"'
        $out | Should -Match '"checkForUpdate"\s*:\s*false'
    }

    It 'Set-WinUpdateAllConfig rejects a bad PowerShell value' {
        { Set-WinUpdateAllConfig -PowerShell '6' } | Should -Throw
    }
}

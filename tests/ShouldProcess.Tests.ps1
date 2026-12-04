BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'ShouldProcess support' {

    It 'New-WinUpdateAllShortcut -WhatIf does not create the target directory' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ('wua-sc-' + [guid]::NewGuid().ToString('N'))
            try {
                New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -WhatIf
                Test-Path -LiteralPath $dir | Should -BeFalse
            }
            finally {
                Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'New-WinUpdateAllShortcut honors a session-wide boolean WhatIfPreference' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ('wua-sc-' + [guid]::NewGuid().ToString('N'))
            $saved = $WhatIfPreference
            try {
                $WhatIfPreference = $true
                New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk'
                Test-Path -LiteralPath (Join-Path $dir 'x.lnk') | Should -BeFalse
            }
            finally {
                $WhatIfPreference = $saved
                Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'Set-WinUpdateAllConfig honors a session-wide boolean WhatIfPreference' {
        InModuleScope WinUpdateAll {
            $path = Get-WinUpdateAllConfigPath
            $hadFile = Test-Path -LiteralPath $path
            $backup = $null
            if ($hadFile) { $backup = [IO.File]::ReadAllBytes($path) }
            $saved = $WhatIfPreference
            try {
                $WhatIfPreference = $true
                Set-WinUpdateAllConfig -SkipStore:$true
                if ($hadFile) {
                    [IO.File]::ReadAllBytes($path) | Should -Be $backup
                }
                else {
                    Test-Path -LiteralPath $path | Should -BeFalse
                }
            }
            finally {
                $WhatIfPreference = $saved
                if (-not $hadFile) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
                elseif ($null -ne $backup) { [IO.File]::WriteAllBytes($path, $backup) }
            }
        }
    }

    It 'Register-WinUpdateAllTask -WhatIf does not call the ScheduledTasks cmdlets' {
        InModuleScope WinUpdateAll {
            $script:TaskCmdletsCalled = $false
            foreach ($c in @('New-ScheduledTaskAction', 'New-ScheduledTaskTrigger',
                             'New-ScheduledTaskSettingsSet', 'New-ScheduledTaskPrincipal',
                             'Register-ScheduledTask')) {
                Mock $c { $script:TaskCmdletsCalled = $true }
            }
            Register-WinUpdateAllTask -TaskName 'WinUpdateAll-Test' -At '2030-01-01 03:00' -WhatIf
            $script:TaskCmdletsCalled | Should -BeFalse
        }
    }

    It 'Unregister-WinUpdateAllTask honors a session-wide boolean WhatIfPreference' {
        InModuleScope WinUpdateAll {
            Mock Get-ScheduledTask {
                [pscustomobject]@{ TaskName = 'WinUpdateAll-Test' }
            }
            $script:UnregisterCalled = $false
            Mock Unregister-ScheduledTask { $script:UnregisterCalled = $true }
            $saved = $WhatIfPreference
            try {
                $WhatIfPreference = $true
                Unregister-WinUpdateAllTask -TaskName 'WinUpdateAll-Test'
                $script:UnregisterCalled | Should -BeFalse
            }
            finally {
                $WhatIfPreference = $saved
            }
        }
    }
}

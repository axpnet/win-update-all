BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Gallery version folder module root' {

    BeforeAll {
        # A Gallery install lives in <...>\Modules\WinUpdateAll\<version>:
        # two fake installs prove that importing the version-less parent
        # folder picks the highest version.
        $script:moduleDir = Join-Path $PSScriptRoot '..\WinUpdateAll'
        $script:vfRoot    = Join-Path ([IO.Path]::GetTempPath()) ('wua-vf-' + [guid]::NewGuid().ToString('N'))
        $script:vfModule  = Join-Path $script:vfRoot 'Modules\WinUpdateAll'
        foreach ($v in @('0.2.0', '9.9.9')) {
            $dst = Join-Path $script:vfModule $v
            $null = New-Item -ItemType Directory -Path $dst -Force
            Copy-Item -Path (Join-Path $script:moduleDir '*') -Destination $dst -Recurse -Force
            $psd1 = Join-Path $dst 'WinUpdateAll.psd1'
            $txt  = [IO.File]::ReadAllText($psd1)
            $txt  = $txt -replace "ModuleVersion\s*=\s*'[^']*'", "ModuleVersion        = '$v'"
            [IO.File]::WriteAllText($psd1, $txt, (New-Object System.Text.UTF8Encoding($false)))
        }
        $env:WUA_VF_MODULE = $script:vfModule
    }

    AfterAll {
        Remove-Item -LiteralPath $script:vfRoot -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item Env:WUA_VF_MODULE -ErrorAction SilentlyContinue
    }

    It 'imports the highest installed version from the version-less folder on both shells' {
        $target = "Import-Module -Name '$($script:vfModule -replace "'", "''")'; (Get-Module WinUpdateAll).Version.ToString()"
        foreach ($exe in @('powershell.exe', 'pwsh')) {
            $out = & $exe -NoProfile -Command $target 2>$null
            "$out".Trim() | Should -Be '9.9.9'
        }
    }

    It 'shortcut imports the version-less module folder when the root is a version folder' {
        InModuleScope WinUpdateAll {
            $savedRoot  = $script:ModuleRoot
            $savedLocal = $env:LOCALAPPDATA
            try {
                $script:ModuleRoot = "$env:WUA_VF_MODULE\9.9.9"
                $env:LOCALAPPDATA  = Join-Path $TestDrive 'localappdata'
                $lnkDir = Join-Path $TestDrive 'shortcut-vf'
                New-WinUpdateAllShortcut -Path $lnkDir -Name 'x.lnk' -Confirm:$false

                $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $lnkDir 'x.lnk'))
                $lnk.Arguments | Should -Not -Match '9\.9\.9'
                $lnk.Arguments | Should -Match ([regex]::Escape($env:WUA_VF_MODULE))
                $expectedIcon = Join-Path $env:LOCALAPPDATA 'WinUpdateAll\WinUpdateAll.ico'
                $lnk.IconLocation | Should -Be "$expectedIcon,0"
                Test-Path -LiteralPath $expectedIcon | Should -BeTrue
                $lnk.WorkingDirectory | Should -Be $HOME
            }
            finally {
                $script:ModuleRoot = $savedRoot
                $env:LOCALAPPDATA  = $savedLocal
            }
        }
    }

    It 'shortcut keeps the .psd1 path when the root is not a version folder' {
        InModuleScope WinUpdateAll {
            $savedRoot  = $script:ModuleRoot
            $savedLocal = $env:LOCALAPPDATA
            try {
                $script:ModuleRoot = $env:WUA_VF_MODULE
                $env:LOCALAPPDATA  = Join-Path $TestDrive 'localappdata-plain'
                $lnkDir = Join-Path $TestDrive 'shortcut-plain'
                New-WinUpdateAllShortcut -Path $lnkDir -Name 'x.lnk' -Confirm:$false

                $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $lnkDir 'x.lnk'))
                $lnk.Arguments | Should -Match 'WinUpdateAll\.psd1'
            }
            finally {
                $script:ModuleRoot = $savedRoot
                $env:LOCALAPPDATA  = $savedLocal
            }
        }
    }

    It 'shortcut -WhatIf copies no icon' {
        InModuleScope WinUpdateAll {
            $savedRoot  = $script:ModuleRoot
            $savedLocal = $env:LOCALAPPDATA
            try {
                $script:ModuleRoot = "$env:WUA_VF_MODULE\9.9.9"
                $env:LOCALAPPDATA  = Join-Path $TestDrive 'localappdata-whatif'
                New-WinUpdateAllShortcut -Path (Join-Path $TestDrive 'shortcut-whatif') `
                                          -Name 'x.lnk' -WhatIf
                Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'WinUpdateAll') | Should -BeFalse
            }
            finally {
                $script:ModuleRoot = $savedRoot
                $env:LOCALAPPDATA  = $savedLocal
            }
        }
    }

    It 'task action imports the version-less module folder when the root is a version folder' {
        InModuleScope WinUpdateAll {
            $savedRoot = $script:ModuleRoot
            $script:TaskArgument = $null
            try {
                $script:ModuleRoot = "$env:WUA_VF_MODULE\9.9.9"
                Mock Test-WinUpdateAllElevated { $true }
                Mock New-ScheduledTaskAction {
                    param($Argument)
                    $script:TaskArgument = $Argument
                }
                Mock New-ScheduledTaskTrigger { }
                Mock New-ScheduledTaskSettingsSet { }
                Mock New-ScheduledTaskPrincipal { }
                Mock Register-ScheduledTask { }

                # Register-ScheduledTask validates its parameters even when
                # mocked, so the call may throw after the action was built:
                # the captured argument is what matters.
                try {
                    Register-WinUpdateAllTask -TaskName 'WinUpdateAll-Test' `
                        -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json"
                }
                catch { }

                $script:TaskArgument | Should -Not -Match '9\.9\.9'
                $script:TaskArgument | Should -Match ([regex]::Escape($env:WUA_VF_MODULE))
            }
            finally {
                $script:ModuleRoot = $savedRoot
            }
        }
    }

    It 'task action keeps the .psd1 path when the root is not a version folder' {
        InModuleScope WinUpdateAll {
            $savedRoot = $script:ModuleRoot
            $script:TaskArgument = $null
            try {
                $script:ModuleRoot = $env:WUA_VF_MODULE
                Mock Test-WinUpdateAllElevated { $true }
                Mock New-ScheduledTaskAction {
                    param($Argument)
                    $script:TaskArgument = $Argument
                }
                Mock New-ScheduledTaskTrigger { }
                Mock New-ScheduledTaskSettingsSet { }
                Mock New-ScheduledTaskPrincipal { }
                Mock Register-ScheduledTask { }

                try {
                    Register-WinUpdateAllTask -TaskName 'WinUpdateAll-Test' `
                        -At '2030-01-01 03:00' -ReportPath "$TestDrive\r.json"
                }
                catch { }

                $script:TaskArgument | Should -Match 'WinUpdateAll\.psd1'
            }
            finally {
                $script:ModuleRoot = $savedRoot
            }
        }
    }
}

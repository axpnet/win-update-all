BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Invoke-WinUpdateAllSelfElevate command line' {

    It 'emits each array parameter once and escapes apostrophes' {
        InModuleScope WinUpdateAll {
            $script:CapturedArgs = $null
            Mock Start-Process {
                param($FilePath, $Verb, $ArgumentList)
                $null = $FilePath, $Verb
                $script:CapturedArgs = $ArgumentList
            }

            $ok = Invoke-WinUpdateAllSelfElevate -BoundParameters @{
                Auto     = [switch]$true
                Exclude  = @('Vendor.A', "O'Brien.App")
                Language = 'it-IT'
            }

            $ok | Should -BeTrue
            $cmdArg = @($script:CapturedArgs)[-1]
            $cmdArg | Should -Match "-Exclude 'Vendor\.A','O''Brien\.App'"
            $cmdArg | Should -Not -Match "-Exclude 'Vendor\.A' -Exclude"
            $cmdArg | Should -Match "-Language 'it-IT'"
            $cmdArg | Should -Match '-Auto(\s|"|$)'
        }
    }

    It 'resolves a relative ReportPath against the caller location' {
        InModuleScope WinUpdateAll {
            $script:CapturedArgs = $null
            Mock Start-Process {
                param($FilePath, $Verb, $ArgumentList)
                $null = $FilePath, $Verb
                $script:CapturedArgs = $ArgumentList
            }

            $ok = Invoke-WinUpdateAllSelfElevate -BoundParameters @{
                Auto       = [switch]$true
                ReportPath = 'reports\run.json'
            }

            $ok | Should -BeTrue
            $cmdArg = @($script:CapturedArgs)[-1]
            if ($cmdArg -match "-ReportPath '([^']*)'") {
                $resolved = $Matches[1].Replace("''", "'")
                [IO.Path]::IsPathRooted($resolved) | Should -BeTrue
                $resolved | Should -Match 'reports\\run\.json$'
            }
            else {
                throw 'ReportPath argument not found in the relaunch command'
            }
        }
    }

    It 'produces a command line that parses without errors' {
        InModuleScope WinUpdateAll {
            $script:CapturedArgs = $null
            Mock Start-Process {
                param($FilePath, $Verb, $ArgumentList)
                $null = $FilePath, $Verb
                $script:CapturedArgs = $ArgumentList
            }

            $ok = Invoke-WinUpdateAllSelfElevate -BoundParameters @{
                Auto       = [switch]$true
                Exclude    = @('Vendor.A', 'Vendor.B')
                ExcludeKB  = @('KB1111111', '2222222')
                ReportPath = 'reports\run.json'
                Quiet      = [switch]$true
            }

            $ok | Should -BeTrue
            $cmdArg = ([string](@($script:CapturedArgs)[-1])).Trim('"')
            $cmdArg | Should -Match "-ExcludeKB 'KB1111111','2222222'"
            $tokens = $null
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput(
                $cmdArg, [ref]$tokens, [ref]$errors)
            @($errors).Count | Should -Be 0
        }
    }
}

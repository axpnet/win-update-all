BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Invoke-WuPhase search error handling' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $true
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = [ordered]@{}
            $script:Report         = [ordered]@{}
            $script:RunFailed      = $false
            $script:RunAborted     = $false
            $script:RebootNeeded   = $false
            $script:UsoStarted     = $false
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet        = $false
            $script:QuietBuffer  = New-Object System.Collections.ArrayList
            $script:PhaseData    = $null
            $script:Report       = $null
            $script:RunFailed    = $null
            $script:RunAborted   = $null
            $script:RebootNeeded = $null
            $script:UsoStarted   = $null
        }
    }

    It 'reports the search error only under -CheckOnly (no UsoClient scan)' {
        InModuleScope WinUpdateAll {
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @(); Status = @(); TimedOut = $false
                    Error = 'COM exception'; Seconds = 1 }
            }
            Mock Start-Process { $script:UsoStarted = $true }

            Invoke-WuPhase -CheckOnly -Auto

            $script:UsoStarted | Should -BeFalse
            $script:Report[$script:Strings['Report.Wu']] |
                Should -Be $script:Strings['Wu.SearchErrorReport']
            $script:RunFailed | Should -BeTrue
        }
    }

    It 'reports the search error only under -WhatIf (no UsoClient scan)' {
        InModuleScope WinUpdateAll {
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @(); Status = @(); TimedOut = $false
                    Error = 'COM exception'; Seconds = 1 }
            }
            Mock Start-Process { $script:UsoStarted = $true }

            Invoke-WuPhase -WhatIf -Auto

            $script:UsoStarted | Should -BeFalse
            $script:Report[$script:Strings['Report.Wu']] |
                Should -Be $script:Strings['Wu.SearchErrorReport']
        }
    }

    It 'still falls back to UsoClient on a normal run' {
        InModuleScope WinUpdateAll {
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @(); Status = @(); TimedOut = $false
                    Error = 'COM exception'; Seconds = 1 }
            }
            Mock Start-Process { $script:UsoStarted = $true }

            Invoke-WuPhase -Auto

            $script:UsoStarted | Should -BeTrue
            $script:Report[$script:Strings['Report.Wu']] |
                Should -Be $script:Strings['Wu.FallbackReport']
        }
    }
}

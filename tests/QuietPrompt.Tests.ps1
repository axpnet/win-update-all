BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Quiet mode prompt lists' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $true
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = [ordered]@{}
            $script:Report         = [ordered]@{}
            $script:RunFailed      = $false
            $script:RunAborted     = $false
            $script:HostLines      = New-Object System.Collections.ArrayList
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $false
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:PhaseData   = $null
            $script:Report      = $null
            $script:HostLines   = $null
        }
    }

    It 'prints the winget list on the console under -Quiet when a prompt will be shown' {
        InModuleScope WinUpdateAll {
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline)
                $null = $ForegroundColor, $NoNewline
                [void]$script:HostLines.Add([string]$Object)
            }
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @('ok'); Status = @()
                    TimedOut = $false; Error = $null; Seconds = 0 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Lines = @('PKG ROW LINE')
                    Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                    Backend = 'text' }
            }
            Mock Confirm-Action { param($Question, $DefaultNo, $CheckOnly, $Auto, $WhatIf) $false }

            Invoke-WingetPhase

            ($script:QuietBuffer -join "`n") | Should -Not -Match 'PKG ROW LINE'
            ($script:HostLines -join "`n")    | Should -Match 'PKG ROW LINE'
        }
    }

    It 'keeps the winget list in the buffer under -Quiet -Auto (no prompt)' {
        InModuleScope WinUpdateAll {
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline)
                $null = $ForegroundColor, $NoNewline
                [void]$script:HostLines.Add([string]$Object)
            }
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @('ok'); Status = @()
                    TimedOut = $false; Error = $null; Seconds = 0 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Lines = @('PKG ROW LINE')
                    Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                    Backend = 'text' }
            }

            Invoke-WingetPhase -Auto

            ($script:QuietBuffer -join "`n") | Should -Match 'PKG ROW LINE'
            ($script:HostLines -join "`n")    | Should -Not -Match 'PKG ROW LINE'
        }
    }

    It 'prints the Windows Update list on the console under -Quiet when a prompt will be shown' {
        InModuleScope WinUpdateAll {
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline)
                $null = $ForegroundColor, $NoNewline
                [void]$script:HostLines.Add([string]$Object)
            }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @([pscustomobject]@{
                        Title = 'WU TITLE LINE'; UpdateID = 'id-1'
                        IsDriver = $false; IsUpgrade = $false; Kind = 'normal'
                        KB = 'KB1'; SizeMB = 10; Downloaded = $false })
                    Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }
            Mock Confirm-Action { param($Question, $DefaultNo, $CheckOnly, $Auto, $WhatIf) $false }

            Invoke-WuPhase

            ($script:QuietBuffer -join "`n") | Should -Not -Match 'WU TITLE LINE'
            ($script:HostLines -join "`n")    | Should -Match 'WU TITLE LINE'
        }
    }

    It 'keeps the Windows Update list in the buffer under -Quiet -Auto (no prompt)' {
        InModuleScope WinUpdateAll {
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline)
                $null = $ForegroundColor, $NoNewline
                [void]$script:HostLines.Add([string]$Object)
            }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                [pscustomobject]@{
                    Output = @([pscustomobject]@{
                        Title = 'WU TITLE LINE'; UpdateID = 'id-1'
                        IsDriver = $false; IsUpgrade = $false; Kind = 'normal'
                        KB = 'KB1'; SizeMB = 10; Downloaded = $false })
                    Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -Auto

            ($script:QuietBuffer -join "`n") | Should -Match 'WU TITLE LINE'
            ($script:HostLines -join "`n")    | Should -Not -Match 'WU TITLE LINE'
        }
    }
}

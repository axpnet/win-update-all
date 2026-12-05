BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Test-WingetTechMismatch' {

    It 'matches the English phrase' {
        InModuleScope WinUpdateAll {
            Test-WingetTechMismatch -Status @('The package uses a different install technology') | Should -BeTrue
        }
    }

    It 'matches the Italian phrase' {
        InModuleScope WinUpdateAll {
            Test-WingetTechMismatch -Status @('Il pacchetto usa una tecnologia di installazione diversa') | Should -BeTrue
        }
    }

    It 'matches the German phrase' {
        InModuleScope WinUpdateAll {
            Test-WingetTechMismatch -Status @('Das Paket verwendet eine unterschiedliche Installationstechnologie') | Should -BeTrue
        }
    }

    It 'matches the French phrase' {
        InModuleScope WinUpdateAll {
            Test-WingetTechMismatch -Status @("Le package utilise une technologie d'installation differente") | Should -BeTrue
        }
    }

    It 'does not match unrelated text' {
        InModuleScope WinUpdateAll {
            Test-WingetTechMismatch -Status @('Package not found') | Should -BeFalse
            Test-WingetTechMismatch -Status @('') | Should -BeFalse
            Test-WingetTechMismatch -Status @() | Should -BeFalse
        }
    }
}

Describe 'Invoke-WingetPhase leftover reporting' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $true
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = [ordered]@{}
            $script:Report         = [ordered]@{}
            $script:RunFailed      = $false
            $script:RunAborted     = $false
            $script:UpgradeJobRan  = $false
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $false
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:PhaseData   = $null
            $script:Report      = $null
            $script:UpgradeJobRan = $null
        }
    }

    It 'prints real uninstall/install commands with ids when tech mismatch is declared' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes)
                $null = $Work, $ArgumentList, $LimitMinutes
                if ($Label -eq 'winget upgrade') {
                    $script:UpgradeJobRan = $true
                    [pscustomobject]@{
                        Output = @(); Status = @("Package 'Vendor.App' uses a different install technology")
                        TimedOut = $false; Error = $null; Seconds = 1 }
                } else {
                    [pscustomobject]@{
                        Output = @('ok'); Status = @(); TimedOut = $false; Error = $null; Seconds = 0 }
                }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Lines = @('header', 'sep')
                    Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                }
            }

            Invoke-WingetPhase -Auto

            $text = ($script:QuietBuffer -join "`n")
            $text | Should -Match 'winget uninstall --id Vendor\.App --exact'
            $text | Should -Match 'winget install --id Vendor\.App --exact'
            $text | Should -Not -Match '--uninstall-previous'
            @($script:PhaseData['Winget'].Packages | Where-Object Result -eq 'left-behind').Count | Should -Be 1
        }
    }

    It 'prints only the generic <id> placeholder when tech mismatch is not declared' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes
                [pscustomobject]@{
                    Output = @(); Status = @('Some other status line')
                    TimedOut = $false; Error = $null; Seconds = 1 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Lines = @('header', 'sep')
                    Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                }
            }

            Invoke-WingetPhase -Auto

            $text = ($script:QuietBuffer -join "`n")
            $text | Should -Not -Match 'winget (un)?install --id Vendor\.App'
            $text | Should -Match 'winget uninstall --id <id> --exact'
            $text | Should -Match 'winget install --id <id> --exact'
            $text | Should -Not -Match '--uninstall-previous'
        }
    }

    It 'upgrades the scanned packages one by one when exclusions are present' {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:PhaseData   = [ordered]@{}
            $script:Report      = [ordered]@{}
            $script:RunFailed   = $false
            $script:RunAborted  = $false
            $script:UpgradeWork = $null
            $script:UpgradeArgs = $null
            try {
                Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
                Mock Invoke-Watched {
                    param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                    $null = $LimitMinutes, $HeartbeatSeconds
                    if ($Label -eq 'winget upgrade') {
                        $script:UpgradeWork = $Work
                        $script:UpgradeArgs = $ArgumentList
                    }
                    [pscustomobject]@{
                        Output = @('ok'); Status = @()
                        TimedOut = $false; Error = $null; Seconds = 0 }
                }
                Mock Get-WingetUpgradable {
                    param($Source, $Exclude, $Backend)
                    $null = $Source, $Backend
                    $rows = @(
                        [pscustomobject]@{ Name = 'Keep App';  Id = 'Vendor.Keep'; From = '1.0'; To = '2.0'; Source = '' }
                        [pscustomobject]@{ Name = 'Skip App';  Id = 'Vendor.Skip'; From = '1.0'; To = '2.0'; Source = '' })
                    $rows = @($rows | Where-Object { $Exclude -notcontains $_.Id })
                    [pscustomobject]@{ Lines = @('header'); Rows = $rows; Backend = 'text' }
                }

                Invoke-WingetPhase -Auto -Exclude 'Vendor.Skip'

                $workText = $script:UpgradeWork.ToString()
                $workText | Should -Not -Match '--all'
                $workText | Should -Match '--id'
                $workText | Should -Match '--exact'
                $ids = @($script:UpgradeArgs)[0]
                @($ids) | Should -Contain 'Vendor.Keep'
                @($ids) | Should -Not -Contain 'Vendor.Skip'
            }
            finally {
                $script:Quiet       = $false
                $script:QuietBuffer = New-Object System.Collections.ArrayList
                $script:PhaseData   = $null
                $script:Report      = $null
                $script:UpgradeWork = $null
                $script:UpgradeArgs = $null
            }
        }
    }

    It 'still uses winget upgrade --all when there are no exclusions' {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:PhaseData   = [ordered]@{}
            $script:Report      = [ordered]@{}
            $script:RunFailed   = $false
            $script:RunAborted  = $false
            $script:UpgradeWork = $null
            $script:UpgradeArgs = $null
            try {
                Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
                Mock Invoke-Watched {
                    param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                    $null = $LimitMinutes, $HeartbeatSeconds
                    if ($Label -eq 'winget upgrade') {
                        $script:UpgradeWork = $Work
                        $script:UpgradeArgs = $ArgumentList
                    }
                    [pscustomobject]@{
                        Output = @('ok'); Status = @()
                        TimedOut = $false; Error = $null; Seconds = 0 }
                }
                Mock Get-WingetUpgradable {
                    param($Source, $Exclude, $Backend)
                    $null = $Source, $Exclude, $Backend
                    [pscustomobject]@{
                        Lines = @('header')
                        Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                        Backend = 'text' }
                }

                Invoke-WingetPhase -Auto

                $script:UpgradeWork.ToString() | Should -Match '--all'
                $script:UpgradeArgs | Should -BeNullOrEmpty
            }
            finally {
                $script:Quiet       = $false
                $script:QuietBuffer = New-Object System.Collections.ArrayList
                $script:PhaseData   = $null
                $script:Report      = $null
                $script:UpgradeWork = $null
                $script:UpgradeArgs = $null
            }
        }
    }

    It 'records would-update results under WhatIf without running the upgrade job' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes)
                $null = $Work, $ArgumentList, $LimitMinutes
                if ($Label -eq 'winget upgrade') { $script:UpgradeJobRan = $true }
                [pscustomobject]@{
                    Output = @('ok'); Status = @(); TimedOut = $false; Error = $null; Seconds = 0 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Lines = @('header', 'sep')
                    Rows  = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                }
            }

            Invoke-WingetPhase -WhatIf

            @($script:PhaseData['Winget'].Packages | Where-Object Result -eq 'would-update').Count | Should -Be 1
            $script:UpgradeJobRan | Should -BeFalse
        }
    }
}


Describe 'Invoke-WingetPhase with zero parsed upgrades' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $false
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = [ordered]@{}
            $script:Report         = [ordered]@{}
            $script:RunFailed      = $false
            $script:RunAborted     = $false
            $script:HostLines      = New-Object System.Collections.ArrayList
            $script:SavedStrings   = $script:Strings
            Set-WinUpdateAllCulture -Culture 'en-US'
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $false
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:PhaseData   = $null
            $script:Report      = $null
            $script:HostLines   = $null
            $script:Strings     = $script:SavedStrings
        }
    }

    It 'keeps winget "nothing found" output off the console but in the log buffer' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes
                [pscustomobject]@{
                    Output = @('ok'); Status = @(); TimedOut = $false; Error = $null; Seconds = 0 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Backend = 'text'
                    Lines   = @('Nome      Id          Versione')
                    Rows    = @()
                }
            }
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline, $Separator)
                $null = $ForegroundColor, $NoNewline, $Separator
                [void]$script:HostLines.Add("$Object")
            }

            Invoke-WingetPhase -Auto

            $console = ($script:HostLines -join "`n")
            $console | Should -Not -Match 'Nome'
            $console | Should -Match 'No updates available'
            # the raw lines are kept for the log file
            ($script:QuietBuffer -join "`n") | Should -Match 'Nome'
            $script:Report[$script:Strings['Report.AppWinget']] |
                Should -Be $script:Strings['Report.UpToDate']
        }
    }

    It 'still echoes the raw table when packages were parsed' {
        InModuleScope WinUpdateAll {
            Mock Get-Command { [pscustomobject]@{ Name = 'winget.exe' } }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes
                [pscustomobject]@{
                    Output = @('ok'); Status = @(); TimedOut = $false; Error = $null; Seconds = 0 }
            }
            Mock Get-WingetUpgradable {
                param($Source, $Exclude, $Backend)
                $null = $Source, $Exclude, $Backend
                [pscustomobject]@{
                    Backend = 'text'
                    Lines   = @('Nome      Id          Versione')
                    Rows    = @([pscustomobject]@{ Name = 'Vendor App'; Id = 'Vendor.App'; From = '1.0'; To = '2.0'; Source = '' })
                }
            }
            Mock Write-Host {
                param($Object, $ForegroundColor, $NoNewline, $Separator)
                $null = $ForegroundColor, $NoNewline, $Separator
                [void]$script:HostLines.Add("$Object")
            }

            Invoke-WingetPhase -WhatIf

            ($script:HostLines -join "`n") | Should -Match 'Nome'
        }
    }
}
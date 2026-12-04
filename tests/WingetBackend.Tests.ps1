BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Get-WingetClientUpgradable' {

    It 'maps Get-WinGetPackage output to the shared row shape' {
        InModuleScope WinUpdateAll {
            Mock Get-Module { [pscustomobject]@{ Name = 'Microsoft.WinGet.Client'; Path = 'x' } }
            Mock Import-Module { }
            # Get-WinGetPackage only exists when Microsoft.WinGet.Client is
            # installed; define a stand-in in the module session state.
            function Get-WinGetPackage {
                [CmdletBinding()] param($Source, $AcceptSourceAgreements)
                $null = $Source, $AcceptSourceAgreements
                @(
                    [pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; InstalledVersion = '2.40';
                                       IsUpdateAvailable = $true; Source = 'winget';
                                       AvailableVersions = @('2.47', '2.46') },
                    [pscustomobject]@{ Name = 'Old App'; Id = 'Old.App'; InstalledVersion = '1.0';
                                       IsUpdateAvailable = $false; Source = 'winget';
                                       AvailableVersions = @('2.0') },
                    [pscustomobject]@{ Name = 'Store App'; Id = 'Store.App'; InstalledVersion = '1.0';
                                       IsUpdateAvailable = $true; Source = 'msstore';
                                       AvailableVersions = @('2.0') }
                )
            }
            try {
                $r = Get-WingetClientUpgradable -Source 'winget'
                $null -ne $r | Should -BeTrue
                @($r.Rows).Count | Should -Be 1
                $row = @($r.Rows)[0]
                $row.Name   | Should -Be 'Git'
                $row.Id     | Should -Be 'Git.Git'
                $row.From   | Should -Be '2.40'
                $row.To     | Should -Be '2.47'
                $row.Source | Should -Be 'winget'
            }
            finally {
                Remove-Item -LiteralPath Function:\Get-WinGetPackage -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'returns an empty row set when nothing is upgradable' {
        InModuleScope WinUpdateAll {
            Mock Get-Module { [pscustomobject]@{ Name = 'Microsoft.WinGet.Client'; Path = 'x' } }
            Mock Import-Module { }
            function Get-WinGetPackage { [CmdletBinding()] param($Source, $AcceptSourceAgreements) $null = $Source, $AcceptSourceAgreements; @() }
            try {
                $r = Get-WingetClientUpgradable -Source 'winget'
                $null -ne $r | Should -BeTrue
                @($r.Rows).Count | Should -Be 0
            }
            finally {
                Remove-Item -LiteralPath Function:\Get-WinGetPackage -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'returns $null when Microsoft.WinGet.Client is not installed' {
        InModuleScope WinUpdateAll {
            Mock Get-Module { $null }
            $null -eq (Get-WingetClientUpgradable -Source 'winget') | Should -BeTrue
        }
    }

    It 'propagates Get-WinGetPackage failures to the caller' {
        InModuleScope WinUpdateAll {
            Mock Get-Module { [pscustomobject]@{ Name = 'Microsoft.WinGet.Client'; Path = 'x' } }
            Mock Import-Module { }
            function Get-WinGetPackage { [CmdletBinding()] param($Source, $AcceptSourceAgreements) $null = $Source, $AcceptSourceAgreements; throw 'engine exploded' }
            try {
                { Get-WingetClientUpgradable -Source 'winget' } | Should -Throw
            }
            finally {
                Remove-Item -LiteralPath Function:\Get-WinGetPackage -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe 'Get-WingetUpgradable backend selection' {

    It 'uses the client backend and reports it' {
        InModuleScope WinUpdateAll {
            Mock Get-WingetClientUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; From = '1'; To = '2'; Source = 'winget' }) }
            }
            Mock Get-WingetTextUpgradable { throw 'text backend must not run' }
            $r = Get-WingetUpgradable -Backend client
            $r.Backend | Should -Be 'client'
            @($r.Rows).Count | Should -Be 1
            @($r.Lines).Count | Should -Be 1
        }
    }

    It 'falls back to the text backend when the client module is missing' {
        InModuleScope WinUpdateAll {
            Mock Get-WingetClientUpgradable { $null }
            Mock Get-WingetTextUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Lines = @('raw'); Rows = @([pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; From = '1'; To = '2'; Source = $null }) }
            }
            $r = Get-WingetUpgradable -Backend auto
            $r.Backend | Should -Be 'text'
            @($r.Rows).Count | Should -Be 1
        }
    }

    It 'falls back to the text backend when the client module throws' {
        InModuleScope WinUpdateAll {
            Mock Get-WingetClientUpgradable { throw 'boom' }
            Mock Get-WingetTextUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Lines = @('raw'); Rows = @([pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; From = '1'; To = '2'; Source = $null }) }
            }
            $r = Get-WingetUpgradable -Backend auto
            $r.Backend | Should -Be 'text'
            @($r.Rows).Count | Should -Be 1
        }
    }

    It 'never calls the client backend when text is forced' {
        InModuleScope WinUpdateAll {
            $script:clientCalled = $false
            Mock Get-WingetClientUpgradable { $script:clientCalled = $true; [pscustomobject]@{ Rows = @() } }
            Mock Get-WingetTextUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Lines = @(); Rows = @() }
            }
            $r = Get-WingetUpgradable -Backend text
            $r.Backend | Should -Be 'text'
            $script:clientCalled | Should -BeFalse
        }
    }

    It 'applies -Exclude to the client backend rows' {
        InModuleScope WinUpdateAll {
            Mock Get-WingetClientUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Rows = @(
                    [pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; From = '1'; To = '2'; Source = 'winget' },
                    [pscustomobject]@{ Name = 'Zip'; Id = '7zip.7zip'; From = '1'; To = '2'; Source = 'winget' }) }
            }
            $r = Get-WingetUpgradable -Backend client -Exclude 'Git.Git'
            @($r.Rows).Count | Should -Be 1
            @($r.Rows)[0].Id | Should -Be '7zip.7zip'
        }
    }

    It 'applies -Exclude to the text backend rows' {
        InModuleScope WinUpdateAll {
            Mock Get-WingetClientUpgradable { $null }
            Mock Get-WingetTextUpgradable {
                param($Source)
                $null = $Source
                [pscustomobject]@{ Lines = @('raw'); Rows = @(
                    [pscustomobject]@{ Name = 'Git'; Id = 'Git.Git'; From = '1'; To = '2'; Source = $null },
                    [pscustomobject]@{ Name = 'Zip'; Id = '7zip.7zip'; From = '1'; To = '2'; Source = $null }) }
            }
            $r = Get-WingetUpgradable -Backend text -Exclude 'Git.Git'
            $r.Backend | Should -Be 'text'
            @($r.Rows).Count | Should -Be 1
            @($r.Rows)[0].Id | Should -Be '7zip.7zip'
        }
    }
}

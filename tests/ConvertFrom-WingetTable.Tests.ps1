BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'ConvertFrom-WingetTable' {

    It 'parses a table with the Source column (English header)' {
        InModuleScope WinUpdateAll {
            $dir   = Join-Path $PSScriptRoot 'fixtures'
            $lines = Get-Content -LiteralPath (Join-Path $dir 'winget-upgrade-en-source.txt')
            $rows  = @(ConvertFrom-WingetTable -Lines $lines)
            $rows.Count | Should -Be 4
            @($rows.Id) | Should -Be @('7zip.7zip', 'Microsoft.VisualStudioCode', 'Git.Git', 'winget-font.ExampleFont')
            ($rows | Where-Object Id -eq 'winget-font.ExampleFont').Name | Should -Be 'Example Font'
        }
    }

    It 'parses a table without the Source column (English header)' {
        InModuleScope WinUpdateAll {
            $dir   = Join-Path $PSScriptRoot 'fixtures'
            $lines = Get-Content -LiteralPath (Join-Path $dir 'winget-upgrade-en-nosource.txt')
            $rows  = @(ConvertFrom-WingetTable -Lines $lines)
            $rows.Count | Should -Be 4
            @($rows.Id) | Should -Be @('7zip.7zip', 'Microsoft.VisualStudioCode', 'Git.Git', 'winget-font.ExampleFont')
        }
    }

    It 'parses a table with the Source column (Italian header)' {
        InModuleScope WinUpdateAll {
            $dir   = Join-Path $PSScriptRoot 'fixtures'
            $lines = Get-Content -LiteralPath (Join-Path $dir 'winget-upgrade-it-source.txt')
            $rows  = @(ConvertFrom-WingetTable -Lines $lines)
            $rows.Count | Should -Be 4
            @($rows.Id) | Should -Be @('7zip.7zip', 'Microsoft.VisualStudioCode', 'Git.Git', 'winget-font.ExampleFont')
        }
    }

    It 'parses a table without the Source column (Italian header)' {
        InModuleScope WinUpdateAll {
            $dir   = Join-Path $PSScriptRoot 'fixtures'
            $lines = Get-Content -LiteralPath (Join-Path $dir 'winget-upgrade-it-nosource.txt')
            $rows  = @(ConvertFrom-WingetTable -Lines $lines)
            $rows.Count | Should -Be 4
            @($rows.Id) | Should -Be @('7zip.7zip', 'Microsoft.VisualStudioCode', 'Git.Git', 'winget-font.ExampleFont')
        }
    }

    It 'keeps a row whose available version contains a space and angle brackets' {
        InModuleScope WinUpdateAll {
            $dir   = Join-Path $PSScriptRoot 'fixtures'
            $lines = Get-Content -LiteralPath (Join-Path $dir 'winget-upgrade-en-source.txt')
            $rows  = @(ConvertFrom-WingetTable -Lines $lines)
            $rows | Where-Object Id -eq '7zip.7zip' | Should -Not -BeNullOrEmpty
        }
    }

    It 'returns no rows when the table separator is missing' {
        InModuleScope WinUpdateAll {
            $rows = @(ConvertFrom-WingetTable -Lines @('Name  Id  Version  Available  Source', 'no separator here'))
            $rows.Count | Should -Be 0
        }
    }

    It 'returns no rows for empty input' {
        InModuleScope WinUpdateAll {
            $rows = @(ConvertFrom-WingetTable -Lines @())
            $rows.Count | Should -Be 0
        }
    }
}

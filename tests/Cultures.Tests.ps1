BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
    $script:moduleRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\WinUpdateAll')).Path
    $script:cultures = @(Get-ChildItem -LiteralPath $script:moduleRoot -Directory |
        Where-Object { Test-Path (Join-Path $_.FullName 'WinUpdateAll.Strings.psd1') } |
        ForEach-Object Name | Sort-Object)
}

Describe 'String table parity' {

    It 'has the six expected cultures' {
        $script:cultures | Should -Be @('de-DE', 'en-US', 'es-ES', 'fr-FR', 'it-IT', 'pt-BR')
    }

    It 'every culture has exactly the en-US keys' {
        $en = Import-LocalizedData -BaseDirectory $script:moduleRoot -FileName 'WinUpdateAll.Strings' -UICulture 'en-US'
        $expected = @($en.Keys | Sort-Object)
        foreach ($culture in $script:cultures | Where-Object { $_ -ne 'en-US' }) {
            $table = Import-LocalizedData -BaseDirectory $script:moduleRoot -FileName 'WinUpdateAll.Strings' -UICulture $culture
            $actual = @($table.Keys | Sort-Object)
            $missing = @($expected | Where-Object { $actual -notcontains $_ })
            $extra   = @($actual   | Where-Object { $expected -notcontains $_ })
            $missing.Count | Should -Be 0 -Because "$culture missing: $($missing -join ', ')"
            $extra.Count   | Should -Be 0 -Because "$culture extra: $($extra -join ', ')"
        }
    }

    It 'every culture has the same {n} placeholders per key' {
        $en = Import-LocalizedData -BaseDirectory $script:moduleRoot -FileName 'WinUpdateAll.Strings' -UICulture 'en-US'
        foreach ($culture in $script:cultures | Where-Object { $_ -ne 'en-US' }) {
            $table = Import-LocalizedData -BaseDirectory $script:moduleRoot -FileName 'WinUpdateAll.Strings' -UICulture $culture
            foreach ($key in $en.Keys) {
                $enPh = @([regex]::Matches([string]$en[$key], '\{\d+\}') | ForEach-Object Value | Sort-Object)
                $cuPh = @([regex]::Matches([string]$table[$key], '\{\d+\}') | ForEach-Object Value | Sort-Object)
                ($enPh -join ',') | Should -Be ($cuPh -join ',') -Because "$culture/$key mismatch"
            }
        }
    }
}

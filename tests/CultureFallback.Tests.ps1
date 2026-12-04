BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
    $script:moduleDir = Join-Path $PSScriptRoot '..\WinUpdateAll'
}

Describe 'language fallback' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:savedStrings = $script:Strings
            $script:savedCulture = $script:CultureName
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Strings      = $script:savedStrings
            $script:CultureName  = $script:savedCulture
        }
    }

    It 'resolves de-AT to the shipped de-DE table' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'de-AT'
            $script:CultureName | Should -Be 'de-DE'
            $expected = (Import-LocalizedData -BaseDirectory $script:ModuleRoot `
                         -FileName 'WinUpdateAll.Strings.psd1' -UICulture 'de-DE')
            $script:Strings['Ui.ModeCheckOnly'] | Should -Be $expected['Ui.ModeCheckOnly']
        }
    }

    It 'resolves pt-PT to the shipped pt-BR table' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'pt-PT'
            $script:CultureName | Should -Be 'pt-BR'
        }
    }

    It 'resolves fr-CA to the shipped fr-FR table' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'fr-CA'
            $script:CultureName | Should -Be 'fr-FR'
        }
    }

    It 'resolves a neutral language name to the same-language table' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'de'
            $script:CultureName | Should -Be 'de-DE'
        }
    }

    It 'still falls back to en-US when no table shares the language' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'xx-YY'
            $script:CultureName | Should -Be 'en-US'
        }
    }

    It 'keeps exact matches working' {
        InModuleScope WinUpdateAll {
            Set-WinUpdateAllCulture -Culture 'it-IT'
            $script:CultureName | Should -Be 'it-IT'
        }
    }

    It 'exposes the resolver used at import time' {
        InModuleScope WinUpdateAll {
            { Resolve-WinUpdateAllCultureTable -Name 'de-AT' } | Should -Not -Throw
            Resolve-WinUpdateAllCultureTable -Name 'de-AT' | Should -Be 'de-DE'
            Resolve-WinUpdateAllCultureTable -Name 'pt-PT' | Should -Be 'pt-BR'
            Resolve-WinUpdateAllCultureTable -Name 'en-GB' | Should -Be 'en-US'
            Resolve-WinUpdateAllCultureTable -Name 'xx-YY' | Should -Be 'en-US'
        }
    }

    It 'module import uses the same resolver' {
        $psm1 = Get-Content -LiteralPath (Join-Path $script:moduleDir 'WinUpdateAll.psm1') -Raw
        $psm1 | Should -Match 'Resolve-WinUpdateAllCultureTable'
    }
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Read-WinUpdateAllConfig' {

    It 'returns $null when the file does not exist' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            Read-WinUpdateAllConfig -Path $path | Should -BeNullOrEmpty
        }
    }

    It 'parses a valid JSON config' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            '{"exclude":["A.B"],"skipDefender":true,"language":"it-IT"}' | Set-Content -LiteralPath $path -Encoding UTF8
            $cfg = Read-WinUpdateAllConfig -Path $path
            @($cfg['exclude']) | Should -Be @('A.B')
            $cfg['skipDefender'] | Should -BeTrue
            $cfg['language'] | Should -Be 'it-IT'
            Remove-Item -LiteralPath $path -Force
        }
    }

    It 'throws on malformed JSON' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            'not json {' | Set-Content -LiteralPath $path -Encoding UTF8
            { Read-WinUpdateAllConfig -Path $path } | Should -Throw
            Remove-Item -LiteralPath $path -Force
        }
    }

    It 'throws on unknown keys' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            '{"bogusKey":1}' | Set-Content -LiteralPath $path -Encoding UTF8
            { Read-WinUpdateAllConfig -Path $path } | Should -Throw '*bogusKey*'
            Remove-Item -LiteralPath $path -Force
        }
    }
}

Describe 'Get-WinUpdateAllConfig / Set-WinUpdateAllConfig' {

    It 'returns the default config when none exists' {
        $cfg = Get-WinUpdateAllConfig
        @($cfg.Exclude)              | Should -BeNullOrEmpty
        $cfg.SkipDrivers             | Should -BeFalse
        $cfg.IncludeFeatureUpdates   | Should -BeFalse
        $cfg.SkipStore               | Should -BeFalse
        $cfg.SkipDefender            | Should -BeFalse
        $cfg.LogRetention            | Should -Be 15
        $cfg.Language                | Should -BeNullOrEmpty
        $cfg.Path                    | Should -Not -BeNullOrEmpty
    }

    It 'Set-WinUpdateAllConfig -WhatIf prints JSON without writing the file' {
        $out = Set-WinUpdateAllConfig -SkipDefender:$true -WhatIf 6>&1 | Out-String
        $out | Should -Match '"skipDefender"\s*:\s*true'
        Test-Path (Join-Path $env:APPDATA 'WinUpdateAll\config.json') | Should -BeFalse
    }

    It 'Set-WinUpdateAllConfig rejects a bad LogRetention' {
        { Set-WinUpdateAllConfig -LogRetention 0 } | Should -Throw '*LogRetention*'
    }

    It 'Set-WinUpdateAllConfig -Clear -WhatIf does not throw' {
        { Set-WinUpdateAllConfig -Clear -WhatIf } | Should -Not -Throw
    }
}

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
            '{"exclude":["A.B"],"skipDefender":true,"language":"it-IT","checkForUpdate":false,"powershell":"7"}' |
                Set-Content -LiteralPath $path -Encoding UTF8
            $cfg = Read-WinUpdateAllConfig -Path $path
            @($cfg['exclude']) | Should -Be @('A.B')
            $cfg['skipDefender'] | Should -BeTrue
            $cfg['language'] | Should -Be 'it-IT'
            $cfg['checkForUpdate'] | Should -BeFalse
            $cfg['powershell'] | Should -Be '7'
            Remove-Item -LiteralPath $path -Force
        }
    }

    It 'parses the excludeKB array' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            '{"excludeKB":["KB5034441","5030001"]}' | Set-Content -LiteralPath $path -Encoding UTF8
            $cfg = Read-WinUpdateAllConfig -Path $path
            @($cfg['excludeKB']) | Should -Be @('KB5034441', '5030001')
            Remove-Item -LiteralPath $path -Force
        }
    }

    It 'defaults excludeKB to an empty array' {
        InModuleScope WinUpdateAll {
            $path = Join-Path ([IO.Path]::GetTempPath()) ('wua-cfg-' + [guid]::NewGuid().ToString('N') + '.json')
            '{"skipStore":true}' | Set-Content -LiteralPath $path -Encoding UTF8
            $cfg = Read-WinUpdateAllConfig -Path $path
            @($cfg['excludeKB']) | Should -BeNullOrEmpty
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
        @($cfg.ExcludeKB)            | Should -BeNullOrEmpty
        $cfg.SkipDrivers             | Should -BeFalse
        $cfg.IncludeFeatureUpdates   | Should -BeFalse
        $cfg.SkipStore               | Should -BeFalse
        $cfg.SkipDefender            | Should -BeFalse
        $cfg.LogRetention            | Should -Be 15
        $cfg.Language                | Should -BeNullOrEmpty
        $cfg.WingetBackend           | Should -Be 'auto'
        $cfg.CheckForUpdate          | Should -BeTrue
        $cfg.PowerShell              | Should -Be '5.1'
        $cfg.Path                    | Should -Not -BeNullOrEmpty
    }

    It 'Set-WinUpdateAllConfig -WhatIf prints JSON without writing the file' {
        $out = Set-WinUpdateAllConfig -SkipDefender:$true -WhatIf 6>&1 | Out-String
        $out | Should -Match '"skipDefender"\s*:\s*true'
        Test-Path (Join-Path $env:APPDATA 'WinUpdateAll\config.json') | Should -BeFalse
    }

    It 'Set-WinUpdateAllConfig -ExcludeKB -WhatIf prints the excludeKB key' {
        $out = Set-WinUpdateAllConfig -ExcludeKB 'KB5034441','5030001' -WhatIf 6>&1 | Out-String
        $out | Should -Match '"excludeKB"\s*:\s*\['
        $out | Should -Match 'KB5034441'
        Test-Path (Join-Path $env:APPDATA 'WinUpdateAll\config.json') | Should -BeFalse
    }

    It 'Set-WinUpdateAllConfig rejects a bad LogRetention' {
        { Set-WinUpdateAllConfig -LogRetention 0 } | Should -Throw '*LogRetention*'
    }

    It 'Set-WinUpdateAllConfig -Clear -WhatIf does not throw' {
        { Set-WinUpdateAllConfig -Clear -WhatIf } | Should -Not -Throw
    }
}

Describe 'Resolve-WinUpdateAllLogRetention' {

    It 'accepts [int] and [long] values of 1 or more' {
        InModuleScope WinUpdateAll {
            Resolve-WinUpdateAllLogRetention -Value ([int]30)  | Should -Be 30
            Resolve-WinUpdateAllLogRetention -Value ([long]30) | Should -Be 30
            Resolve-WinUpdateAllLogRetention -Value ([long]1)  | Should -Be 1
            Resolve-WinUpdateAllLogRetention -Value $null       | Should -Be 15
        }
    }

    It 'warns and falls back to 15 on invalid values' {
        InModuleScope WinUpdateAll {
            $script:Quiet       = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            try {
                Resolve-WinUpdateAllLogRetention -Value 0        | Should -Be 15
                Resolve-WinUpdateAllLogRetention -Value 'thirty' | Should -Be 15
                Resolve-WinUpdateAllLogRetention -Value -4       | Should -Be 15
                Resolve-WinUpdateAllLogRetention -Value 15.5     | Should -Be 15
                @($script:QuietBuffer | Where-Object { $_ -match 'logRetention' }).Count |
                    Should -Be 4
            }
            finally {
                $script:Quiet       = $false
                $script:QuietBuffer = New-Object System.Collections.ArrayList
            }
        }
    }
}

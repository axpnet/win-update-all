BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Resolve-WinUpdateAllPath' {

    It 'resolves a relative path against the current location' {
        InModuleScope WinUpdateAll {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ('wua-path-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $dir -Force
            Push-Location $dir
            try {
                $resolved = Resolve-WinUpdateAllPath -Path 'reports\run.json'
                [IO.Path]::IsPathRooted($resolved) | Should -BeTrue
                $resolved | Should -Match 'reports\\run\.json$'
                Split-Path -Parent $resolved | Should -Be (Join-Path $dir 'reports')
            }
            finally {
                Pop-Location
                Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'keeps an already absolute path unchanged' {
        InModuleScope WinUpdateAll {
            $abs = Join-Path ([IO.Path]::GetTempPath()) 'wua-abs.json'
            Resolve-WinUpdateAllPath -Path $abs | Should -Be $abs
        }
    }
}

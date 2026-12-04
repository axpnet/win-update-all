BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Format-WuHResult' {

    It 'formats every known code as hex plus a localized meaning' {
        InModuleScope WinUpdateAll {
            foreach ($c in @('00000000', '00240006', '8024200B', '80242014',
                             '80240034', '80240020', '8024002E')) {
                $u = [Convert]::ToUInt32($c, 16)
                $h = if ($u -gt [int]::MaxValue) { [int]($u - 4294967296) } else { [int]$u }
                $text = Format-WuHResult -HResult $h
                $text | Should -Match ('^0x' + $c + ' \(.+\)$')
            }
        }
    }

    It 'returns only the hex for an unknown code' {
        InModuleScope WinUpdateAll {
            $u = [Convert]::ToUInt32('80240001', 16)
            $h = if ($u -gt [int]::MaxValue) { [int]($u - 4294967296) } else { [int]$u }
            Format-WuHResult -HResult $h | Should -Be '0x80240001'
        }
    }

    It 'formats zero as a known success code' {
        InModuleScope WinUpdateAll {
            $text = Format-WuHResult -HResult 0
            $text | Should -Match '^0x00000000 \(.+\)$'
        }
    }
}

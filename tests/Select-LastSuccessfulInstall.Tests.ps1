BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Select-LastSuccessfulInstall' {

    It 'returns the first succeeded install in newest-first order' {
        InModuleScope WinUpdateAll {
            $hist = @(
                [pscustomobject]@{ Date = [datetime]'2026-12-04T10:00:00'; Operation = 1; ResultCode = 4 },
                [pscustomobject]@{ Date = [datetime]'2026-12-03T10:00:00'; Operation = 1; ResultCode = 2 },
                [pscustomobject]@{ Date = [datetime]'2026-12-02T10:00:00'; Operation = 1; ResultCode = 2 }
            )
            $sel = Select-LastSuccessfulInstall -History $hist
            $sel | Should -Not -BeNullOrEmpty
            ([datetime]$sel.Date) | Should -Be ([datetime]'2026-12-03T10:00:00')
        }
    }

    It 'skips failed installs and non-install operations' {
        InModuleScope WinUpdateAll {
            $hist = @(
                [pscustomobject]@{ Date = [datetime]'2026-12-04T10:00:00'; Operation = 1; ResultCode = 4 },
                [pscustomobject]@{ Date = [datetime]'2026-12-03T10:00:00'; Operation = 2; ResultCode = 2 },
                [pscustomobject]@{ Date = [datetime]'2026-12-02T10:00:00'; Operation = 1; ResultCode = 2 }
            )
            $sel = Select-LastSuccessfulInstall -History $hist
            ([datetime]$sel.Date) | Should -Be ([datetime]'2026-12-02T10:00:00')
        }
    }

    It 'returns $null when nothing succeeded' {
        InModuleScope WinUpdateAll {
            $hist = @(
                [pscustomobject]@{ Date = [datetime]'2026-12-04T10:00:00'; Operation = 1; ResultCode = 4 },
                [pscustomobject]@{ Date = [datetime]'2026-12-03T10:00:00'; Operation = 2; ResultCode = 2 }
            )
            Select-LastSuccessfulInstall -History $hist | Should -BeNullOrEmpty
        }
    }

    It 'returns $null for empty input' {
        InModuleScope WinUpdateAll {
            Select-LastSuccessfulInstall -History @()   | Should -BeNullOrEmpty
            Select-LastSuccessfulInstall -History $null | Should -BeNullOrEmpty
        }
    }
}

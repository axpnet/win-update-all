BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Invoke-Watched' {

    It 'returns the job output' {
        InModuleScope WinUpdateAll {
            $r = Invoke-Watched -Label 'test job' -Work { 'alpha'; 'beta' }
            $r.TimedOut | Should -BeFalse
            $r.Error     | Should -BeNullOrEmpty
            @($r.Output) | Should -Contain 'alpha'
            @($r.Output) | Should -Contain 'beta'
        }
    }

    It 'collects :: status lines in .Status and not in .Output' {
        InModuleScope WinUpdateAll {
            $r = Invoke-Watched -Label 'status job' -Work {
                '::first status line'
                '::second status line'
                'plain result'
            }
            @($r.Status) | Should -Contain 'first status line'
            @($r.Status) | Should -Contain 'second status line'
            @($r.Status).Count | Should -Be 2
            @($r.Output) | Should -Contain 'plain result'
            @($r.Output) | Should -Not -Contain 'first status line'
        }
    }

    It 'times out on a fractional limit' {
        InModuleScope WinUpdateAll {
            $r = Invoke-Watched -Label 'timeout job' -LimitMinutes 0.05 -Work {
                Start-Sleep -Seconds 60
                'never'
            }
            $r.TimedOut | Should -BeTrue
            $r.Seconds   | Should -BeLessThan 30
        }
    }

    It 'surfaces job errors instead of hanging' {
        InModuleScope WinUpdateAll {
            $r = Invoke-Watched -Label 'failing job' -Work { throw 'boom' }
            $r.TimedOut | Should -BeFalse
            $r.Error     | Should -Not -BeNullOrEmpty
        }
    }

    It 'keeps accented characters in job output' {
        InModuleScope WinUpdateAll {
            # winget writes UTF-8; a job that starts in OEM decodes it badly.
            # Reduced to the core: a two-byte UTF-8 file read by a native
            # command inside a job, compared with the expected character.
            $encFile = Join-Path $env:TEMP ('winupdateall-test-{0}.txt' -f $PID)
            try {
                [IO.File]::WriteAllBytes($encFile, [byte[]](0x6E, 0x6F, 0x6E, 0x20, 0xC3, 0xA8))
                $expected = 'non ' + [char]0xE8
                $r = Invoke-Watched -Label 'encoding job' -ArgumentList @($encFile) -Work {
                    param($p)
                    (cmd /c type "$p") -join ''
                }
                $got = @(@($r.Output | Where-Object { $_ }) + '')[0]
                $got | Should -Be $expected
            }
            finally {
                Remove-Item $encFile -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

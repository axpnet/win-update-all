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

    It 'indents :: status lines and heartbeats like the phase output' {
        InModuleScope WinUpdateAll {
            $savedStrings = $script:Strings
            $script:Quiet = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            try {
                Set-WinUpdateAllCulture -Culture 'en-US'
                $null = Invoke-Watched -Label 'indent job' -HeartbeatSeconds 1 -Work {
                    Start-Sleep -Seconds 2
                    '::hello status'
                    'done'
                }
                $lines = @($script:QuietBuffer | Where-Object { $_ })
                $lines | Should -Contain '       hello status'
                $beats = @($lines | Where-Object { $_ -match 'running for' })
                $beats.Count | Should -BeGreaterThan 0
                foreach ($b in $beats) {
                    $b.StartsWith('       ') | Should -BeTrue -Because "heartbeat not indented: '$b'"
                }
            }
            finally {
                $script:Quiet = $false
                $script:QuietBuffer = New-Object System.Collections.ArrayList
                $script:Strings = $savedStrings
            }
        }
    }

    It 'relays job Write-Progress records and completes the bars' {
        InModuleScope WinUpdateAll {
            $script:ProgressUi = $true
            $script:Quiet      = $false
            $calls = New-Object System.Collections.ArrayList
            Mock Write-Progress {
                param($Activity, $Status, $PercentComplete, $CurrentOperation,
                      $Id, $ParentId, $Completed)
                [void]$calls.Add([pscustomobject]@{
                    Activity = $Activity; Status = $Status
                    PercentComplete = $PercentComplete
                    CurrentOperation = $CurrentOperation
                    Id = $Id; ParentId = $ParentId; Completed = [bool]$Completed })
            }
            try {
                $r = Invoke-Watched -Label 'progress job' -ProgressId 10 `
                                   -ProgressParentId 3 -Work {
                    Write-Progress -Activity 'inner' -Status 'half way' `
                        -PercentComplete 42 -CurrentOperation 'op' -Id 1
                    Start-Sleep -Milliseconds 300
                    Write-Progress -Activity 'inner' -PercentComplete 100 -Id 1
                    'done'
                }
                $r.Error | Should -BeNullOrEmpty
                # Windows PowerShell 5.1 can add its own "preparing modules"
                # progress record to the job before ours; look at ours only.
                $live = @($calls | Where-Object { -not $_.Completed -and $_.Activity -eq 'inner' })
                $live.Count | Should -BeGreaterThan 0
                $live[0].Activity         | Should -Be 'inner'
                $live[0].Status           | Should -Be 'half way'
                $live[0].PercentComplete  | Should -Be 42
                $live[0].CurrentOperation | Should -Be 'op'
                $live[0].Id               | Should -Be 10
                $live[0].ParentId         | Should -Be 3
                @($calls | Where-Object { $_.Completed -and $_.Id -eq 10 }).Count |
                    Should -Be 1
            }
            finally {
                $script:ProgressUi = $null
            }
        }
    }

    It 'does not relay records with activity id 0 (PowerShell own record)' {
        InModuleScope WinUpdateAll {
            $script:ProgressUi = $true
            $script:Quiet      = $false
            $calls = New-Object System.Collections.ArrayList
            Mock Write-Progress {
                param($Activity, $Status, $PercentComplete, $CurrentOperation,
                      $Id, $ParentId, $Completed)
                $null = $Status, $PercentComplete, $CurrentOperation, $ParentId, $Completed
                [void]$calls.Add([pscustomobject]@{ Activity = $Activity; Id = $Id })
            }
            try {
                $r = Invoke-Watched -Label 'zero job' -ProgressId 10 -Work {
                    Write-Progress -Activity 'zero' -PercentComplete 5 -Id 0
                    Write-Progress -Activity 'inner' -PercentComplete 50 -Id 1
                    'done'
                }
                $r.Error | Should -BeNullOrEmpty
                @($calls | Where-Object { $_.Activity -eq 'inner' }).Count |
                    Should -BeGreaterThan 0
                @($calls | Where-Object { $_.Activity -eq 'zero' -or $_.Id -eq 9 }).Count |
                    Should -Be 0
            }
            finally {
                $script:ProgressUi = $null
            }
        }
    }

    It 'reads the job output without Receive-Job (it redraws job progress on PowerShell 7)' {
        InModuleScope WinUpdateAll {
            # On PowerShell 7 Receive-Job draws the job's own progress
            # records on the host, ignoring $ProgressPreference and
            # -ProgressAction: a second copy of every bar, with the job's ids.
            Mock Receive-Job { }
            $r = Invoke-Watched -Label 'no receive' -Work {
                '::status line'
                'value'
            }
            $r.Error  | Should -BeNullOrEmpty
            $r.Output | Should -Be @('value')
            $r.Status | Should -Be @('status line')
            Should -Invoke Receive-Job -Times 0 -Exactly
        }
    }

    It 'draws no bars when progress UI is off or the run is quiet' {
        InModuleScope WinUpdateAll {
            $calls = New-Object System.Collections.ArrayList
            Mock Write-Progress {
                param($Activity, $Status, $PercentComplete, $CurrentOperation,
                      $Id, $ParentId, $Completed)
                $null = $Activity, $Status, $PercentComplete, $CurrentOperation,
                        $Id, $ParentId, $Completed
                [void]$calls.Add($true)
            }
            try {
                $script:ProgressUi = $false
                $null = Invoke-Watched -Label 'off job' -ProgressId 10 -Work {
                    Write-Progress -Activity 'inner' -PercentComplete 10 -Id 1
                    'x'
                }
                $script:ProgressUi = $true
                $script:Quiet      = $true
                $null = Invoke-Watched -Label 'quiet job' -ProgressId 10 -Work {
                    Write-Progress -Activity 'inner' -PercentComplete 10 -Id 1
                    'x'
                }
                $calls.Count | Should -Be 0
            }
            finally {
                $script:ProgressUi = $null
                $script:Quiet      = $false
            }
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

    It 'heartbeat lines are single unpadded lines (newline-terminated by Write-Host)' {
        InModuleScope WinUpdateAll {
            $savedStrings = $script:Strings
            $script:Quiet = $true
            $script:QuietBuffer = New-Object System.Collections.ArrayList
            $script:UiLines = New-Object System.Collections.ArrayList
            try {
                Set-WinUpdateAllCulture -Culture 'en-US'
                Mock Write-Info { param($Text, $Color, $ToConsole)
                    $null = $Color, $ToConsole
                    [void]$script:UiLines.Add($Text) }
                $null = Invoke-Watched -Label 'newline job' -HeartbeatSeconds 0.5 -Work {
                    Start-Sleep -Seconds 2
                    'done'
                }
                $beats = @($script:UiLines | Where-Object { $_ -match 'running for' })
                $beats.Count | Should -BeGreaterThan 0
                foreach ($b in $beats) {
                    # one Write-Info call is one console line: Write-Host ends it
                    # with a real newline and nothing pads it to the buffer width
                    $b | Should -Be $b.TrimEnd()
                    $b | Should -Not -Match '\s{4,}$'
                }
            }
            finally {
                $script:Quiet = $false
                $script:QuietBuffer = New-Object System.Collections.ArrayList
                $script:UiLines = $null
                $script:Strings = $savedStrings
            }
        }
    }
}

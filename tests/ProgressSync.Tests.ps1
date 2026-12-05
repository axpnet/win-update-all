BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Sync-ProgressBar' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:ProgressUi       = $true
            $script:Quiet            = $false
            $script:ProgressRootId   = 1
            $script:ProgressLive     = @{}
            $script:ProgressDirty    = $false
            $script:ProgressLastDraw = [DateTime]::MinValue
            $script:SyncCalls = New-Object System.Collections.ArrayList
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:ProgressUi     = $null
            $script:ProgressRootId = 0
            $script:ProgressLive   = @{}
            $script:ProgressDirty  = $false
        }
    }

    It 'draws the last state of a quick burst again once the burst is over' {
        InModuleScope WinUpdateAll {
            Mock Write-Progress {
                param($Activity, $Status, $PercentComplete, $Id, $ParentId)
                $null = $Activity, $PercentComplete, $ParentId
                [void]$script:SyncCalls.Add([pscustomobject]@{ Id = $Id; Status = $Status })
            }
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'Phase 2' -PercentComplete 25
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'Phase 3' -PercentComplete 50
            # Too soon: PowerShell 7 would drop it as well.
            Sync-ProgressBar
            $script:SyncCalls.Count | Should -Be 2
            $script:ProgressLastDraw = [DateTime]::UtcNow.AddSeconds(-1)
            Sync-ProgressBar
            $script:SyncCalls.Count | Should -Be 3
            $script:SyncCalls[2].Status | Should -Be 'Phase 3'
            # Nothing new since: no further redraw.
            $script:ProgressLastDraw = [DateTime]::UtcNow.AddSeconds(-1)
            Sync-ProgressBar
            $script:SyncCalls.Count | Should -Be 3
        }
    }

    It 'redraws parents before children and forgets completed bars' {
        InModuleScope WinUpdateAll {
            Mock Write-Progress {
                param($Activity, $Status, $Id, $ParentId, [switch]$Completed)
                $null = $Activity, $ParentId
                [void]$script:SyncCalls.Add([pscustomobject]@{ Id = $Id; Status = $Status; Completed = [bool]$Completed })
            }
            Write-ProgressBar -Activity 'Child' -Id 10 -ParentId 1 -Status 'c'
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'r'
            Write-ProgressBar -Activity 'Gone' -Id 20 -ParentId 1 -Status 'g'
            Write-ProgressBar -Activity 'Gone' -Id 20 -ParentId 1 -Completed
            $script:SyncCalls.Clear()
            $script:ProgressLastDraw = [DateTime]::UtcNow.AddSeconds(-1)
            Sync-ProgressBar
            @($script:SyncCalls | ForEach-Object { $_.Id }) | Should -Be @(1, 10)
            # Completing the root forgets everything.
            Write-ProgressBar -Activity 'Run' -Id 1 -Completed
            $script:SyncCalls.Clear()
            $script:ProgressLastDraw = [DateTime]::UtcNow.AddSeconds(-1)
            Sync-ProgressBar
            $script:SyncCalls.Count | Should -Be 0
        }
    }

    It 'stays silent when the progress UI is off' {
        InModuleScope WinUpdateAll {
            Mock Write-Progress { [void]$script:SyncCalls.Add($true) }
            $script:ProgressUi = $false
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'x'
            $script:ProgressLastDraw = [DateTime]::UtcNow.AddSeconds(-1)
            Sync-ProgressBar
            $script:SyncCalls.Count | Should -Be 0
        }
    }

    It 'Invoke-Watched redraws the run bar while a silent job runs' {
        InModuleScope WinUpdateAll {
            Mock Write-Progress {
                param($Activity, $Status, $Id, $ParentId)
                $null = $Activity, $ParentId
                [void]$script:SyncCalls.Add([pscustomobject]@{ Id = $Id; Status = $Status })
            }
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'Phase 2'
            Write-ProgressBar -Activity 'Run' -Id 1 -Status 'Phase 3'
            $null = Invoke-Watched -Label 'silent job' -Work { Start-Sleep -Milliseconds 1500; 'x' }
            @($script:SyncCalls | Where-Object { $_.Id -eq 1 -and $_.Status -eq 'Phase 3' }).Count |
                Should -BeGreaterThan 1
        }
    }
}

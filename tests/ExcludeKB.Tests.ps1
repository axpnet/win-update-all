BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Resolve-WinUpdateAllExcludeKB' {

    It 'normalizes KB5034441, kb5034441 and 5034441 to upper-case KB form' {
        InModuleScope WinUpdateAll {
            $r = Resolve-WinUpdateAllExcludeKB -Value @('KB5034441', 'kb5034441', '5034441')
            @($r) | Should -Be @('KB5034441', 'KB5034441', 'KB5034441')
        }
    }

    It 'rejects values that are not a KB number' {
        InModuleScope WinUpdateAll {
            { Resolve-WinUpdateAllExcludeKB -Value @('KBABC') } | Should -Throw '*KBABC*'
            { Resolve-WinUpdateAllExcludeKB -Value @('update-2024') } | Should -Throw '*update-2024*'
        }
    }

    It 'returns an empty array for empty input' {
        InModuleScope WinUpdateAll {
            @(Resolve-WinUpdateAllExcludeKB -Value @()) | Should -BeNullOrEmpty
        }
    }
}

Describe 'Invoke-WuPhase -ExcludeKB' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $true
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = [ordered]@{}
            $script:Report         = [ordered]@{}
            $script:RunFailed      = $false
            $script:RunAborted     = $false
            $script:RebootNeeded   = $false
            $script:InstallIds     = $null
            $script:WuMapUpdate    = $null
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet        = $false
            $script:QuietBuffer  = New-Object System.Collections.ArrayList
            $script:PhaseData    = $null
            $script:Report       = $null
            $script:RunFailed    = $null
            $script:RunAborted   = $null
            $script:RebootNeeded = $null
            $script:InstallIds   = $null
            $script:WuMapUpdate  = $null
        }
    }

    It 'never selects an excluded KB and marks its entry excluded' {
        InModuleScope WinUpdateAll {
            $updates = @(
                [pscustomobject]@{ Title = 'Cumulative Update KB1111111'; UpdateID = 'id-1'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = 'KB1111111'; SizeMB = 10; Downloaded = $false },
                [pscustomobject]@{ Title = 'Bad Update KB2222222';        UpdateID = 'id-2'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = 'KB2222222'; SizeMB = 10; Downloaded = $false },
                [pscustomobject]@{ Title = 'Driver KB3333333';            UpdateID = 'id-3'; IsDriver = $true;  IsUpgrade = $false; Kind = 'driver'; KB = 'KB3333333'; SizeMB = 5;  Downloaded = $false }
            )
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Work, $LimitMinutes, $HeartbeatSeconds
                if ($Label -eq 'Windows Update search') {
                    return [pscustomobject]@{ Output = $updates; Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
                }
                $script:InstallIds = @($ArgumentList[0])
                $per = foreach ($id in $script:InstallIds) {
                    [pscustomobject]@{ Title = "t-$id"; UpdateID = $id; ResultCode = 2; HResult = 0 }
                }
                return [pscustomobject]@{
                    Output = @([pscustomobject]@{
                        Phase = 'done'; Overall = 0; Reboot = $false
                        Count = $script:InstallIds.Count; Per = @($per) })
                    Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -Auto -ExcludeKB @('kb2222222', '3333333')

            # the install job must only ever see the selected UpdateIDs
            @($script:InstallIds) | Should -Be @('id-1')
            $entries = @($script:PhaseData['WindowsUpdate'].Entries)
            ($entries | Where-Object KB -eq 'KB1111111').Result  | Should -Be 'installed'
            ($entries | Where-Object KB -eq 'KB2222222').Result  | Should -Be 'excluded'
            ($entries | Where-Object KB -eq 'KB3333333').Result  | Should -Be 'excluded'
            $expected = [regex]::Escape(($script:Strings['Wu.ExcludeKBFmt'] -replace '\{0\}', 'Bad Update KB2222222'))
            @($script:QuietBuffer | Where-Object { $_ -match $expected }).Count | Should -Be 1
        }
    }

    It 'excludes a feature update KB even with -IncludeFeatureUpdates' {
        InModuleScope WinUpdateAll {
            $updates = @(
                [pscustomobject]@{ Title = 'Feature update KB4444444'; UpdateID = 'id-f'; IsDriver = $false; IsUpgrade = $true; Kind = 'feature'; KB = 'KB4444444'; SizeMB = 100; Downloaded = $false },
                [pscustomobject]@{ Title = 'Normal KB5555555';        UpdateID = 'id-n'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal';  KB = 'KB5555555'; SizeMB = 10;  Downloaded = $false }
            )
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Work, $LimitMinutes, $HeartbeatSeconds
                if ($Label -eq 'Windows Update search') {
                    return [pscustomobject]@{ Output = $updates; Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
                }
                $script:InstallIds = @($ArgumentList[0])
                $per = foreach ($id in $script:InstallIds) {
                    [pscustomobject]@{ Title = "t-$id"; UpdateID = $id; ResultCode = 2; HResult = 0 }
                }
                return [pscustomobject]@{
                    Output = @([pscustomobject]@{
                        Phase = 'done'; Overall = 0; Reboot = $false
                        Count = $script:InstallIds.Count; Per = @($per) })
                    Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -Auto -IncludeFeatureUpdates -ExcludeKB 'KB4444444'

            @($script:InstallIds) | Should -Be @('id-n')
            $entries = @($script:PhaseData['WindowsUpdate'].Entries)
            ($entries | Where-Object KB -eq 'KB4444444').Result | Should -Be 'excluded'
            ($entries | Where-Object KB -eq 'KB5555555').Result | Should -Be 'installed'
        }
    }

    It 'marks excluded updates as excluded under -WhatIf' {
        InModuleScope WinUpdateAll {
            $updates = @(
                [pscustomobject]@{ Title = 'Normal KB1111111'; UpdateID = 'id-1'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = 'KB1111111'; SizeMB = 10; Downloaded = $false },
                [pscustomobject]@{ Title = 'Bad KB2222222';   UpdateID = 'id-2'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = 'KB2222222'; SizeMB = 10; Downloaded = $false }
            )
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                return [pscustomobject]@{ Output = $updates; Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -WhatIf -Auto -ExcludeKB 'KB2222222'

            $entries = @($script:PhaseData['WindowsUpdate'].Entries)
            ($entries | Where-Object KB -eq 'KB1111111').Result | Should -Be 'would-install'
            ($entries | Where-Object KB -eq 'KB2222222').Result | Should -Be 'excluded'
        }
    }

    It 'reports excluded instead of skipped when nothing else is selected' {
        InModuleScope WinUpdateAll {
            $updates = @(
                [pscustomobject]@{ Title = 'Only KB2222222'; UpdateID = 'id-2'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = 'KB2222222'; SizeMB = 10; Downloaded = $false }
            )
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds
                return [pscustomobject]@{ Output = $updates; Status = @(); TimedOut = $false; Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -Auto -ExcludeKB 'KB2222222'

            $entries = @($script:PhaseData['WindowsUpdate'].Entries)
            ($entries | Where-Object KB -eq 'KB2222222').Result | Should -Be 'excluded'
            $script:PhaseData['WindowsUpdate'].Status | Should -Be 'nothing-selected'
        }
    }

    It 'reads the KB from KBArticleIDs when the title carries none' {
        InModuleScope WinUpdateAll {
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $Label, $Work, $LimitMinutes, $HeartbeatSeconds
                if ($Label -eq 'Windows Update search') {
                    # the job receives the mapper as source text
                    $script:WuMapUpdate = [scriptblock]::Create([string]$ArgumentList[2])
                }
                return [pscustomobject]@{
                    Output = @(); Status = @(); TimedOut = $false
                    Error = $null; Seconds = 1 }
            }

            Invoke-WuPhase -CheckOnly -Auto
            $script:WuMapUpdate | Should -Not -BeNullOrEmpty

            $fake = {
                param($title, $kbIds)
                [pscustomobject]@{
                    Title          = $title
                    UpdateID       = 'id-kb'
                    Identity       = [pscustomobject]@{ UpdateID = 'id-kb' }
                    Type           = 1
                    Categories     = [pscustomobject]@{ Count = 0 }
                    KBArticleIDs   = $kbIds
                    MaxDownloadSize = 10MB
                    IsDownloaded   = $false
                }
            }
            $catId = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'

            # KB only in the metadata: the title has no KBnnnn at all
            $e1 = & $script:WuMapUpdate (& $fake 'Cumulative update without a KB' '987654, 111222') $catId
            $e1.KB | Should -Be 'KB987654'

            # metadata wins over a different KB in the title
            $e2 = & $script:WuMapUpdate (& $fake 'Update KB5555555' '7777777') $catId
            $e2.KB | Should -Be 'KB7777777'

            # no metadata: fall back to the title regex
            $e3 = & $script:WuMapUpdate (& $fake 'Update KB5555555' '') $catId
            $e3.KB | Should -Be 'KB5555555'

            # neither: empty
            $e4 = & $script:WuMapUpdate (& $fake 'Update without any KB' $null) $catId
            $e4.KB | Should -Be ''

            # localized title: digits before the KB marker
            $e5 = & $script:WuMapUpdate (& $fake "Aggiornamento dell'intelligence per Microsoft Defender Antivirus -2267602 KB (versione 1.463.621.0)" '') $catId
            $e5.KB | Should -Be 'KB2267602'
        }
    }

    It 'runs the real search job body in a separate process (Start-Job)' {
        # Regression: a scriptblock passed through Start-Job -ArgumentList
        # arrives as a string, and the job then tried to run its whole
        # source as a command name. Run the real job body with a fake
        # Windows Update session, in a real job.
        InModuleScope WinUpdateAll {
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds)
                $null = $LimitMinutes, $HeartbeatSeconds
                if ($Label -eq 'Windows Update search') {
                    $script:WuWork = $Work
                    $script:WuArgs = $ArgumentList
                }
                return [pscustomobject]@{
                    Output = @(); Status = @(); TimedOut = $false
                    Error = $null; Seconds = 1 }
            }
            Invoke-WuPhase -CheckOnly -Auto

            $fakeSession = {
                # Shadows the cmdlet inside the test job only, to hand the
                # real job body a fake Windows Update session.
                function New-Object {
                    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '')]
                    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
                    param([string]$ComObject)
                    $null = $ComObject
                    $mk = {
                        param($title, $id, $minSize, $maxSize, $cats = @())
                        $catList = @($cats | ForEach-Object {
                            [pscustomobject]@{ CategoryID = $_ } })
                        $catsObj = [pscustomobject]@{ Count = $catList.Count; List = $catList }
                        $catsObj | Add-Member -MemberType ScriptMethod -Name Item `
                            -Value { param($i) $this.List[$i] }
                        [pscustomobject]@{
                            Title           = $title
                            Identity        = [pscustomobject]@{ UpdateID = $id }
                            Type            = 1
                            Categories      = $catsObj
                            KBArticleIDs    = ''
                            MaxDownloadSize = $maxSize
                            MinDownloadSize = $minSize
                            IsDownloaded    = $false
                        }
                    }
                    # "Definition Updates" classification: Windows reports
                    # MinDownloadSize = 0 for it, so no size can be shown
                    $defCat = 'e0789628-ce08-4437-be74-2495b842f43b'
                    $updList = @(
                        # KB only at the end of a localized (Italian) title;
                        # MinDownloadSize is the real download, MaxDownloadSize
                        # the full 1478.4 MB package
                        (& $mk "Aggiornamento dell'intelligence sulla sicurezza per Microsoft Defender Antivirus -2267602 KB (versione 1.463.621.0) - Canale corrente (Generico)" 'id-it' 4MB 1478.4MB),
                        # KB glued to the letters, English title
                        (& $mk 'Security Intelligence Update for Microsoft Defender Antivirus - KB2267602 (Version 1.463.621.0)' 'id-en' 0 200MB),
                        # KB separated from the letters by a space
                        (& $mk 'Security Intelligence Update for Microsoft Defender Antivirus - KB 3355443 (Version 1.463.621.0)' 'id-en2' 0 10MB),
                        # no KB anywhere
                        (& $mk 'Aggiornamento cumulativo per Windows' 'id-none' 0 10MB),
                        # a version number and a size, but no KB
                        (& $mk 'Aggiornamento (versione 1.463.621.0) - 1478.4 MB' 'id-ver' 0 10MB),
                        # a definition update: Min 0 must hide the 1.5 GB Max
                        (& $mk 'Security intelligence update for Microsoft Defender Antivirus' 'id-def' 0 1.5GB $defCat)
                    )
                    $updates = [pscustomobject]@{ Count = $updList.Count; List = $updList }
                    $updates | Add-Member -MemberType ScriptMethod -Name Item -Value { param($i) $this.List[$i] }
                    $result = [pscustomobject]@{ Updates = $updates }
                    $searcher = [pscustomobject]@{ Result = $result }
                    $searcher | Add-Member -MemberType ScriptMethod -Name Search -Value { param($q) $null = $q; $this.Result }
                    $session = [pscustomobject]@{ ClientApplicationID = ''; Searcher = $searcher }
                    $session | Add-Member -MemberType ScriptMethod -Name CreateUpdateSearcher -Value { $this.Searcher }
                    $session
                }
            }
            $job = Start-Job -InitializationScript $fakeSession -ScriptBlock $script:WuWork `
                             -ArgumentList $script:WuArgs
            try {
                $out = @(Receive-Job -Job $job -Wait -ErrorAction Stop)
            }
            finally {
                Remove-Job -Job $job -Force
            }
            $out.Count | Should -Be 6
            $out[0].KB | Should -Be 'KB2267602'
            $out[0].UpdateID | Should -Be 'id-it'
            $out[1].KB | Should -Be 'KB2267602'
            $out[1].UpdateID | Should -Be 'id-en'
            $out[2].KB | Should -Be 'KB3355443'
            $out[2].UpdateID | Should -Be 'id-en2'
            $out[3].KB | Should -Be ''
            $out[3].UpdateID | Should -Be 'id-none'
            $out[4].KB | Should -Be ''
            $out[4].UpdateID | Should -Be 'id-ver'
            $out[5].UpdateID | Should -Be 'id-def'
            # MinDownloadSize wins when reported; MaxDownloadSize otherwise,
            # except Definition Updates with Min 0 which report no size
            $out[0].SizeMB | Should -Be 4
            $out[1].SizeMB | Should -Be 200
            $out[2].SizeMB | Should -Be 10
            $out[5].SizeMB | Should -Be 0
        }
    }

    It 'throws a localized error on an invalid KB before searching' {
        InModuleScope WinUpdateAll {
            $script:Searched = $false
            Mock Invoke-Watched { $script:Searched = $true }
            { Invoke-WuPhase -Auto -ExcludeKB 'bogus' } | Should -Throw '*bogus*'
            $script:Searched | Should -BeFalse
        }
    }
}

Describe 'Invoke-WinUpdateAll -ExcludeKB plumbing' {

    BeforeEach {
        InModuleScope WinUpdateAll {
            $script:WuArgs = $null
            $script:Cfg    = $null
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:WuArgs = $null
            $script:Cfg    = $null
        }
    }

    It 'passes normalized -ExcludeKB to the Windows Update phase' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { }
            Mock Invoke-StorePhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { $null }
            Mock Invoke-WuPhase {
                param($CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                      $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                      $PendingReboot, $ExcludeKB)
                $null = $CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                       $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                       $PendingReboot
                $script:WuArgs = @($ExcludeKB)
            }

            $null = Invoke-WinUpdateAll -WhatIf -Auto -ExcludeKB @('kb1111111', '2222222')
            @($script:WuArgs) | Should -Be @('KB1111111', 'KB2222222')
        }
    }

    It 'uses the excludeKB config key when the parameter is absent' {
        InModuleScope WinUpdateAll {
            $script:Cfg = [ordered]@{
                exclude = @(); excludeKB = @('5030001'); skipDrivers = $false
                includeFeatureUpdates = $false; skipStore = $false
                skipDefender = $false; logRetention = 15; language = $null
                wingetBackend = 'auto'
            }
            Mock Read-WinUpdateAllConfig { $script:Cfg }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { }
            Mock Invoke-StorePhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { $null }
            Mock Invoke-WuPhase {
                param($CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                      $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                      $PendingReboot, $ExcludeKB)
                $null = $CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                       $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                       $PendingReboot
                $script:WuArgs = @($ExcludeKB)
            }

            $null = Invoke-WinUpdateAll -WhatIf -Auto
            @($script:WuArgs) | Should -Be @('KB5030001')
        }
    }

    It 'lets the parameter win over the excludeKB config key' {
        InModuleScope WinUpdateAll {
            $script:Cfg = [ordered]@{
                exclude = @(); excludeKB = @('5030001'); skipDrivers = $false
                includeFeatureUpdates = $false; skipStore = $false
                skipDefender = $false; logRetention = 15; language = $null
                wingetBackend = 'auto'
            }
            Mock Read-WinUpdateAllConfig { $script:Cfg }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            Mock Get-PendingRebootState {
                [pscustomobject]@{ Blocking = @(); Advisory = @() }
            }
            Mock Invoke-WingetPhase { }
            Mock Invoke-StorePhase { }
            Mock Invoke-DefenderPhase { }
            Mock Get-WinUpdateAllLatestVersion { $null }
            Mock Invoke-WuPhase {
                param($CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                      $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                      $PendingReboot, $ExcludeKB)
                $null = $CheckOnly, $Auto, $SkipWindowsUpdate, $SkipDrivers,
                       $IncludeFeatureUpdates, $IgnorePendingReboot, $WhatIf,
                       $PendingReboot
                $script:WuArgs = @($ExcludeKB)
            }

            $null = Invoke-WinUpdateAll -WhatIf -Auto -ExcludeKB 'KB9999999'
            @($script:WuArgs) | Should -Be @('KB9999999')
        }
    }

    It 'rejects an invalid -ExcludeKB before any phase runs' {
        InModuleScope WinUpdateAll {
            Mock Read-WinUpdateAllConfig { $null }
            Mock Initialize-WinUpdateAllUi { }
            Mock Start-Transcript { }
            Mock Stop-Transcript { }
            $script:PhaseRan = $false
            Mock Invoke-WingetPhase { $script:PhaseRan = $true }
            Mock Invoke-StorePhase { $script:PhaseRan = $true }
            Mock Invoke-WuPhase { $script:PhaseRan = $true }
            Mock Invoke-DefenderPhase { $script:PhaseRan = $true }

            { Invoke-WinUpdateAll -WhatIf -Auto -ExcludeKB 'bogus-kb' } |
                Should -Throw '*bogus-kb*'
            $script:PhaseRan | Should -BeFalse
        }
    }
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Invoke-WuPhase install job progress' {


    BeforeEach {
        InModuleScope WinUpdateAll {
            # Fake WUA object graph, expressed as scriptblock source because the job
            # is a separate process: the last install-job argument is a factory
            # scriptblock and the test swaps it for this one. $env:WUFAKE_MODE
            # 'fallback' makes every Begin* throw, exercising the synchronous path.
            $script:FakeCtx = @'
        $script:WUFAKE = @{}
        $script:WUFAKE.Updates = @(
            [pscustomobject]@{
                Title = 'Update One'
                Identity = [pscustomobject]@{ UpdateID = 'ID-1' }
                EulaAccepted = $true; IsDownloaded = $true; Type = 1 },
            [pscustomobject]@{
                Title = 'Update Two'
                Identity = [pscustomobject]@{ UpdateID = 'ID-2' }
                EulaAccepted = $true; IsDownloaded = $true; Type = 1 }
        )
        $script:WUFAKE.NewColl = {
            $c = [pscustomobject]@{ _items = (New-Object System.Collections.ArrayList) }
            $c | Add-Member ScriptProperty Count { $this._items.Count }
            $c | Add-Member ScriptMethod Add { param($u) $null = $this._items.Add($u) }
            $c | Add-Member ScriptMethod Item { param($i) $this._items[$i] }
            $c
        }
        $script:WUFAKE.SearchResult = [pscustomobject]@{}
        $script:WUFAKE.SearchResult | Add-Member ScriptProperty Updates {
            $c = & $script:WUFAKE.NewColl
            foreach ($u in $script:WUFAKE.Updates) { $null = $c.Add($u) }
            $c
        }
        $script:WUFAKE.MakeJob = {
            param($steps)
            $j = [pscustomobject]@{ _steps = $steps; _pos = 0 }
            $j | Add-Member ScriptProperty IsCompleted { $this._pos -ge $this._steps.Count }
            $j | Add-Member ScriptMethod GetProgress {
                if ($this._pos -ge $this._steps.Count) { return $null }
                $s = $this._steps[$this._pos]; $this._pos += 1; $s
            }
            $j
        }
        $script:WUFAKE.DlSteps = @(
            [pscustomobject]@{ PercentComplete = 25;  CurrentUpdateIndex = 0; CurrentUpdatePercentComplete = 50 },
            [pscustomobject]@{ PercentComplete = 60;  CurrentUpdateIndex = 1; CurrentUpdatePercentComplete = 30 },
            [pscustomobject]@{ PercentComplete = 100; CurrentUpdateIndex = 1; CurrentUpdatePercentComplete = 100 }
        )
        $script:WUFAKE.IlSteps = @(
            [pscustomobject]@{ PercentComplete = 50;  CurrentUpdateIndex = 0; CurrentUpdatePercentComplete = 50 },
            [pscustomobject]@{ PercentComplete = 100; CurrentUpdateIndex = 1; CurrentUpdatePercentComplete = 100 }
        )
        $script:WUFAKE.Downloader = [pscustomobject]@{ Updates = $null; SyncCalls = 0 }
        $script:WUFAKE.Downloader | Add-Member ScriptMethod Download {
            $this.SyncCalls += 1
            [pscustomobject]@{ ResultCode = 1 }
        }
        $script:WUFAKE.Downloader | Add-Member ScriptMethod BeginDownload {
            param($a, $b, $c)
            if ($env:WUFAKE_MODE -eq 'fallback') { throw 'async disabled by test' }
            & $script:WUFAKE.MakeJob $script:WUFAKE.DlSteps
        }
        $script:WUFAKE.Downloader | Add-Member ScriptMethod EndDownload {
            param($j) [pscustomobject]@{ ResultCode = 1 }
        }
        $script:WUFAKE.Searcher = [pscustomobject]@{}
        $script:WUFAKE.Searcher | Add-Member ScriptMethod Search { param($q) $script:WUFAKE.SearchResult }
        $script:WUFAKE.InstallResult = [pscustomobject]@{ ResultCode = 2; RebootRequired = $false }
        $script:WUFAKE.InstallResult | Add-Member ScriptMethod GetUpdateResult {
            param($i) [pscustomobject]@{ ResultCode = 2; HResult = 0 }
        }
        $script:WUFAKE.Installer = [pscustomobject]@{ Updates = $null; IsBusy = $false; SyncCalls = 0 }
        $script:WUFAKE.Installer | Add-Member ScriptMethod Install {
            $this.SyncCalls += 1
            $script:WUFAKE.InstallResult
        }
        $script:WUFAKE.Installer | Add-Member ScriptMethod BeginInstall {
            param($a, $b, $c)
            if ($env:WUFAKE_MODE -eq 'fallback') { throw 'async disabled by test' }
            & $script:WUFAKE.MakeJob $script:WUFAKE.IlSteps
        }
        $script:WUFAKE.Installer | Add-Member ScriptMethod EndInstall {
            param($j) $script:WUFAKE.InstallResult
        }
        $script:WUFAKE.Session = [pscustomobject]@{}
        $script:WUFAKE.Session | Add-Member ScriptMethod CreateUpdateSearcher { $script:WUFAKE.Searcher }
        $script:WUFAKE.Session | Add-Member ScriptMethod CreateUpdateDownloader { $script:WUFAKE.Downloader }
        $script:WUFAKE.Session | Add-Member ScriptMethod CreateUpdateInstaller { $script:WUFAKE.Installer }
        [pscustomobject]@{
            Session       = $script:WUFAKE.Session
            NewCollection = $script:WUFAKE.NewColl
        }
'@

            Set-WinUpdateAllCulture -Culture 'en-US'
            $script:Quiet           = $false
            $script:QuietBuffer     = New-Object System.Collections.ArrayList
            $script:PhaseData       = [ordered]@{}
            $script:Report          = [ordered]@{}
            $script:RunFailed       = $false
            $script:RunAborted      = $false
            $script:RebootNeeded    = $false
            $script:ProgressUi      = $true
            $script:ProgressRootId  = 1
            $script:ProgressCalls   = New-Object System.Collections.ArrayList
            $script:InstallRun      = $null
            $script:FakeFound       = @(
                [pscustomobject]@{ Title = 'Update One'; UpdateID = 'ID-1'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = ''; SizeMB = 1.0; Downloaded = $false },
                [pscustomobject]@{ Title = 'Update Two'; UpdateID = 'ID-2'; IsDriver = $false; IsUpgrade = $false; Kind = 'normal'; KB = ''; SizeMB = 1.0; Downloaded = $false })
            $script:RealWatched     = ${function:Invoke-Watched}

            Mock Write-Progress {
                param($Activity, $Status, $PercentComplete, $CurrentOperation,
                      $Id, $ParentId, $Completed)
                [void]$script:ProgressCalls.Add([pscustomobject]@{
                    Activity = $Activity; Status = $Status
                    PercentComplete = $PercentComplete
                    CurrentOperation = $CurrentOperation
                    Id = $Id; ParentId = $ParentId; Completed = [bool]$Completed })
            }
            Mock Invoke-Watched {
                param($Label, $Work, $ArgumentList, $LimitMinutes, $HeartbeatSeconds,
                      $ProgressId, $ProgressParentId)
                if ($Label -eq 'Windows Update search') {
                    return [pscustomobject]@{
                        Output = $script:FakeFound; Status = @()
                        TimedOut = $false; Error = $null; Seconds = 1 }
                }
                $args2 = @($ArgumentList)
                $args2[$args2.Count - 1] = $script:FakeCtx
                $run = & $script:RealWatched -Label $Label -Work $Work `
                        -ArgumentList $args2 -LimitMinutes $LimitMinutes `
                        -HeartbeatSeconds $HeartbeatSeconds -ProgressId $ProgressId `
                        -ProgressParentId $ProgressParentId
                $script:InstallRun = $run
                return $run
            }
        }
    }

    AfterEach {
        InModuleScope WinUpdateAll {
            $script:Quiet          = $false
            $script:QuietBuffer    = New-Object System.Collections.ArrayList
            $script:PhaseData      = $null
            $script:Report         = $null
            $script:ProgressUi     = $null
            $script:ProgressRootId = 0
            $script:InstallRun     = $null
            $script:FakeFound      = $null
            $script:RealWatched    = $null
            $env:WUFAKE_MODE       = $null
        }
    }

    It 'relays download and install percents from the real job and keeps the result' {
        InModuleScope WinUpdateAll {
            Invoke-WuPhase -Auto

            $run = $script:InstallRun
            $run.TimedOut | Should -BeFalse
            $run.Error     | Should -BeNullOrEmpty
            $res = @($run.Output | Where-Object { $_.Phase }) | Select-Object -First 1
            $res.Phase   | Should -Be 'done'
            $res.Overall | Should -Be 2
            $res.Count   | Should -Be 2
            @($res.Per).Count | Should -Be 2
            # The download result code comes with its name, not bare.
            $run.Status | Should -Contain 'Download finished: in progress (code 1).'

            $dl = @($script:ProgressCalls | Where-Object {
                -not $_.Completed -and $_.Activity -eq 'Downloading updates' })
            $il = @($script:ProgressCalls | Where-Object {
                -not $_.Completed -and $_.Activity -eq 'Installing updates' })
            @($dl.PercentComplete) | Should -Contain 25
            @($dl.PercentComplete) | Should -Contain 60
            @($dl.PercentComplete) | Should -Contain 100
            @($il.PercentComplete) | Should -Contain 50
            @($il.PercentComplete) | Should -Contain 100
            $dl[0].Status | Should -Be '1 of 2: Update One'
            $dl[0].Id     | Should -Be 10
            $dl[0].ParentId | Should -Be 1
            $il[0].Id     | Should -Be 11
            @($dl.CurrentOperation) | Should -Contain '50%'
            @($script:ProgressCalls | Where-Object { $_.Completed -and $_.Id -eq 10 }).Count |
                Should -Be 1
            @($script:ProgressCalls | Where-Object { $_.Completed -and $_.Id -eq 11 }).Count |
                Should -Be 1

            @($script:PhaseData['WindowsUpdate'].Entries |
                Where-Object Result -eq 'installed').Count | Should -Be 2
        }
    }

    It 'falls back to the synchronous calls when the async path cannot start' {
        InModuleScope WinUpdateAll {
            $env:WUFAKE_MODE = 'fallback'
            Invoke-WuPhase -Auto

            $run = $script:InstallRun
            $run.TimedOut | Should -BeFalse
            $run.Error     | Should -BeNullOrEmpty
            $res = @($run.Output | Where-Object { $_.Phase }) | Select-Object -First 1
            $res.Phase   | Should -Be 'done'
            $res.Overall | Should -Be 2
            @($run.Status | Where-Object { $_ -match 'async progress unavailable' }).Count |
                Should -BeGreaterThan 0
            # Windows PowerShell 5.1 can add its own "preparing modules"
            # progress record inside the job; only the WU bars matter here.
            @($script:ProgressCalls | Where-Object {
                -not $_.Completed -and
                $_.Activity -in @('Downloading updates', 'Installing updates') }).Count |
                Should -Be 0
            @($script:PhaseData['WindowsUpdate'].Entries |
                Where-Object Result -eq 'installed').Count | Should -Be 2
        }
    }
}

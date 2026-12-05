BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\WinUpdateAll\WinUpdateAll.psd1') -Force
}

Describe 'Get-WinUpdateAllStatus LastSuccessfulWuInstall' {

    It 'converts the Windows Update history date from UTC to local time' {
        InModuleScope WinUpdateAll {
            # IUpdateHistoryEntry.Date is UTC but arrives with Kind
            # Unspecified: a raw [datetime] cast showed UTC as local time.
            $script:FakeWuDate = [datetime]::SpecifyKind([datetime]'2026-12-05T18:22:58', 'Unspecified')
            Mock New-Object -ParameterFilter { $ComObject -eq 'Microsoft.Update.Session' } {
                $entry = [pscustomobject]@{ Date = $script:FakeWuDate; Operation = 1; ResultCode = 2 }
                $hist = [pscustomobject]@{ Count = 1; One = $entry }
                $hist | Add-Member -MemberType ScriptMethod -Name Item -Value { param($i) $null = $i; $this.One }
                $searcher = [pscustomobject]@{ Hist = $hist }
                $searcher | Add-Member -MemberType ScriptMethod -Name GetTotalHistoryCount -Value { 1 }
                $searcher | Add-Member -MemberType ScriptMethod -Name QueryHistory -Value { param($a, $b) $null = $a, $b; $this.Hist }
                $session = [pscustomobject]@{ Searcher = $searcher }
                $session | Add-Member -MemberType ScriptMethod -Name CreateUpdateSearcher -Value { $this.Searcher }
                $session
            }
            Mock Get-PendingRebootState { [pscustomobject]@{ Blocking = @(); Advisory = @() } }
            Mock Get-WinUpdateAllLatestVersion { $null }

            $status = Get-WinUpdateAllStatus
            $expected = [TimeZoneInfo]::ConvertTimeFromUtc(
                [datetime]::SpecifyKind($script:FakeWuDate, 'Utc'), [TimeZoneInfo]::Local)
            $status.LastSuccessfulWuInstall | Should -Be $expected
            $status.LastSuccessfulWuInstall.Kind | Should -Be ([DateTimeKind]::Local)
        }
    }
}

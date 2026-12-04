function Invoke-WinUpdateAllSelfTest {
    <#
        -SelfTest deliberately exercises the two parts a normal run only covers
        by chance: the heartbeat only appears when a phase exceeds 15 seconds,
        and the window resize cannot be judged from the on-screen text. Both
        are made deterministic here with a purpose-built slow job (positive
        check) and one that must be stopped by the time limit. It does not
        touch any update and does not require elevation.
    #>
    [CmdletBinding()]
    param()
    Write-Host ''
    Write-Host "  $($script:Strings['SelfTest.Title'])" -ForegroundColor White
    Write-Host "  $($script:Strings['SelfTest.Sub1'])" -ForegroundColor DarkGray
    Write-Host "  $($script:Strings['SelfTest.Sub2'])" -ForegroundColor DarkGray
    Write-Host "  $($script:Strings['Ui.LogLine'] -f $script:LogFile)" -ForegroundColor DarkGray

    # Structured per-check outcome for Test-WinUpdateAll: pass, warn or fail.
    $script:SelfTestResults = New-Object System.Collections.ArrayList
    $record = {
        param($check, $result, $detail)
        [void]$script:SelfTestResults.Add([pscustomobject]@{
            Check = $check; Result = $result; Detail = $detail })
    }

    Write-Section $script:Strings['SelfTest.Section1']
    Write-Step ($script:Strings['SelfTest.Host'] -f $Host.Name)
    Write-Step ($script:Strings['SelfTest.PsVersion'] -f $PSVersionTable.PSVersion)
    $wt = if ($env:WT_SESSION) { $script:Strings['SelfTest.WtValued'] } else { $script:Strings['SelfTest.WtAbsent'] }
    Write-Step ($script:Strings['SelfTest.WtSession'] -f $wt)
    Write-Step ($script:Strings['SelfTest.Outcome'] -f $script:UiReport)
    if ($script:UiReport -match 'finestra \d+x\d+ -> (\d+)x\d+' -or
        $script:UiReport -match 'window \d+x\d+ -> (\d+)x\d+') {
        if ([int]$Matches[1] -ge 120) {
            Write-Ok ($script:Strings['SelfTest.WidthOkFmt'] -f $Matches[1])
            & $record $script:Strings['SelfTest.Check.Console'] 'pass' ($script:Strings['SelfTest.WidthOkFmt'] -f $Matches[1])
        }
        else {
            Write-Warn ($script:Strings['SelfTest.WidthWarnFmt'] -f $Matches[1])
            & $record $script:Strings['SelfTest.Check.Console'] 'warn' ($script:Strings['SelfTest.WidthWarnFmt'] -f $Matches[1])
        }
    }
    else {
        & $record $script:Strings['SelfTest.Check.Console'] 'warn' $script:UiReport
    }

    Write-Section $script:Strings['SelfTest.Section2']
    $t1 = Invoke-Watched -Label 'heartbeat test' -ArgumentList @(
        $script:Strings['SelfTest.JobMsg1'], $script:Strings['SelfTest.JobMsg2']
    ) -Work {
        param($m1, $m2)
        "::$m1"
        Start-Sleep -Seconds 40
        "::$m2"
        'ok'
    }
    if ($t1.TimedOut) {
        Write-Err $script:Strings['SelfTest.S2ErrStopped']
        & $record $script:Strings['SelfTest.Check.Heartbeat'] 'fail' $script:Strings['SelfTest.S2ErrStopped']
    }
    elseif ($t1.Error) {
        Write-Err ($script:Strings['SelfTest.S2ErrJob'] -f $t1.Error)
        & $record $script:Strings['SelfTest.Check.Heartbeat'] 'fail' ($script:Strings['SelfTest.S2ErrJob'] -f $t1.Error)
    }
    elseif (@($t1.Output) -contains 'ok') {
        Write-Ok ($script:Strings['SelfTest.S2OkFmt'] -f $t1.Seconds)
        & $record $script:Strings['SelfTest.Check.Heartbeat'] 'pass' ($script:Strings['SelfTest.S2OkFmt'] -f $t1.Seconds)
    }
    else {
        Write-Err $script:Strings['SelfTest.S2ErrMissing']
        & $record $script:Strings['SelfTest.Check.Heartbeat'] 'fail' $script:Strings['SelfTest.S2ErrMissing']
    }

    Write-Section $script:Strings['SelfTest.Section3']
    $t2 = Invoke-Watched -Label 'timeout test' -LimitMinutes 0.2 `
                         -ArgumentList @($script:Strings['SelfTest.JobMsg3']) -Work {
        param($m1)
        "::$m1"
        Start-Sleep -Seconds 60
        'should never get here'
    }
    if ($t2.TimedOut -and $t2.Seconds -lt 30) {
        Write-Ok ($script:Strings['SelfTest.S3OkFmt'] -f $t2.Seconds)
        & $record $script:Strings['SelfTest.Check.Limit'] 'pass' ($script:Strings['SelfTest.S3OkFmt'] -f $t2.Seconds)
    }
    elseif ($t2.TimedOut) {
        Write-Warn ($script:Strings['SelfTest.S3WarnFmt'] -f $t2.Seconds)
        & $record $script:Strings['SelfTest.Check.Limit'] 'warn' ($script:Strings['SelfTest.S3WarnFmt'] -f $t2.Seconds)
    }
    else {
        Write-Err $script:Strings['SelfTest.S3Err']
        & $record $script:Strings['SelfTest.Check.Limit'] 'fail' $script:Strings['SelfTest.S3Err']
    }

    Write-Section $script:Strings['SelfTest.Section4']
    # winget writes UTF-8; a job starting in OEM decodes it badly. Here the
    # case is reduced to its core: a two-byte UTF-8 file read by a native
    # command inside a job, compared with the expected character.
    $encFile = Join-Path $env:TEMP ('winupdateall-selftest-{0}.txt' -f $PID)
    try {
        [IO.File]::WriteAllBytes($encFile, [byte[]](0x6E, 0x6F, 0x6E, 0x20, 0xC3, 0xA8))
        $expected = 'non ' + [char]0xE8
        $t3 = Invoke-Watched -Label 'encoding test' -ArgumentList @($encFile) -Work {
            param($p)
            (cmd /c type "$p") -join ''
        }
        $got = @(@($t3.Output | Where-Object { $_ }) + '')[0]
        if ($got -eq $expected) {
            Write-Ok ($script:Strings['SelfTest.S4OkFmt'] -f $got)
            & $record $script:Strings['SelfTest.Check.Encoding'] 'pass' ($script:Strings['SelfTest.S4OkFmt'] -f $got)
        }
        else {
            Write-Err ($script:Strings['SelfTest.S4ErrFmt'] -f $expected, $got)
            & $record $script:Strings['SelfTest.Check.Encoding'] 'fail' ($script:Strings['SelfTest.S4ErrFmt'] -f $expected, $got)
        }
    }
    catch {
        Write-Err ($script:Strings['SelfTest.S4SkipFmt'] -f $_.Exception.Message)
        & $record $script:Strings['SelfTest.Check.Encoding'] 'warn' ($script:Strings['SelfTest.S4SkipFmt'] -f $_.Exception.Message)
    }
    finally {
        Remove-Item $encFile -Force -ErrorAction SilentlyContinue
    }

    Write-Host ''
    Write-Host "  $($script:Strings['Ui.LogLine'] -f $script:LogFile)" -ForegroundColor DarkGray
    Write-Host ''
}

function Test-WinUpdateAll {
    <#
    .SYNOPSIS
        Runs the WinUpdateAll self-diagnostics and returns one result per
        check.

    .DESCRIPTION
        Same checks as Invoke-WinUpdateAll -SelfTest (console and window
        sizing, job heartbeat, job time limit, job output encoding), but as
        a standalone command that returns pass/warn/fail per check instead
        of only printing. It does not touch any update and does not require
        elevation. Expected duration: about one minute.

    .PARAMETER Language
        UI culture override (for example 'it-IT', 'de-DE'). Falls back to
        en-US when unknown.

    .EXAMPLE
        Test-WinUpdateAll
        Runs the diagnostics and lists the outcome of each check.

    .EXAMPLE
        Test-WinUpdateAll | Where-Object Result -eq 'fail'
        Only the failed checks.
    #>
    [CmdletBinding()]
    param(
        [string]$Language
    )
    Set-WinUpdateAllCulture -Culture $Language
    Initialize-WinUpdateAllUi
    if (-not $script:LogFile) { $script:LogFile = $script:Strings['Ui.NoLogFile'] }
    Invoke-WinUpdateAllSelfTest
    return @($script:SelfTestResults)
}

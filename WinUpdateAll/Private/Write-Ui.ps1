function Write-Ui {
    <#
        Single funnel for console output. Under -Quiet every line is appended
        to $script:QuietBuffer instead of the console; Invoke-WinUpdateAll
        flushes the buffer into the log file at the end of the run, so the
        detail is never lost, only moved out of the console.

        -ToConsole bypasses the buffer for lines the user must see even
        under -Quiet: the update lists a confirmation prompt refers to.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [string]$Color,
        [switch]$ToConsole
    )
    if ($script:Quiet -and -not $ToConsole) {
        [void]$script:QuietBuffer.Add($Text)
        return
    }
    if ($Color) { Write-Host $Text -ForegroundColor $Color }
    else        { Write-Host $Text }
}

function Select-LastSuccessfulInstall {
    <#
        IUpdateSearcher.QueryHistory returns entries NEWEST FIRST (index 0 is
        the most recent). This picks the first entry, in index order, that is
        an install (Operation 1) which succeeded (ResultCode 2). It takes
        plain objects with Date/Operation/ResultCode properties so it can be
        tested without the COM update session.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object[]]$History
    )
    foreach ($e in @($History)) {
        if ($null -eq $e) { continue }
        if ([int]$e.Operation -eq 1 -and [int]$e.ResultCode -eq 2) {
            return $e
        }
    }
    return $null
}

function Confirm-WinUpdateAllCacheReset {
    <#
        Single confirmation gate for Reset-WinUpdateAllUpdateCache.

        The public command asks once before touching anything; wrapping
        ShouldProcess in a private function keeps the decision mockable in
        tests. -Confirm and -WhatIf keep their usual meaning because the
        caller forwards them through common-parameter splatting.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][string]$Action
    )
    return $PSCmdlet.ShouldProcess($Target, $Action)
}

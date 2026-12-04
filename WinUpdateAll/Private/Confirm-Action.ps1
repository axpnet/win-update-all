function Confirm-Action {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSupportsShouldProcess', '')]
    param(
        [Parameter(Mandatory)][string]$Question,
        [switch]$DefaultNo,
        [switch]$CheckOnly,
        [switch]$Auto,
        [switch]$WhatIf
    )
    if ($CheckOnly) {
        Write-Warn $script:Strings['Confirm.CheckOnly']
        return $false
    }
    if ($WhatIf) {
        Write-Warn $script:Strings['Confirm.WhatIf']
        return $false
    }
    if ($Auto) { return (-not $DefaultNo) }
    Write-Host ''
    $hint   = if ($DefaultNo) { '[s/N]' } else { '[S/n]' }
    $answer = Read-Host "  $Question $hint"
    if ($null -eq $answer) { $answer = '' }
    if ($answer.Trim() -eq '') { return (-not $DefaultNo) }
    return ($answer -match '^[sSyY]')
}

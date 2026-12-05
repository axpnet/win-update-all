function Set-WinUpdateAllConfig {
    <#
    .SYNOPSIS
        Writes %APPDATA%\WinUpdateAll\config.json.

    .DESCRIPTION
        Only the parameters you pass are changed; the rest of the file is
        preserved. Pass -Clear to delete the file and go back to defaults.
        Key names are fixed by the parameter set, so unknown keys cannot be
        written; keys already present in the file that are no longer known
        are refused when read back.

        Note: on this command -Language sets the "language" config key,
        it does not switch the UI culture.

    .PARAMETER Exclude
        Winget package Ids to always skip.

    .PARAMETER ExcludeKB
        Windows Update KB numbers to always skip (for example 'KB5034441'
        or '5034441').

    .PARAMETER SkipDrivers
        Leave drivers alone on every run.

    .PARAMETER IncludeFeatureUpdates
        Install the Windows version upgrade on every run.

    .PARAMETER SkipStore
        Skip the Microsoft Store phase on every run.

    .PARAMETER SkipDefender
        Skip the Microsoft Defender phase on every run.

    .PARAMETER LogRetention
        How many WinUpdateAll_*.log files to keep (default 15).

    .PARAMETER Language
        UI culture for every run (for example 'it-IT', 'de-DE', 'fr-FR',
        'es-ES', 'pt-BR'); empty string clears it.

    .PARAMETER WingetBackend
        Winget scan backend: 'auto' (default), 'client' or 'text';
        empty string clears it back to 'auto'.

    .PARAMETER CheckForUpdate
        Check the PowerShell Gallery once a day for a newer WinUpdateAll
        and print a notice. Never updates the module by itself.

    .PARAMETER PowerShell
        Shell for the desktop shortcut and the scheduled task: '5.1'
        (default) or '7' (pwsh.exe); empty string clears it back to '5.1'.

    .PARAMETER Clear
        Deletes config.json; all settings go back to defaults.

    .EXAMPLE
        Set-WinUpdateAllConfig -SkipDrivers -LogRetention 30
        Keeps drivers alone and keeps 30 log files.

    .EXAMPLE
        Set-WinUpdateAllConfig -Exclude 'Git.Git','7zip.7zip'
        Always skips those two packages.

    .EXAMPLE
        Set-WinUpdateAllConfig -Language it-IT -WhatIf
        Shows the JSON that would be written.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string[]]$Exclude,
        [string[]]$ExcludeKB,
        [bool]$SkipDrivers,
        [bool]$IncludeFeatureUpdates,
        [bool]$SkipStore,
        [bool]$SkipDefender,
        [int]$LogRetention,
        [string]$Language,
        [ValidateSet('auto', 'client', 'text')]
        [AllowEmptyString()]
        [string]$WingetBackend,
        [bool]$CheckForUpdate,
        [ValidateSet('5.1', '7')]
        [AllowEmptyString()]
        [string]$PowerShell,
        [switch]$Clear
    )
    $path = Get-WinUpdateAllConfigPath

    if ($Clear) {
        if (-not $PSCmdlet.ShouldProcess($path, $script:Strings['Config.Action.Clear'])) {
            Write-Info ($script:Strings['Config.WhatIfClearFmt'] -f $path)
            return
        }
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        Write-Info ($script:Strings['Config.ClearedFmt'] -f $path)
        return
    }

    # Start from the current file so untouched keys survive.
    $current = Read-WinUpdateAllConfig -Path $path
    $cfg = [ordered]@{
        exclude               = @()
        excludeKB             = @()
        skipDrivers           = $false
        includeFeatureUpdates = $false
        skipStore             = $false
        skipDefender          = $false
        logRetention          = 15
        language              = $null
        wingetBackend         = 'auto'
        checkForUpdate        = $true
        powershell            = '5.1'
    }
    if ($current) {
        foreach ($k in $cfg.Keys) { $cfg[$k] = $current[$k] }
    }

    $bound = $PSBoundParameters
    if ($bound.ContainsKey('Exclude'))                { $cfg['exclude'] = @($Exclude) }
    if ($bound.ContainsKey('ExcludeKB'))              { $cfg['excludeKB'] = @($ExcludeKB) }
    if ($bound.ContainsKey('SkipDrivers'))            { $cfg['skipDrivers'] = [bool]$SkipDrivers }
    if ($bound.ContainsKey('IncludeFeatureUpdates'))  { $cfg['includeFeatureUpdates'] = [bool]$IncludeFeatureUpdates }
    if ($bound.ContainsKey('SkipStore'))              { $cfg['skipStore'] = [bool]$SkipStore }
    if ($bound.ContainsKey('SkipDefender'))           { $cfg['skipDefender'] = [bool]$SkipDefender }
    if ($bound.ContainsKey('LogRetention')) {
        if ($LogRetention -lt 1) { throw 'LogRetention must be at least 1.' }
        $cfg['logRetention'] = $LogRetention
    }
    if ($bound.ContainsKey('Language')) {
        $cfg['language'] = $(if ($Language) { $Language } else { $null })
    }
    if ($bound.ContainsKey('WingetBackend')) {
        $cfg['wingetBackend'] = $(if ($WingetBackend) { $WingetBackend } else { $null })
    }
    if ($bound.ContainsKey('CheckForUpdate')) {
        $cfg['checkForUpdate'] = [bool]$CheckForUpdate
    }
    if ($bound.ContainsKey('PowerShell')) {
        $cfg['powershell'] = $(if ($PowerShell) { $PowerShell } else { $null })
    }

    $json = $cfg | ConvertTo-Json -Depth 4
    if (-not $PSCmdlet.ShouldProcess($path, $script:Strings['Config.Action.Write'])) {
        Write-Host $json
        return
    }
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) {
        $null = New-Item -ItemType Directory -Path $dir -Force
    }
    [IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding($false)))
    Write-Info ($script:Strings['Config.SavedFmt'] -f $path)
}

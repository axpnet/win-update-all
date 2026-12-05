function New-WinUpdateAllShortcut {
    <#
    .SYNOPSIS
        Creates a desktop shortcut that launches WinUpdateAll elevated.

    .DESCRIPTION
        The shortcut targets powershell.exe (5.1) and imports the module,
        then runs Invoke-WinUpdateAll interactively. The .lnk RunAsUser flag
        is set, so Windows prompts for UAC elevation when the shortcut is
        launched. -WhatIf shows the target without creating anything.

    .PARAMETER Path
        Folder for the shortcut (default: the user's Desktop).

    .PARAMETER Name
        Shortcut file name (default 'WinUpdateAll.lnk').

    .PARAMETER PowerShell
        Which shell the shortcut starts: '5.1' (default) or '7'
        (pwsh.exe, resolved on PATH or the standard install path). Also
        settable via the "powershell" config key; this parameter wins.
        '7' refuses with an error when pwsh.exe is not installed.

    .EXAMPLE
        New-WinUpdateAllShortcut -WhatIf
        Shows what would be created.

    .EXAMPLE
        New-WinUpdateAllShortcut -Name 'Aggiorna PC.lnk'
        Creates the shortcut on the desktop with a custom name.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string]$Path,
        [string]$Name = 'WinUpdateAll.lnk',
        [ValidateSet('5.1', '7')]
        [string]$PowerShell
    )
    if (-not $Path) {
        $Path = [Environment]::GetFolderPath('Desktop')
    }
    $lnkPath = Join-Path $Path $Name

    $importPath = Get-WinUpdateAllImportPath
    if (-not $PowerShell) {
        try { $cfg = Read-WinUpdateAllConfig } catch { $cfg = $null }
        if ($cfg -and $cfg['powershell'] -in @('5.1', '7')) { $PowerShell = $cfg['powershell'] }
    }
    if (-not $PowerShell) { $PowerShell = '5.1' }
    $psExe = Resolve-WinUpdateAllPowerShellExe -PowerShell $PowerShell
    $arguments = '-NoProfile -ExecutionPolicy Bypass -Command "Import-Module -Name ''{0}''; Invoke-WinUpdateAll -ClearScreen"' -f ($importPath -replace "'", "''")

    if (-not $PSCmdlet.ShouldProcess($lnkPath, $script:Strings['Shortcut.Action.Create'])) {
        Write-Info ($script:Strings['Shortcut.WhatIfFmt'] -f $lnkPath, $psExe, $arguments)
        return
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        $null = New-Item -ItemType Directory -Path $Path -Force
    }

    # The icon must outlive the module folder: a Gallery install lives in a
    # version folder that Update-Module removes, so a copy under
    # %LOCALAPPDATA% is what the shortcut points at.
    $iconReady = $false
    $iconDst   = Join-Path $env:LOCALAPPDATA 'WinUpdateAll\WinUpdateAll.ico'
    try {
        $iconSrc = Join-Path $script:ModuleRoot 'WinUpdateAll.ico'
        if (Test-Path -LiteralPath $iconSrc) {
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $iconDst) -Force
            Copy-Item -LiteralPath $iconSrc -Destination $iconDst -Force
            $iconReady = $true
        }
    }
    catch { }

    $shell = New-Object -ComObject WScript.Shell
    $lnk   = $shell.CreateShortcut($lnkPath)
    $lnk.TargetPath       = $psExe
    $lnk.Arguments        = $arguments
    $lnk.WorkingDirectory = $HOME
    $lnk.Description      = 'WinUpdateAll - full Windows update'
    if ($iconReady) { $lnk.IconLocation = "$iconDst,0" }
    $lnk.Save()

    # The "run as administrator" flag is SLDF_RUNAS_USER (0x20) inside the
    # ShellLinkHeader LinkFlags field at offset 0x14 of the .lnk file.
    try {
        $bytes = [IO.File]::ReadAllBytes($lnkPath)
        if ($bytes.Length -gt 0x18) {
            $flags = [BitConverter]::ToUInt32($bytes, 0x14)
            $flags = $flags -bor 0x20
            $patched = [BitConverter]::GetBytes($flags)
            [Array]::Copy($patched, 0, $bytes, 0x14, 4)
            [IO.File]::WriteAllBytes($lnkPath, $bytes)
        }
    }
    catch { }

    Write-Info ($script:Strings['Shortcut.CreatedFmt'] -f $lnkPath)
}

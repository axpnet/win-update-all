@{
    RootModule           = 'WinUpdateAll.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = '7f3a9c21-4d58-4e6b-9a01-2c8f5d6e7b90'
    Author               = 'WinUpdateAll contributors'
    Description          = 'Updates Windows apps (winget), Microsoft Store apps, Windows Update and Microsoft Defender definitions.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Invoke-WinUpdateAll',
        'Get-WinUpdateAllConfig',
        'Set-WinUpdateAllConfig',
        'Get-WinUpdateAllStatus',
        'Test-WinUpdateAll',
        'Register-WinUpdateAllTask',
        'Unregister-WinUpdateAllTask',
        'New-WinUpdateAllShortcut',
        'Get-WinUpdateAllHistory',
        'Reset-WinUpdateAllUpdateCache'
    )
    FormatsToProcess      = @('WinUpdateAll.Status.Format.ps1xml')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData = @{
        PSData = @{
            Tags         = @('windows', 'winget', 'windows-update', 'defender',
                             'updates', 'sysadmin', 'powershell')
            LicenseUri   = 'https://github.com/axpnet/win-update-all/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/axpnet/win-update-all'
            IconUri      = 'https://raw.githubusercontent.com/axpnet/win-update-all/main/assets/logo-256.png'
            ReleaseNotes = 'https://github.com/axpnet/win-update-all/blob/main/CHANGELOG.md'
        }
    }
}

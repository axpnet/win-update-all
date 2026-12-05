BeforeAll {
    $script:moduleDir = (Resolve-Path (Join-Path $PSScriptRoot '..\WinUpdateAll')).Path
    $script:manifest  = Join-Path $script:moduleDir 'WinUpdateAll.psd1'
}

Describe 'WinUpdateAll.psd1' {

    It 'passes Test-ModuleManifest' {
        { Test-ModuleManifest -Path $script:manifest -ErrorAction Stop } | Should -Not -Throw
    }

    It 'exports exactly the functions defined in Public' {
        $m = Test-ModuleManifest -Path $script:manifest
        $public = @(Get-ChildItem -LiteralPath (Join-Path $script:moduleDir 'Public') -Filter '*.ps1' -File |
                    ForEach-Object { $_.BaseName } | Sort-Object)
        $exported = @($m.ExportedFunctions.Keys | Sort-Object)
        $exported | Should -Be $public
    }

    It 'exports no cmdlets, aliases or variables' {
        $m = Test-ModuleManifest -Path $script:manifest
        @($m.ExportedCmdlets.Keys).Count  | Should -Be 0
        @($m.ExportedAliases.Keys).Count  | Should -Be 0
        @($m.ExportedVariables.Keys).Count | Should -Be 0
    }

    It 'carries the PowerShell Gallery metadata' {
        $m = Test-ModuleManifest -Path $script:manifest
        $m.Version.ToString() | Should -Be '0.2.0'
        $m.ProjectUri  | Should -Be 'https://github.com/axpnet/win-update-all'
        $m.LicenseUri  | Should -Be 'https://github.com/axpnet/win-update-all/blob/main/LICENSE'
        $m.ReleaseNotes | Should -Be 'https://github.com/axpnet/win-update-all/blob/main/CHANGELOG.md'
        foreach ($tag in @('windows', 'winget', 'windows-update', 'defender',
                           'updates', 'sysadmin', 'powershell')) {
            @($m.Tags) | Should -Contain $tag
        }
    }
}

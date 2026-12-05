BeforeAll {
    $script:repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:moduleDir = Join-Path $script:repoRoot 'WinUpdateAll'
    $script:icoPath   = Join-Path $script:moduleDir 'WinUpdateAll.ico'
    Import-Module (Join-Path $script:moduleDir 'WinUpdateAll.psd1') -Force
}

Describe 'WinUpdateAll icon' {

    It 'ships a valid .ico with small and large sizes inside the module folder' {
        Test-Path -LiteralPath $script:icoPath | Should -BeTrue
        $b = [IO.File]::ReadAllBytes($script:icoPath)
        [BitConverter]::ToUInt16($b, 0) | Should -Be 0
        [BitConverter]::ToUInt16($b, 2) | Should -Be 1
        $count = [BitConverter]::ToUInt16($b, 4)
        $dims = for ($i = 0; $i -lt $count; $i++) {
            $d = $b[6 + 16 * $i]
            if ($d -eq 0) { 256 } else { [int]$d }
        }
        $dims | Should -Contain 16
        $dims | Should -Contain 32
        $dims | Should -Contain 256
    }

    It 'gives the desktop shortcut the module icon' {
        $dir = Join-Path $TestDrive 'shortcut'
        New-WinUpdateAllShortcut -Path $dir -Name 'x.lnk' -Confirm:$false
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $dir 'x.lnk'))
        $lnk.IconLocation | Should -BeLike '*\WinUpdateAll.ico,0'
    }

    It 'points the Gallery icon at the logo in the repository' {
        $m = Test-ModuleManifest -Path (Join-Path $script:moduleDir 'WinUpdateAll.psd1')
        $m.IconUri | Should -Be 'https://raw.githubusercontent.com/axpnet/win-update-all/main/assets/logo-256.png'
        Test-Path -LiteralPath (Join-Path $script:repoRoot 'assets\logo-256.png') | Should -BeTrue
    }
}

BeforeAll {
    $script:repoRoot   = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:moduleDir  = Join-Path $script:repoRoot 'WinUpdateAll'
    $script:entryInner = Join-Path $script:moduleDir 'Scripts\WinUpdateAll.ps1'
    $script:entryRoot  = Join-Path $script:repoRoot 'WinUpdateAll.ps1'
}

Describe 'WinUpdateAll.ps1 script entry point' {

    It 'ships the entry script inside the module folder' {
        Test-Path -LiteralPath $script:entryInner | Should -BeTrue
    }

    It 'keeps the root script as a wrapper around the module copy' {
        $root = Get-Content -LiteralPath $script:entryRoot -Raw
        $root | Should -Match 'Scripts'
        $root | Should -Match 'WinUpdateAll\.ps1'
    }

    It 'runs Test-WinUpdateAll for -SelfTest and maps the outcome to an exit code' {
        $inner = Get-Content -LiteralPath $script:entryInner -Raw
        $inner | Should -Match 'Test-WinUpdateAll'
        $inner | Should -Match "Result -eq 'fail'"
        $inner | Should -Match 'exit'
    }

    It 'forwards -Confirm by value so a bound -Confirm:$false stays off' {
        foreach ($f in @($script:entryRoot, $script:entryInner)) {
            $src = Get-Content -LiteralPath $f -Raw
            $src | Should -Match "PSBoundParameters\['Confirm'\]"
            $src | Should -Not -Match "ContainsKey\('Confirm'\)"
        }
    }

    It 'passes the exit code of the module copy through the root wrapper' {
        # Run the real wrapper as a process against a stub entry script that
        # exits with a known code: the process must exit with that code.
        $root = Join-Path $TestDrive 'wrapper'
        $stubDir = Join-Path $root 'WinUpdateAll\Scripts'
        New-Item -ItemType Directory -Path $stubDir -Force | Out-Null
        Copy-Item -LiteralPath $script:entryRoot -Destination (Join-Path $root 'WinUpdateAll.ps1')
        Set-Content -LiteralPath (Join-Path $stubDir 'WinUpdateAll.ps1') -Value 'exit 2' -Encoding ASCII

        $exe = (Get-Process -Id $PID).Path
        & $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'WinUpdateAll.ps1') -CheckOnly | Out-Null
        $LASTEXITCODE | Should -Be 2
    }

    It 'release workflow packages the whole module folder' {
        $wf = Get-Content -LiteralPath (Join-Path $script:repoRoot '.github\workflows\release.yml') -Raw
        $wf | Should -Match 'Compress-Archive -Path \./WinUpdateAll'
    }
}

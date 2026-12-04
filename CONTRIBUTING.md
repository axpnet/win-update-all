# Contributing

Thanks for helping improve WinUpdateAll. This project is written in
PowerShell and must work on both Windows PowerShell 5.1 and PowerShell 7.

## Setup

You need Windows 10/11, Git, Windows PowerShell 5.1 (`powershell.exe`) and,
for the PowerShell 7 checks, `pwsh`. Pester 5 and PSScriptAnalyzer are
required for development:

```powershell
Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
Install-Module Pester -MinimumVersion 5.0 -Force -Scope CurrentUser
Install-Module PSScriptAnalyzer -Force -Scope CurrentUser
```

Clone the repository and import the module from the checkout:

```powershell
git clone https://github.com/axpnet/win-update-all.git
cd win-update-all
Import-Module .\WinUpdateAll\WinUpdateAll.psd1
```

## Tests and lint

Run the Pester suite under both shells:

```powershell
# Windows PowerShell 5.1
powershell.exe -NoProfile -Command "Invoke-Pester .\tests -Output Detailed"

# PowerShell 7
pwsh -NoProfile -Command "Invoke-Pester .\tests -Output Detailed"
```

Run ScriptAnalyzer; it must report nothing:

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
```

Do not run real updates while developing. Use `-CheckOnly`, `-WhatIf` and
`-SelfTest`, or the mocked Pester tests.

## Coding rules

- Target Windows PowerShell 5.1 and PowerShell 7. Do not use the ternary
  operator, `??`, `ForEach-Object -Parallel` or `Clean` blocks.
- Code files are ASCII only. User-facing text belongs in the string tables
  under `WinUpdateAll/<culture>/WinUpdateAll.Strings.psd1`, not in code.
- String table files must be UTF-8 with BOM so Windows PowerShell 5.1 reads
  accents correctly.
- `WinUpdateAll.psm1` dot-sources `Private/*.ps1` and `Public/*.ps1`; keep
  one function per file and keep the public surface in the manifest/export
  lists.
- Private functions are tested through `InModuleScope`. Remember that inside
  `InModuleScope`, `$PSScriptRoot` points at the test file's directory and
  outer test variables are not visible.
- Job scriptblocks run in a separate process and cannot see
  `$script:Strings`. Pass localized messages into jobs via `-ArgumentList`.
- Write a failing Pester test before fixing a bug where practical.
- The module reproduces a field-tested reference script. Where the reference
  is wrong, preserve behavior parity and report the deviation instead of
  silently changing it.

## Adding a language

1. Create `WinUpdateAll/<culture>/WinUpdateAll.Strings.psd1` as UTF-8 with
   BOM.
2. Copy the `en-US` keys exactly; every culture must have the same keys and
   the same `{n}` placeholders. `tests/Cultures.Tests.ps1` enforces both.
3. Use the full culture name, for example `xx-YY`. Users select it with
   `-Language xx-YY` or the `language` config key.
4. Update `tests/Cultures.Tests.ps1`'s expected culture list and the language
   list in `README.md`/`ACCESSIBILITY.md`.

## Commits and pull requests

Use small commits and Conventional Commits in English, for example:

- `docs: document security reporting`
- `fix: handle pending reboot state`
- `feat: add scheduled task command`
- `test: cover winget table parsing`
- `ci: run tests on PowerShell 7`

Commit messages carry no trailers (no `Co-Authored-By`, no "Generated with"
lines) and no tool or assistant references; the same goes for pull requests
and files. Do not use the em-dash (U+2014) in any text: use a colon, a comma
or parentheses.

Before opening a PR:

- [ ] Pester passes on Windows PowerShell 5.1 and PowerShell 7
- [ ] `Invoke-ScriptAnalyzer` reports nothing
- [ ] User-facing strings are in every culture string table with matching
      keys and placeholders
- [ ] README/docs are updated for user-visible changes
- [ ] CHANGELOG.md has an entry under `Unreleased` when appropriate
- [ ] No real updates were run; only `-CheckOnly`, `-WhatIf` or `-SelfTest`
- [ ] No secrets, personal data or machine-specific paths are included

Report security issues through [SECURITY.md](SECURITY.md), not in a public
issue or pull request.

## License and contributions

WinUpdateAll is licensed under the GNU General Public License, version 3 or
(at your option) any later version (`GPL-3.0-or-later`); see
[LICENSE](LICENSE). By submitting a contribution, you agree that it is
licensed under the same terms.

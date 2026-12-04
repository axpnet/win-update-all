# Contributing

Conventions for anyone contributing to this repository.

## Compatibility

- The module targets **Windows PowerShell 5.1 and PowerShell 7**. No ternary
  operator, no `??`, no `ForEach-Object -Parallel`, no `Clean` blocks.
- All code files are **ASCII only**. User-facing text lives in the string
  tables under `WinUpdateAll/en-US/` and `WinUpdateAll/it-IT/`.

## Internationalization

- Every user-facing string goes through `$script:Strings`, populated by
  `Import-LocalizedData` in `WinUpdateAll.psm1`. English (`en-US`) is the base
  culture; Italian (`it-IT`) carries the original wording.
- `*.Strings.psd1` files must be **UTF-8 with BOM**, otherwise Windows
  PowerShell 5.1 misreads the accents.
- Job scriptblocks run in a separate process and cannot see `$script:Strings`.
  Pass localized messages into jobs via `-ArgumentList` (see `Invoke-WuPhase`).

## Module shape

- `WinUpdateAll.psm1` dot-sources `Private/*.ps1` (one function per file) and
  `Public/*.ps1`, then exports only `Invoke-WinUpdateAll`.
- Private functions are tested through Pester `InModuleScope`. Inside
  `InModuleScope`, `$PSScriptRoot` still points at the *test file's* directory
  and outer test variables are not visible.

## Testing and lint

- Tests: Pester 5 in `tests/`, must pass under both `powershell.exe` (5.1) and
  `pwsh` (7).
- Lint: `Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1`
  must report nothing. Errors and warnings fail CI.
- Do not run real updates: only `-CheckOnly` and `-SelfTest`.

## Behaviour parity

The module reproduces a field-tested reference script. Where the reference is
wrong, do not silently change the behaviour: keep parity and report the
deviation in the final report instead.

## Commits and text

- Conventional Commits, small and focused. No trailers in commit messages
  (no `Co-Authored-By`, no "Generated with" lines) and no tool or assistant
  references in commits, pull requests or files.
- No em-dash (U+2014) in any text: use a colon, comma or parentheses.

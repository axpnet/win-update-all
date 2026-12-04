# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-04

### Added

- `WinUpdateAll.RunResult` object returned by `Invoke-WinUpdateAll`:
  start/end time, machine, PowerShell version, per-phase status, winget
  packages (id, from, to, result), Windows Update entries (title, KB, kind,
  result code, HResult), Defender signature before/after, reboot state
  (blocking and advisory reasons) and log path.
- `SupportsShouldProcess` on `Invoke-WinUpdateAll`: `-WhatIf` lists what
  would be installed without installing; `-Confirm` keeps the interactive
  prompts.
- `WinUpdateAll.ps1` script entry point with exit codes: 0 fine, 1 failed,
  2 reboot required, 3 aborted.
- `-ReportPath` writes the run result as JSON or a single self-contained
  HTML page, depending on the extension.
- `-Exclude <id...>` skips winget packages by exact id; also settable via
  the `exclude` config key.
- `-Quiet` keeps only the summary on the console and moves every other
  line to the log file.
- Optional JSON config at `%APPDATA%\WinUpdateAll\config.json` with keys
  `exclude`, `skipDrivers`, `includeFeatureUpdates`, `skipStore`,
  `skipDefender`, `logRetention` (default 15) and `language`; parameters
  always override the file, unknown keys are refused.
- `Get-WinUpdateAllConfig` / `Set-WinUpdateAllConfig` (with `-WhatIf`).
- `Get-WinUpdateAllStatus`: read-only health check (pending reboot,
  WU service state, last successful install, Defender signature age,
  winget version, free disk space, running WU install).
- `Test-WinUpdateAll`: the self-diagnostics as its own command returning
  pass/fail per check; `-SelfTest` remains as an alias.
- `Register-WinUpdateAllTask` / `Unregister-WinUpdateAllTask`: scheduled
  task running `Invoke-WinUpdateAll -Auto -ReportPath ...` at a chosen
  time, highest privileges, AC power only by default, `-WhatIf` supported;
  feature updates are never enabled unless asked.
- `New-WinUpdateAllShortcut`: elevated desktop shortcut (`-WhatIf`).
- `Get-WinUpdateAllHistory`: lists recent runs from JSON reports and logs.
- `-Language <culture>` parameter and `language` config key; string
  tables for `de-DE`, `fr-FR`, `es-ES`, `pt-BR` added next to `en-US`
  and `it-IT`; unknown cultures fall back to `en-US`.
- Winget leftover diagnosis: `Invoke-Watched` now returns `::` status
  lines in `.Status`; when winget declares the install-technology
  mismatch (matched in it/en/de/fr), the run prints ready-to-paste
  `winget uninstall --id <id> --exact` / `winget install --id <id> --exact`
  commands with the real ids plus backup/wait/UAC warnings. The
  uninstall-previous mode is never suggested (refused by winget with the
  same block, measured in the field).
- Pester tests for the winget tech-mismatch detection and leftover
  reporting, the config reader/writer, and string-table parity across
  all six cultures.
- Structured winget scan backend: when the `Microsoft.WinGet.Client`
  module is installed, upgradable packages are listed via
  `Get-WinGetPackage` instead of parsing winget's localized text table;
  missing module or failure falls back to the text parser. Selected with
  `-WingetBackend` (`auto` default, `client`, `text`) or the
  `wingetBackend` config key; the backend used is reported in the run
  result (`WingetBackend`) and the log. The install itself still goes
  through `winget.exe upgrade`.
- Gallery-ready manifest: tags, license/project/release-notes URIs and
  explicit export lists; `Test-ModuleManifest` is covered by Pester.
- Tag-triggered release workflow (`v*.*.*`): analyzer + Pester on 5.1
  and 7, tag/ModuleVersion check, optional Authenticode signing and
  gallery publish gated on secrets (see `docs/RELEASING.md`).

### Changed

- `Invoke-WuPhase`, `Invoke-StorePhase`, `Invoke-DefenderPhase` and
  `Invoke-WingetPhase` populate `$script:PhaseData` and honor `-WhatIf`.
- `ConvertFrom-WingetTable` rows now carry `From`/`To` versions.
- `Get-WingetUpgradable` accepts `-Exclude`.
- Defender phase compares signature versions before and after and says
  "already up to date" when unchanged, "old -> new" when it changed.
- Console writers (`Write-Section`, `Write-Step`, `Write-Ok`, `Write-Warn`,
  `Write-Err`) route through a quiet-aware `Write-Ui`.

### Fixed

- `Get-WinUpdateAllStatus` reported a years-old "last successful install":
  `QueryHistory` returns entries newest first, but the code read the
  oldest page. It now queries the newest entries and picks the first
  succeeded install via `Select-LastSuccessfulInstall`.
- RunResult `Started`/`Ended` are ISO 8601 strings, so the JSON report is
  identical under Windows PowerShell 5.1 and PowerShell 7; the HTML report
  prints them as `yyyy-MM-dd HH:mm:ss` and `Get-WinUpdateAllHistory` reads
  reports written by both shells (ISO strings, `\/Date()\/` strings and
  the legacy `{ value, DisplayHint, DateTime }` shape).
- The HTML report labels are localized through the string tables and the
  page carries `<html lang="...">` for the active culture.
- `Invoke-Watched` `::` status lines and heartbeats are indented like the
  rest of the console output.
- `Get-WinUpdateAllStatus` ships a `.format.ps1xml` so the nested
  PendingReboot/Defender/SystemDrive objects render readably; the returned
  object is unchanged.
- `Get-WinUpdateAllStatus` reported a running Windows Update install
  whenever `TiWorker`/`TrustedInstaller` was alive, which is almost
  always. `WuInstallRunning` now comes from
  `IUpdateInstaller.IsBusy` (true/false/$null when unknown) and the
  process check survives only as the advisory `ServicingProcessActive`
  field.

### Added (earlier on this branch)

- Initial module skeleton: `Invoke-WinUpdateAll` public command with the same
  switches as the reference single-file script (`-Auto`, `-CheckOnly`,
  `-IncludeFeatureUpdates`, `-SkipDrivers`, `-IgnorePendingReboot`,
  `-SkipWinget`, `-SkipStore`, `-SkipWindowsUpdate`, `-SkipDefender`,
  `-SelfTest`).
- Private helpers extracted for testability: `ConvertFrom-WingetTable`,
  `Get-PendingRebootState`, `Format-WuHResult`, `Invoke-Watched`,
  `Get-WingetUpgradable`.
- Pester 5 test suite covering the winget table parser (English and Italian
  headers, with and without the Source column), pending-reboot states,
  HResult formatting, the watched job runner and the module surface.
- Localized string tables (`en-US` base, `it-IT`) loaded via
  `Import-LocalizedData`; string files are UTF-8 with BOM.
- PSScriptAnalyzer settings and a GitHub Actions workflow running the analyzer
  and the tests on Windows PowerShell 5.1 and PowerShell 7.

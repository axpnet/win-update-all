# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `Invoke-WinUpdateAll -ExcludeKB <kb...>` and the `excludeKB` config key
  skip Windows Update entries by KB number (`KB5034441`, `kb5034441` or
  `5034441`). An excluded update is never selected in any mode, appears in
  the run result with `Result = 'excluded'` and gets one localized console
  line. The exclusion only affects WinUpdateAll runs: Windows Update state
  is not touched.
- `Reset-WinUpdateAllUpdateCache` repairs a stuck Windows Update: it stops
  `wuauserv`, `bits`, `cryptsvc` and `msiserver`, renames (never deletes)
  `SoftwareDistribution` and `catroot2` to `.bak-yyyyMMdd-HHmmss` and
  starts again only the services that were running before. Requires
  elevation, refuses while an install or a WinUpdateAll run is in progress,
  and honors `-WhatIf` and `-Confirm`. Returns a
  `WinUpdateAll.CacheResetResult` object.
- `Reset-WinUpdateAllUpdateCache` asks for confirmation once instead of
  once per step: declining leaves everything untouched (`Status`
  `cancelled`, a new value). Services that were running are always
  started again, including running dependents of the stopped services,
  and a service that does not come back up fails the run with a manual
  `Start-Service` hint. A failed rename rolls back the folders already
  renamed, and `-WhatIf` prints only the plan in the conditional form.

### Changed

- Two WinUpdateAll runs at the same time are now refused: `Invoke-WinUpdateAll`
  and `Reset-WinUpdateAllUpdateCache` share the named mutex
  `Global\WinUpdateAll.Run`, so an interactive run and a scheduled-task run
  cannot overlap anymore (previously only runs in the same PowerShell
  session were seen). A refused `Invoke-WinUpdateAll` ends with outcome
  `aborted` and exit code 3; a refused reset returns `Status` `refused`.

### Fixed

- `-ExcludeKB` now reads the KB number from the update metadata
  (`KBArticleIDs`) before falling back to the title: an update whose title
  carries no `KBnnnn` can be excluded too.

## [0.1.1] - 2026-12-05

First release published on the PowerShell Gallery.

### Added

- Project logo (`assets/logo.svg`) and a Windows icon shipped with the
  module; `New-WinUpdateAllShortcut` gives the desktop shortcut that icon,
  and the manifest points the PowerShell Gallery at it.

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
- `-Exclude` did not stop winget upgrades: the scan filtered excluded
  ids but the install ran `winget upgrade --all`, so excluded packages
  were upgraded anyway and vanished from the report. With a non-empty
  exclusion list the run now upgrades the scanned packages one by one;
  without exclusions `--all` is kept.
- UAC relaunch lost arguments: `Invoke-WinUpdateAllSelfElevate` repeated
  `-Exclude` once per value, which PowerShell rejects, and passed a
  relative `-ReportPath` unresolved. It now emits one `-Exclude 'a','b'`
  per parameter with apostrophe escaping and resolves the report path
  against the caller's location first.
- `-ReportPath` accepted any extension, wrote nothing for unknown ones
  and still printed "Report written". The extension is validated before
  any phase runs, relative paths resolve against `$PWD`, and both the
  JSON and HTML reports are UTF-8 without BOM on 5.1 and 7.
- `logRetention` from the JSON config was ignored on PowerShell 7,
  where integers parse as `Int64`; any integral value >= 1 is now
  accepted and invalid values warn and fall back to 15.
- `-WhatIf` and `-Confirm` were broken in several places:
  `Invoke-WinUpdateAll` read `$WhatIfPreference.IsPresent`, which is
  empty when the preference is set session-wide to `$true`; the task,
  config and shortcut cmdlets declared `SupportsShouldProcess` but
  never called `ShouldProcess`. All of them now route state changes
  through `ShouldProcess`.
- `-CheckOnly` and `-WhatIf` runs could still start a real Windows
  Update scan through the `UsoClient StartInteractiveScan` fallback
  when the COM search errored; the fallback is now skipped in both
  modes and only the search error is reported.
- `WinUpdateAll.ps1 -SelfTest` exited 3 because the self-test returned
  no result. The script entry point now lives inside the module at
  `WinUpdateAll/Scripts/WinUpdateAll.ps1` so the release zip and the
  Gallery package ship it; the root script stays a thin wrapper. It
  exits 0 when no self-test check fails, 1 otherwise.
- Under `-Quiet` the winget and Windows Update prompts asked about
  lists that were hidden in the log buffer; the lists a prompt refers
  to now go to the console whenever a prompt can appear.
- Language matching required an exact culture name, so `de-AT` or
  `pt-PT` fell back to `en-US`. There is now a shared resolver used by
  `-Language`, the `language` config key and the import-time UI culture
  detection: exact table, then the shipped table with the same
  two-letter language, then `en-US`.
- `Register-WinUpdateAllTask` / `Unregister-WinUpdateAllTask` never
  checked elevation even though the task runs with highest privileges;
  both now stop early with a localized error when elevation is missing
  (`-WhatIf` still works unelevated).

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

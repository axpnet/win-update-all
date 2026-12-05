# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.3.0] - 2026-12-05

### Added

- Real `Write-Progress` bars for interactive runs on Windows PowerShell 5.1
  and PowerShell 7: an overall "WinUpdateAll" bar tracks the four phases,
  Windows Update download and install show percent (overall and per update)
  through the WUA asynchronous API with a synchronous fallback, and winget
  upgrades packages one by one with an "n of m" bar. Bars stay off under
  `-Quiet`, on redirected output and when `$ProgressPreference` is
  `SilentlyContinue`; they never reach the log file.
- WinUpdateAll tells you when WinUpdateAll itself is out of date. At most
  once a day it asks the PowerShell Gallery for the latest stable version
  (5 second timeout, cached in
  `%LOCALAPPDATA%\WinUpdateAll\update-check.json`) and prints one notice
  line after the phases when a newer release exists. It never updates the
  module on its own: Gallery installs get `Update-Module WinUpdateAll`,
  clones and unzipped releases get the GitHub releases page. Skipped under
  `-SelfTest`, opt-out with `-SkipUpdateCheck` or the `checkForUpdate`
  config key (default `true`). `Invoke-WinUpdateAll` returns
  `ModuleVersion` and `LatestModuleVersion`, both also in the JSON and
  HTML reports and in `Get-WinUpdateAllStatus` (new `-SkipUpdateCheck`
  switch there too).
- `New-WinUpdateAllShortcut -PowerShell '5.1'|'7'` and the same parameter
  on `Register-WinUpdateAllTask` choose the shell: `5.1` keeps the
  Windows PowerShell default, `7` resolves `pwsh.exe` on PATH or at the
  standard install path and refuses with a localized error when it is
  missing, creating nothing. The `powershell` config key (`'5.1'` or
  `'7'`, default `'5.1'`) is the fallback; the parameter wins.

### Changed

- winget packages are upgraded one at a time (`winget upgrade --id <id>
  --exact`) instead of `winget upgrade --all`, inside the same single
  watched job and 45-minute limit, so the progress bar can name the
  package being installed. The outcome is still checked by the re-scan.
- The Windows Update download line names its result ("succeeded",
  "failed", ...) next to the code, and the Defender line says the
  definitions were published on that date instead of "as of".

### Fixed

- The console window and buffer are resized only when the run owns its
  window (`-ClearScreen`, which the desktop shortcut passes). In
  terminals that do not honour the resize, forcing a ~165-column buffer
  made every following line start near column 160.
- With `-ClearScreen` on a window that cannot reach 165 columns, the
  buffer is fitted to the window it got and the view starts at column 0:
  a wider buffer left a horizontal scroll bar and cut the first character
  of every line.
- With the winget text backend and nothing to upgrade, winget's own
  localized "no package found" output is no longer echoed before the
  "No updates available" line. The decision uses the parsed upgrade
  count, not the message text; the raw output stays in the log file.
- `Get-WinUpdateAllStatus` shows `LastSuccessfulWuInstall` in local time
  instead of UTC.
- `ModuleVersion` is read from the running module: with two versions
  loaded in one session it showed `System.Object[]`.
- A first `-WhatIf` run creates WinUpdateAll's own log folder instead of
  printing `What if` lines for it and running without a log.

## [0.2.1] - 2026-12-05

### Fixed

- The desktop shortcut and the scheduled task import the version-less
  module folder, so they keep working after `Update-Module` removes the
  old version folder. The shortcut icon is copied to
  `%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll.ico` and its working directory
  is the user profile. Shortcuts and tasks created by 0.2.0 or earlier
  point at a version folder: create them again once after updating.
- The Windows Update KB fallback reads localized titles: `2267602 KB`,
  `-2267602 KB` and `KB 2267602` normalize to `KB2267602`, while version
  numbers and download sizes do not match.
- The size shown next to a found update is `MinDownloadSize` when Windows
  reports one. Defender intelligence updates (the "Definition Updates"
  classification, where Windows reports no minimum size) show no size
  instead of the full signature package (about 1.5 GB).

### Added

- `Get-WinUpdateAllStatus` returns `WindowsUpdateServiceStartType`
  (`Automatic`, `Manual`, `Disabled` or `unknown`), and the console view
  explains a stopped service: `Stopped (starts on demand)` or
  `Stopped (DISABLED: Windows Update cannot run)`.

### Changed

- `PendingReboot` in the status and `Reboot` in the run result render
  readably under `Format-List *` (`Required=...; Blocking=...;
  Advisory=...`); the JSON report is unchanged.
- README: the install section explains the PSGallery trust prompt and
  the NuGet provider step Windows PowerShell 5.1 needs on a clean
  machine, and adds a short first-run guide.

## [0.2.0] - 2026-12-05

### Added

- `Invoke-WinUpdateAll -ExcludeKB <kb...>` and the `excludeKB` config key
  skip Windows Update entries by KB number (`KB5034441`, `kb5034441` or
  `5034441`). The KB is read from the update metadata (`KBArticleIDs`),
  with the title as fallback. An excluded update is never selected in any
  mode, appears in the run result with `Result = 'excluded'` and gets one
  localized console line. The exclusion only affects WinUpdateAll runs:
  Windows Update state is not touched.
- `Reset-WinUpdateAllUpdateCache` repairs a stuck Windows Update. After a
  single confirmation it stops `wuauserv`, `bits`, `cryptsvc` and
  `msiserver` (and their running dependents), renames (never deletes)
  `SoftwareDistribution` and `catroot2` to `.bak-yyyyMMdd-HHmmss`, and
  always starts again what was running. A failed rename rolls back the
  folders already renamed; a service that does not come back up fails the
  run with a manual `Start-Service` hint. Requires elevation, refuses while
  a Windows Update install or a WinUpdateAll run is in progress, and
  `-WhatIf` prints only the plan. Returns a `WinUpdateAll.CacheResetResult`
  object (`Status`: `done`, `what-if`, `cancelled`, `refused`, `failed`).
- `Invoke-WinUpdateAll -ClearScreen` clears the console before the run.

### Changed

- `Invoke-WinUpdateAll` no longer clears the console unless asked with
  `-ClearScreen`: run from a terminal it used to wipe what was on screen.
  Shortcuts made by `New-WinUpdateAllShortcut` pass `-ClearScreen`;
  shortcuts made by 0.1.x keep working and simply do not clear.
- Two WinUpdateAll runs at the same time are now refused: `Invoke-WinUpdateAll`
  and `Reset-WinUpdateAllUpdateCache` share the named mutex
  `Global\WinUpdateAll.Run`, so an interactive run and a scheduled-task run
  cannot overlap anymore. A refused `Invoke-WinUpdateAll` ends with outcome
  `aborted` and exit code 3; a refused reset returns `Status` `refused`.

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

# WinUpdateAll

[![CI](https://github.com/axpnet/win-update-all/actions/workflows/ci.yml/badge.svg)](https://github.com/axpnet/win-update-all/actions/workflows/ci.yml)

WinUpdateAll is a PowerShell module that updates winget packages, Microsoft
Store apps, Windows Update and Microsoft Defender signatures in one run. It is
designed for visible progress rather than silent automation: watched jobs print
heartbeats and enforce time limits, results are reported per package or update
where available, reboot detection separates blocking conditions from advisory
leftovers, Windows feature updates are opt-in, and winget packages left behind
are explained instead of guessed.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7
- `winget.exe` for the winget phase (App Installer; package id
  `Microsoft.WinGet.Client`)
- Administrator rights for real updates. `-CheckOnly`, `-WhatIf` and
  `-SelfTest` do not need them; without admin, `Invoke-WinUpdateAll` relaunches
  itself with UAC.

If winget is missing, the winget phase reports the problem and the other
phases still run. You can also skip it explicitly with `-SkipWinget`.

## Install

From the PowerShell Gallery, once the first release is published:

```powershell
Install-Module WinUpdateAll -Scope CurrentUser
Import-Module WinUpdateAll
```

The Gallery package is coming with the first release; it is not published
yet.

From a GitHub release zip, once a release is available:

```powershell
# Download the zip from https://github.com/axpnet/win-update-all/releases,
# extract it, then import the module manifest.
Import-Module .\WinUpdateAll\WinUpdateAll.psd1
```

From a source checkout:

```powershell
git clone https://github.com/axpnet/win-update-all.git
Import-Module .\win-update-all\WinUpdateAll\WinUpdateAll.psd1
```

## Quick start

```powershell
Invoke-WinUpdateAll                          # check, then ask before installing
Invoke-WinUpdateAll -Auto                   # install without phase prompts
Invoke-WinUpdateAll -CheckOnly -Auto        # report only; install nothing
Invoke-WinUpdateAll -WhatIf -Auto           # list what would be installed
Invoke-WinUpdateAll -Auto -ReportPath .\run.html
Invoke-WinUpdateAll -SelfTest               # built-in diagnostics
```

For Task Scheduler or scripts, use the script entry point to get a process
exit code:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinUpdateAll.ps1 -Auto -Quiet
```

## Run limits and heartbeats

Long-running operations run in separate jobs. The console prints job status
lines and a heartbeat roughly every 15 seconds for the first two
minutes, then roughly every minute. Each watched operation has a time limit:

| Operation | Limit |
| --- | --- |
| winget source update | 5 minutes |
| winget upgrade | 45 minutes |
| Windows Update search | 20 minutes |
| Windows Update install | 60 minutes, or 120 minutes with feature updates |
| Store scan trigger | 5 minutes |
| Defender signature update | 15 minutes |

The winget package-list scan and post-upgrade re-check are not separately
time-limited today. The Store limit covers starting the scan; the Store
service may continue downloading and installing in the background afterward.
A timed-out job is stopped and the run reports the phase accordingly instead
of hanging forever.

## Commands

### Invoke-WinUpdateAll

Runs the four phases and returns one `WinUpdateAll.RunResult` object on the
pipeline when the run completes in the current session. If the command
relaunches itself with UAC, the original call returns without a result; the
elevated run writes its own log and report. The object contains the
start/end time, machine, PowerShell version,
per-phase status, winget packages with from/to/result, Windows Update entries
with KB/kind/result/HResult, Defender signature before/after, reboot state,
log path, report path and outcome.

| Parameter | Effect |
| --- | --- |
| `-Auto` | Installs without the winget/Windows Update confirmation prompts. It does not reboot by itself. |
| `-CheckOnly` | Checks and reports; installs nothing. The winget source index may still be refreshed. |
| `-WhatIf` | Lists what would be installed; installs nothing and needs no admin. The winget source index may still be refreshed. |
| `-Confirm` | Common parameter accepted by the cmdlet. It does not change the module's phase prompts today; those are controlled by `-Auto`, `-CheckOnly` and `-WhatIf`. |
| `-IncludeFeatureUpdates` | Also installs Windows version/feature updates. Off by default. |
| `-SkipDrivers` | Leaves Windows Update drivers out of the install set. |
| `-IgnorePendingReboot` | Forces Windows Update even when a blocking pending reboot was found. |
| `-SkipWinget` `-SkipStore` `-SkipWindowsUpdate` `-SkipDefender` | Skips one phase. |
| `-Exclude <id...>` | Skips winget packages by exact package id. |
| `-ReportPath <file>` | Writes the result as `.json` or `.html`. |
| `-Quiet` | Keeps only the summary on the console; details go to the log. |
| `-Language <culture>` | UI culture override such as `it-IT` or `de-DE`. |
| `-SelfTest` | Runs the built-in diagnostics; does not touch updates. |

```powershell
Invoke-WinUpdateAll -Auto -Exclude 'Git.Git','7zip.7zip' -ReportPath .\run.html
$r = Invoke-WinUpdateAll -CheckOnly -Auto
$r.WingetPackages | Format-Table Id, From, To, Result
```

### Get-WinUpdateAllStatus

Read-only health check. Returns an object, also shown as a formatted list,
with pending-reboot state, Windows Update service state, last successful WU
install, Defender signature version and age, winget version, system-drive free
space and whether a Windows Update install appears to be running.

```powershell
Get-WinUpdateAllStatus
```

### Test-WinUpdateAll

Runs the self-diagnostics as a standalone command and returns one
pass/warn/fail object per check. It does not touch updates and does not need
admin. Expected duration is about one minute.

```powershell
Test-WinUpdateAll
Test-WinUpdateAll | Where-Object Result -eq 'fail'
```

`Invoke-WinUpdateAll -SelfTest` runs the same diagnostics but does not return
the structured result objects.

### Get-WinUpdateAllConfig / Set-WinUpdateAllConfig

Read or write the optional JSON config at
`%APPDATA%\WinUpdateAll\config.json`. Explicit `Invoke-WinUpdateAll`
parameters always win over the file.

```powershell
Get-WinUpdateAllConfig
Set-WinUpdateAllConfig -SkipDrivers:$true -LogRetention 30 -WhatIf
Set-WinUpdateAllConfig -Exclude 'Git.Git' -Language it-IT
Set-WinUpdateAllConfig -Clear
```

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `exclude` | string array | `[]` | Winget package ids to skip. |
| `skipDrivers` | boolean | `false` | Skip Windows Update drivers. |
| `includeFeatureUpdates` | boolean | `false` | Include Windows feature updates. |
| `skipStore` | boolean | `false` | Skip the Microsoft Store phase. |
| `skipDefender` | boolean | `false` | Skip the Defender phase. |
| `logRetention` | integer | `15` | Number of `WinUpdateAll_*.log` files to keep; minimum 1. |
| `language` | string | none | UI culture for future runs. |

Unknown keys are refused. A malformed file makes `Invoke-WinUpdateAll` warn
and use defaults; `Get-WinUpdateAllConfig` and `Set-WinUpdateAllConfig`
surface the JSON error. On `Set-WinUpdateAllConfig`, `-Language` writes the
`language` config key; it does not switch the current console language.

### Register-WinUpdateAllTask / Unregister-WinUpdateAllTask

Registers or removes a scheduled task that runs
`Invoke-WinUpdateAll -Auto -Quiet -ReportPath ...` through `powershell.exe`
(Windows PowerShell 5.1). The task uses the highest privileges, runs only
while the selected user is logged on, stores no password, and does not start
on battery power by default. The task command does not include
`-IncludeFeatureUpdates`; feature updates can still be enabled for those runs
by `includeFeatureUpdates` in the config file.

```powershell
Register-WinUpdateAllTask -At '2026-12-07 03:00' -WhatIf
Register-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -At '03:00' -Daily `
    -ReportPath 'D:\reports\wu.html'
Unregister-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -WhatIf
```

If the PC reboots or nobody is logged on at the scheduled time, the run is
skipped. `Register-WinUpdateAllTask -Language` localizes the registration
messages; the generated task does not currently embed a language override.

### New-WinUpdateAllShortcut

Creates a desktop shortcut that launches the module interactively through
`powershell.exe` and sets the `.lnk` RunAsUser flag, so Windows asks for UAC
elevation when the shortcut is launched.

```powershell
New-WinUpdateAllShortcut -WhatIf
New-WinUpdateAllShortcut -Name 'Update this PC.lnk'
```

### Get-WinUpdateAllHistory

Scans `%LOCALAPPDATA%\WinUpdateAll` recursively for JSON reports and `.log`
files and lists the most recent runs. JSON files containing a WinUpdateAll
result show their outcome; `.log` entries are marked `(log only)` and JSON
files without that result shape are ignored.

```powershell
Get-WinUpdateAllHistory -Last 10
Get-WinUpdateAllHistory -Path 'D:\reports' -Last 30
```

## Script entry point and exit codes

`WinUpdateAll.ps1` at the repository root runs the module command and exits
with a code for Task Scheduler or other scripts:

| Code | Meaning |
| --- | --- |
| 0 | success |
| 1 | failed |
| 2 | reboot required |
| 3 | aborted (no elevation, UAC cancelled or phase timeout) |

When the script is not elevated it relaunches itself with UAC; the parent
exits 3 while the elevated child writes its own result. Run scheduled tasks
elevated to get a meaningful exit code.

## Configuration file

Optional JSON file at `%APPDATA%\WinUpdateAll\config.json`:

```json
{
  "exclude": ["Git.Git", "7zip.7zip"],
  "skipDrivers": true,
  "includeFeatureUpdates": false,
  "skipStore": false,
  "skipDefender": false,
  "logRetention": 15,
  "language": "en-US"
}
```

## How it decides

### Pending reboot

Before Windows Update runs, WinUpdateAll checks two blocking registry
signals:

- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired`
- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending`

For a normal install run, either key makes the Windows Update phase report
`pending-reboot` and skip installation; reboot first, or use
`-IgnorePendingReboot` to force it. `-CheckOnly` and `-WhatIf` still search
and report instead of skipping. `PendingFileRenameOperations` is treated as
advisory only: it is usually installer leftover, not a Windows Update reboot
blocker.

### Feature updates and drivers

Windows Update results are classified as normal updates, drivers and
feature/version upgrades. Normal updates are selected by default. Drivers are
also selected unless `-SkipDrivers` or `skipDrivers` is set. Feature updates
are excluded unless `-IncludeFeatureUpdates`, `includeFeatureUpdates` in
config, or `-IncludeFeatureUpdates` at task registration is used.

### Leftover winget packages

After `winget upgrade --all`, WinUpdateAll re-checks the upgrade list and
reports each package as `updated`, `left-behind`, `skipped` or
`would-update`. For `left-behind` packages it explains the two common causes:

1. The app needs a restart and still reports the old version.
2. The new package uses a different install technology and winget cannot
   overwrite it in place.

When winget's output contains a recognized install-technology mismatch, the
run prints ready-to-paste `winget uninstall --id <id> --exact` and
`winget install --id <id> --exact` commands with the real package ids, plus
backup/wait/UAC warnings. Otherwise it prints the generic form with `<id>`.
The module never suggests `winget upgrade --uninstall-previous`; it does not
run the printed uninstall/install commands itself.

## Languages

The UI is available in six cultures: `en-US`, `it-IT`, `de-DE`, `fr-FR`,
`es-ES` and `pt-BR`. English is the base culture. Choose a language with
`-Language <culture>` or the `language` config key; use the full culture name.
Unsupported non-empty values fall back to `en-US`; an empty value means no
override. At import time the module also checks the Windows UI culture and
uses a matching table when one exists.

## Logs, reports and privacy

Console output is transcribed to
`%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll_yyyyMMdd-HHmmss.log`. The last
`logRetention` logs (default 15) are kept. Logs can contain the computer
name, update and package names/ids/versions, Windows Update titles and result
codes, Defender signature versions, file paths and error text.

`-ReportPath` writes a JSON or self-contained HTML report to the path you
choose. The HTML report uses inline CSS, localized labels and a `lang`
attribute; values are HTML-encoded. See [SECURITY.md](SECURITY.md) for the
full data-handling notes.

## Safety notes

- The Store phase cannot be checked read-only: the MDM scan can start Store
  updates directly, so `-CheckOnly` and `-WhatIf` skip it.
- The Windows Update install re-reads the update list inside the job and
  installs by UpdateID, so the selection does not go stale between search and
  install.
- For a real install, winget is run with package/source agreement flags and
  the Windows Update installer accepts EULAs for selected updates. Review
  `-CheckOnly`/`-WhatIf` output before an unattended `-Auto` run.
- `-Auto` bypasses the winget and Windows Update confirmation prompts, but it
  still requires elevation for a real run and never reboots by itself.
- Interactive runs may ask before rebooting; the reboot prompt defaults to
  No. `-Auto`, `-CheckOnly` and `-WhatIf` never schedule a reboot.
- winget package installers, Windows Update and the Store remain the trust
  boundary for the software they install. Review `-CheckOnly`/`-WhatIf`
  output and use `-Exclude` or phase skips where needed.

## Documentation

- [SECURITY.md](SECURITY.md) - security model, supported versions and
  vulnerability reporting
- [ACCESSIBILITY.md](ACCESSIBILITY.md) - console, screen reader, report and
  localization notes
- [CONTRIBUTING.md](CONTRIBUTING.md) - development setup and pull requests
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) - community standards
- [CHANGELOG.md](CHANGELOG.md) - release history
- [LICENSE](LICENSE) - GNU General Public License v3.0

## License

WinUpdateAll is free software under the GNU General Public License v3.0. It is
distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See [LICENSE](LICENSE).

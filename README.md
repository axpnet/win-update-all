<p align="center">
  <img src="assets/logo.svg" alt="" width="112" height="112">
</p>

<h1 align="center">WinUpdateAll</h1>

<p align="center">
  <a href="https://github.com/axpnet/win-update-all/actions/workflows/ci.yml"><img src="https://github.com/axpnet/win-update-all/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg" alt="License: GPL-3.0-or-later"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE.svg?logo=powershell&logoColor=white" alt="PowerShell 5.1 | 7"></a>
</p>

WinUpdateAll is a PowerShell module that updates everything Windows offers in
one run:

1. **Apps and programs**, through winget
2. **Microsoft Store apps**, through the MDM scan the Store itself uses
3. **Windows Update**, through the native COM API (`Microsoft.Update.Session`)
4. **Microsoft Defender** antivirus definitions

It is built for people who update their own machines, their clients'
machines and machines reached by a scheduled task, and who want to see what
is happening and what actually changed.

## Why it differs from a plain updater

- **No phase stays silent.** Every long operation runs in a separate job that
  prints a heartbeat with the elapsed time. Past its time limit the job is
  stopped and the run moves on instead of hanging forever.
- **Pending reboots are checked first.** When updates already installed are
  waiting for a reboot, Windows Update is skipped: installing on top of a
  pending reboot is the quickest way to long, fruitless waits and errors such
  as `0x8024200B`. Only the two registry keys Windows Update itself sets
  block the phase; `PendingFileRenameOperations` is usually installer
  leftover and is reported as advisory.
- **Windows version upgrades are opt-in.** Feature updates (for example
  "Windows 11, version 26H2") take tens of minutes and are installed only
  when you ask for them.
- **Results are per package and per update**, not one verdict for the whole
  batch.
- **Packages left behind are explained.** When winget does not manage to
  update an app, the run says which of the two usual causes applies and,
  when winget reports an install-technology mismatch, prints the exact
  commands to fix it.
- **Everything is logged**, and a JSON or HTML report can be written at the
  end of the run.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7
- `winget.exe`, which comes with App Installer (`Microsoft.AppInstaller`).
  Without it the other phases still run, but the run ends as `failed`; use
  `-SkipWinget` on machines without winget.
- Administrator rights for real updates and for registering a scheduled task.
  `-CheckOnly`, `-WhatIf` and `-SelfTest` do not need them. Started without
  them, `Invoke-WinUpdateAll` relaunches itself elevated through UAC.

Optional, recommended: the `Microsoft.WinGet.Client` PowerShell module, the
official winget module from Microsoft. When it is installed, WinUpdateAll uses
its structured objects to find upgradable packages instead of parsing
winget's text table, which depends on column widths and on the display
language. WinUpdateAll never installs it for you:

```powershell
Install-Module Microsoft.WinGet.Client -Scope CurrentUser
```

## Install

From the PowerShell Gallery:

```powershell
Install-Module WinUpdateAll -Scope CurrentUser
```

PowerShell asks whether to trust the repository 'PSGallery': it is the
standard prompt for any module from the public Gallery, so answer Yes (or
Yes to All). Marking PSGallery as trusted
(`Set-PSRepository PSGallery -InstallationPolicy Trusted`) removes the prompt
for every module, not only this one, so we do not recommend it.

On a fresh Windows PowerShell 5.1 the first `Install-Module` also asks to
install the NuGet provider: answer Yes. In a non-interactive session it
fails instead; install the provider first. PowerShell 7 does not need this
step:

```powershell
Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force
```

First run:

```powershell
Import-Module WinUpdateAll
Get-WinUpdateAllStatus               # read-only health check
Invoke-WinUpdateAll -CheckOnly -Auto # shows what would change, installs nothing
New-WinUpdateAllShortcut             # optional desktop shortcut
```

To update:

```powershell
Update-Module WinUpdateAll
```

From 0.2.1 the desktop shortcut and the scheduled task follow module
updates: they import the version-less module folder, so they keep working
after `Update-Module` removes the old version folder. Shortcuts and tasks
created by 0.2.0 or earlier point at a version folder and should be created
again once after updating.

From a GitHub release: download `WinUpdateAll-vX.Y.Z.zip` from the
[releases page](https://github.com/axpnet/win-update-all/releases), then:

```powershell
Expand-Archive .\WinUpdateAll-vX.Y.Z.zip -DestinationPath "$HOME\Documents\WindowsPowerShell\Modules"
Import-Module WinUpdateAll
```

That folder is the per-user module path of Windows PowerShell 5.1; for
PowerShell 7 use `$HOME\Documents\PowerShell\Modules`.

From a clone of this repository:

```powershell
git clone https://github.com/axpnet/win-update-all.git
Import-Module .\win-update-all\WinUpdateAll\WinUpdateAll.psd1
```

See [Verifying releases](SECURITY.md#verifying-releases) for signature
checks.

## Quick start

```powershell
Invoke-WinUpdateAll                         # check, then ask before installing
Invoke-WinUpdateAll -CheckOnly -Auto        # report only, install nothing
Invoke-WinUpdateAll -WhatIf -Auto           # list what would be installed
Invoke-WinUpdateAll -Auto                   # install without phase prompts
Invoke-WinUpdateAll -Auto -ReportPath .\run.html
Test-WinUpdateAll                           # self-diagnostics
Get-WinUpdateAllStatus                      # read-only health check
```

A good first run on a new machine is `-CheckOnly -Auto`: it shows what would
change without changing anything.

## Commands

| Command | Purpose |
| --- | --- |
| [`Invoke-WinUpdateAll`](#invoke-winupdateall) | Runs the update phases |
| [`Get-WinUpdateAllStatus`](#get-winupdateallstatus) | Read-only health check |
| [`Test-WinUpdateAll`](#test-winupdateall) | Self-diagnostics |
| [`Get-WinUpdateAllConfig`, `Set-WinUpdateAllConfig`](#configuration) | Optional saved preferences |
| [`Register-WinUpdateAllTask`, `Unregister-WinUpdateAllTask`](#scheduled-task) | Scheduled runs |
| [`New-WinUpdateAllShortcut`](#desktop-shortcut) | Desktop shortcut |
| [`Get-WinUpdateAllHistory`](#history) | Past runs |
| [`Reset-WinUpdateAllUpdateCache`](#reset-winupdateallupdatecache) | Repairs a stuck Windows Update cache |

Every command except `Unregister-WinUpdateAllTask` and
`New-WinUpdateAllShortcut` accepts `-Language <culture>` to override the
display language for that call (see [Languages](#languages)). The commands
that change something (`Set-WinUpdateAllConfig`, the scheduled task commands
and `New-WinUpdateAllShortcut`) support `-WhatIf` and `-Confirm`.

### Invoke-WinUpdateAll

Runs the four phases in order: winget, Microsoft Store, Windows Update,
Defender.

| Parameter | Effect |
| --- | --- |
| `-Auto` | Installs without the winget and Windows Update confirmation prompts. Never reboots. |
| `-CheckOnly` | Checks and reports; installs nothing. The winget source index may still be refreshed. |
| `-WhatIf` | Lists what would be installed; installs nothing and needs no admin. |
| `-IncludeFeatureUpdates` | Also installs Windows version upgrades. Off by default. |
| `-SkipDrivers` | Leaves Windows Update drivers out of the install. |
| `-IgnorePendingReboot` | Runs Windows Update even when a blocking pending reboot was found. |
| `-SkipWinget`, `-SkipStore`, `-SkipWindowsUpdate`, `-SkipDefender` | Skips one phase. |
| `-Exclude <id[]>` | winget package ids to leave alone (exact ids, as shown by `winget list`). |
| `-ExcludeKB <kb[]>` | Windows Update KB numbers to leave alone (`KB5034441`, `kb5034441` or `5034441`). The exclusion only affects WinUpdateAll runs; Windows Update state is not touched. |
| `-WingetBackend auto\|client\|text` | How upgradable packages are found: `client` uses `Microsoft.WinGet.Client`, `text` parses `winget.exe` output, `auto` (default) uses the module when installed. If the chosen backend fails, the other one is used and the result says which ran. |
| `-ReportPath <file>` | Writes a `.json` or `.html` report at the end. Other extensions are refused. |
| `-Quiet` | Keeps only prompts and the summary on the console; details go to the log. |
| `-Language <culture>` | Display language for this run. |
| `-ClearScreen` | Clears the console before the run. The desktop shortcut uses it; from a terminal the screen is left as it is. |
| `-SkipUpdateCheck` | Skips the once-a-day PowerShell Gallery check that prints a notice when a newer WinUpdateAll exists. Also settable via `checkForUpdate` in `config.json`. |
| `-SelfTest` | Runs the self-diagnostics instead of updating (same checks as `Test-WinUpdateAll`). |

```powershell
Invoke-WinUpdateAll -Auto -Exclude 'Git.Git','7zip.7zip' -ReportPath .\run.html
$r = Invoke-WinUpdateAll -CheckOnly -Auto
$r.WingetPackages | Format-Table Id, From, To, Result
```

When the run completes in the current session, the command returns one
`WinUpdateAll.RunResult` object. When it relaunches itself elevated, the
original call returns nothing and the elevated window writes its own log and
report.

| Property | Content |
| --- | --- |
| `Started`, `Ended` | ISO 8601 timestamps |
| `Machine`, `PowerShellVersion` | Where and with what it ran |
| `Outcome` | `success`, `reboot-required`, `failed` or `aborted` |
| `Phases` | One line of text per phase, as shown in the summary (localized) |
| `WingetPackages` | `Id`, `Name`, `From`, `To`, `Result`: `updated`, `left-behind`, `would-update` or `skipped` |
| `WingetBackend` | `client` or `text`: the scan backend that actually ran |
| `WindowsUpdates` | `Title`, `KB`, `Kind` (`normal`, `driver`, `feature`), `Result` (`installed`, `failed`, `would-install`, `skipped`, `excluded`), `ResultCode`, `HResult` |
| `Defender` | Signature version before and after, and a `Status` such as `updated` or `already-up-to-date` |
| `Reboot` | `Required`, plus the `Blocking` and `Advisory` reasons |
| `ModuleVersion` | The running WinUpdateAll version |
| `LatestModuleVersion` | The newest stable Gallery version, or empty when unknown or the check is off |
| `LogPath`, `ReportPath` | Where the log and the report were written |

### Get-WinUpdateAllStatus

Read-only health check, no elevation needed. Shows and returns: pending
reboot (`Required`, `Blocking` and `Advisory` reasons), Windows Update
service state (`WindowsUpdateService`) and start type
(`WindowsUpdateServiceStartType`: `Automatic`, `Manual`, `Disabled` or
`unknown`), last successful Windows Update install, Defender signature
version and age, winget version, free space on the system drive, and two
separate signals about servicing:

- `WuInstallRunning`: whether the Windows Update installer reports itself
  busy. `True`, `False`, or empty when Windows does not answer.
- `ServicingProcessActive`: whether the Windows servicing processes are
  running. They also stay alive while idle, so this is advisory only.

It also reports `ModuleVersion` (the running version) and
`LatestModuleVersion` (the newest stable Gallery version, from the same
once-a-day cached check as `Invoke-WinUpdateAll`; `-SkipUpdateCheck` or
`checkForUpdate: false` turns it off).

### Test-WinUpdateAll

Checks that the console, the job heartbeat, the job time limit and the job
output encoding work on this machine. Returns one object per check with
`pass`, `warn` or `fail`. Installs nothing, needs no admin, takes about a
minute.

```powershell
Test-WinUpdateAll | Where-Object Result -eq 'fail'
```

### Configuration

Optional preferences live in `%APPDATA%\WinUpdateAll\config.json`. Explicit
parameters of `Invoke-WinUpdateAll` always win over the file.

```powershell
Get-WinUpdateAllConfig                                  # shows Path, FromFile and the values
Set-WinUpdateAllConfig -Exclude 'Git.Git' -SkipDrivers $true
Set-WinUpdateAllConfig -WingetBackend client -Language it-IT
Set-WinUpdateAllConfig -Clear                           # back to defaults
```

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `exclude` | string array | `[]` | winget package ids to leave alone |
| `excludeKB` | string array | `[]` | Windows Update KB numbers to leave alone |
| `skipDrivers` | boolean | `false` | Leave Windows Update drivers out |
| `includeFeatureUpdates` | boolean | `false` | Install Windows version upgrades |
| `skipStore` | boolean | `false` | Skip the Microsoft Store phase |
| `skipDefender` | boolean | `false` | Skip the Defender phase |
| `logRetention` | integer | `15` | Number of log files to keep (at least 1) |
| `language` | string | none | Display language |
| `wingetBackend` | string | `auto` | `auto`, `client` or `text` |
| `checkForUpdate` | boolean | `true` | Ask the PowerShell Gallery once a day for a newer WinUpdateAll and print a notice |
| `powershell` | string | `5.1` | Shell for the desktop shortcut and the scheduled task: `5.1` or `7` (`pwsh.exe`) |

Example file:

```json
{
  "exclude": ["Git.Git", "7zip.7zip"],
  "excludeKB": ["KB5034441"],
  "skipDrivers": true,
  "logRetention": 30,
  "language": "en-US",
  "wingetBackend": "auto",
  "checkForUpdate": true,
  "powershell": "5.1"
}
```

The file is validated as a whole. If it is not valid JSON or contains an
unknown key, `Invoke-WinUpdateAll` warns and runs with the defaults, while
`Get-WinUpdateAllConfig` and `Set-WinUpdateAllConfig` show the error.

### Scheduled task

`Register-WinUpdateAllTask` creates a task that runs
`Invoke-WinUpdateAll -Auto -Quiet -ReportPath <file>` with Windows PowerShell
5.1 (`powershell.exe -NoProfile -ExecutionPolicy Bypass`) by default;
`-PowerShell 7` (or `"powershell": "7"` in `config.json`) targets `pwsh.exe`
instead and refuses when it is not installed. Registering and
removing the task need an elevated window; `-WhatIf` previews work without.

```powershell
Register-WinUpdateAllTask -At '03:00' -Daily -WhatIf     # preview
Register-WinUpdateAllTask -At '03:00' -Daily
Register-WinUpdateAllTask -At '2026-12-07 03:00'         # once
Unregister-WinUpdateAllTask
```

| Parameter | Default | Meaning |
| --- | --- | --- |
| `-At` | required | Start time; with `-Daily` only the time of day counts |
| `-Daily` | off | Repeat every day instead of once |
| `-TaskName` | `WinUpdateAll` | Task name, also for `Unregister-WinUpdateAllTask` |
| `-ReportPath` | `%LOCALAPPDATA%\WinUpdateAll\Reports\WinUpdateAll-report.json` | Report of each run; a fixed name is overwritten every time |
| `-IncludeFeatureUpdates` | off | Adds the switch to the task |
| `-Force` | off | Replaces an existing task with the same name |
| `-Language` | none | Language of the registration messages only |
| `-PowerShell` | `5.1` | Shell for the task: `5.1` or `7` (`pwsh.exe`); the config key `powershell` is the fallback |

How the task runs:

- as the user who registered it, with highest privileges, only while that
  user is logged on; no password is stored
- not on battery power, and it stops if the computer switches to battery
- if the computer is off or nobody is logged on at that time, the run is
  skipped
- the task reads `config.json` like any other run, so `includeFeatureUpdates`
  there also enables feature updates for scheduled runs
- the task imports the version-less module folder, so it follows
  `Update-Module`; tasks created by 0.2.0 or earlier point at a version
  folder and should be registered again once after updating

### Desktop shortcut

`New-WinUpdateAllShortcut` creates a shortcut that opens an interactive run
in Windows PowerShell 5.1 and asks for elevation when launched.
`-PowerShell 7` (or `"powershell": "7"` in `config.json`) targets `pwsh.exe`
instead and refuses when it is not installed. It starts
the run on a clean window (`-ClearScreen`). Like the task, it imports the
version-less module folder so it survives `Update-Module`; the icon is
copied to `%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll.ico` and the working
directory is your user profile, not the module folder. Shortcuts created by
0.2.0 or earlier should be created again once after updating.

```powershell
New-WinUpdateAllShortcut                        # WinUpdateAll.lnk on the desktop
New-WinUpdateAllShortcut -Name 'Update this PC.lnk' -Path 'D:\Tools'
New-WinUpdateAllShortcut -PowerShell 7    # run under pwsh.exe instead
```

### History

`Get-WinUpdateAllHistory` lists recent runs (`Time`, `Machine`, `Outcome`,
`Reboot`, `ReportPath`) from JSON reports and logs under
`%LOCALAPPDATA%\WinUpdateAll`, or under `-Path`. Logs without a JSON report
are listed as `(log only)`.

```powershell
Get-WinUpdateAllHistory              # last 10
Get-WinUpdateAllHistory -Last 30 -Path 'D:\reports'
```

### Reset-WinUpdateAllUpdateCache

The classic repair for a stuck Windows Update: downloads that never finish
or 0x80070002 / 0x8024xxxx loops. It records the state of `wuauserv`, `bits`,
`cryptsvc` and `msiserver`, stops the ones that are running, renames (never
deletes) `%WINDIR%\SoftwareDistribution` and `%WINDIR%\System32\catroot2` to
`<name>.bak-yyyyMMdd-HHmmss` and starts again only the services that were
running before. The old folders are kept on purpose: delete the `.bak-*`
folders by hand once updates work again.

The command needs an elevated session, refuses to run while a Windows
Update install or a WinUpdateAll run is in progress, and asks for
confirmation once before touching anything (`-Confirm:$false` skips the
prompt, a single No leaves the system untouched). Running services that
depend on the stopped ones are restarted too, and a failed rename rolls
back the folders already renamed. `-WhatIf` prints only the plan in the
conditional form. It returns a `WinUpdateAll.CacheResetResult` object
with the per-service before/after state, the renamed folders and a
`Status` of `done`, `what-if`, `cancelled`, `refused` or `failed`.

```powershell
Reset-WinUpdateAllUpdateCache -WhatIf
Reset-WinUpdateAllUpdateCache -Confirm:$false
```

## Running from a script or Task Scheduler

`WinUpdateAll.ps1` runs the module and turns the outcome into a process exit
code. It takes the same parameters as `Invoke-WinUpdateAll`. In an installed
copy it is `Scripts\WinUpdateAll.ps1` inside the module folder; in a clone of
the repository, `WinUpdateAll.ps1` at the root does the same.

```powershell
$script = Join-Path (Get-Module WinUpdateAll -ListAvailable)[0].ModuleBase 'Scripts\WinUpdateAll.ps1'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Auto -Quiet
```

| Code | Meaning |
| --- | --- |
| 0 | Success (with `-SelfTest`: no check failed) |
| 1 | Something failed (with `-SelfTest`: at least one check failed) |
| 2 | Nothing failed, but a reboot is required |
| 3 | Aborted: no elevation, UAC cancelled, a phase timed out or another WinUpdateAll run is already in progress |

Started without elevation, the script relaunches itself through UAC and the
first process exits with 3 while the elevated one carries on. For a
meaningful exit code, start it elevated.

## How it decides

### Time limits and heartbeats

Long operations run in separate jobs. The console prints a heartbeat about
every 15 seconds for the first two minutes, then about every minute.

| Operation | Limit |
| --- | --- |
| winget source update | 5 minutes |
| winget upgrade | 45 minutes |
| Windows Update search | 20 minutes |
| Windows Update install | 60 minutes, 120 with feature updates |
| Microsoft Store scan request | 5 minutes |
| Defender signature update | 15 minutes |

A timed-out source update is skipped silently and the run continues; any
other timeout ends the run as `aborted`. Stopping a Windows Update job does
not stop work already handed to the Windows Update service, which may finish
in the background. The winget package-list scan and the check after the
upgrade have no limit of their own yet.

### Progress bars

Interactive runs show standard `Write-Progress` bars: an overall "WinUpdateAll"
bar tracks the four phases, and each long phase gets its own bar. Windows Update
shows download and install percent (overall and per update), winget shows
"n of m: package" while upgrading one package at a time. Progress is relayed
out of the background jobs to the console on both Windows PowerShell 5.1 and
PowerShell 7.

Bars are off under `-Quiet` (the scheduled task uses it), when the console
output is redirected, or when `$ProgressPreference = 'SilentlyContinue'` is
set. They never go to the log file; the heartbeat lines stay as they are.
Store and Defender report heartbeats only, no percent exists for them.

### Pending reboot

Before Windows Update runs, two registry keys are checked:

- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired`
- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending`

If either exists, a real run skips the Windows Update install: reboot first,
or use `-IgnorePendingReboot`. `-CheckOnly` and `-WhatIf` still search and
report. `PendingFileRenameOperations` is reported as advisory and never
blocks.

### What gets installed from Windows Update

Updates are classified as normal updates, drivers and feature (version)
updates. Normal updates are always selected. Drivers are selected unless
`-SkipDrivers` or `skipDrivers` is set. Feature updates are selected only with
`-IncludeFeatureUpdates` or `includeFeatureUpdates`.

The install re-reads the update list inside the job and installs by
UpdateID, so the selection cannot go stale between search and install.

### Microsoft Store

The Store scan cannot be run read-only: the request starts Store updates
directly, which the Store then downloads and installs in the background. For
that reason `-CheckOnly` and `-WhatIf` skip the Store phase.

### Packages left behind

After the upgrade, WinUpdateAll checks again which packages still have an
update available. For each one left behind it explains the two usual causes:

1. the app needs a restart and still reports the old version: restart it, or
   reboot, and check again;
2. the new version uses a different install technology and winget will not
   replace it in place.

When winget's own output declares the second cause, the run prints
ready-to-paste `winget uninstall --id <id> --exact` and
`winget install --id <id> --exact` commands with the real ids, plus three
warnings: back up the app's data first, wait for the old folder to disappear
between the two commands, and look for a hidden UAC prompt if the install
seems stuck. WinUpdateAll never runs these commands itself and never suggests
`winget upgrade --uninstall-previous`, which winget refuses in this case.
The second cause is recognized in winget's English, Italian, German and
French output; in other languages the run prints the generic form with
`<id>`.

## Languages

Messages are available in English (`en-US`), Italian (`it-IT`), German
(`de-DE`), French (`fr-FR`), Spanish (`es-ES`) and Brazilian Portuguese
(`pt-BR`). By default the module follows the Windows display language. Use
`-Language` on a command, or the `language` config key, to choose another.
A culture without its own table uses the table of the same language when
there is one (`de-AT` uses `de-DE`), otherwise English.

## Staying up to date

WinUpdateAll updates everything on the PC, including itself: at most once a
day it asks the PowerShell Gallery for the latest stable version and prints
one notice line when a newer release exists. It never updates the module on
its own. The answer is cached in
`%LOCALAPPDATA%\WinUpdateAll\update-check.json`, so the Gallery is contacted
at most once every 24 hours.

```powershell
Update-Module WinUpdateAll                              # Gallery install
Set-WinUpdateAllConfig -CheckForUpdate:$false           # turn the notice off
Invoke-WinUpdateAll -SkipUpdateCheck                    # or per run
```

When the module was not installed from the Gallery (a clone or an unzipped
release) the notice points to the
[GitHub releases page](https://github.com/axpnet/win-update-all/releases)
instead of `Update-Module`. For e-mail notices about new releases, watch the
repository on GitHub: **Watch > Custom > Releases**.

## Logs, reports and privacy

Each run writes a transcript to
`%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll_yyyyMMdd-HHmmss.log`; the newest
`logRetention` logs (default 15) are kept. With `-ReportPath`, a JSON or a
self-contained HTML report is written as UTF-8.

Logs and reports contain the computer name, the names and versions of
installed software, update titles, result codes and file paths. Read them
before sharing them. WinUpdateAll sends nothing anywhere except one thing:
to learn whether a newer WinUpdateAll exists, it contacts the PowerShell
Gallery at most once a day, reads the latest version number and sends
nothing else. Turn it off with `Set-WinUpdateAllConfig -CheckForUpdate:$false`
or `-SkipUpdateCheck`. See [SECURITY.md](SECURITY.md) for what runs and what
is stored.

## Safety notes

- A real run accepts the winget package and source agreements and the
  license terms of the selected Windows updates. Look at a `-CheckOnly` run
  before the first unattended `-Auto` run on a machine.
- WinUpdateAll never reboots by itself. At the end of an interactive run that
  needs a reboot it asks, with No as the default; answering yes restarts the
  computer after 30 seconds (`shutdown /a` cancels it).
- The software that gets installed comes from winget, Windows Update and the
  Microsoft Store, and is as trustworthy as those sources. Use `-Exclude` or
  the `-Skip*` switches where needed.

## FAQ

**An app is still on the old version after the run. Why?**
Either it needs a restart, or the new version uses a different install
technology. The run output says which case applies and, for the second,
prints the commands to fix it. See [Packages left behind](#packages-left-behind).

**Can it run unattended?**
Yes: register a [scheduled task](#scheduled-task), or call
`WinUpdateAll.ps1 -Auto -Quiet` from your own automation and read the exit
code.

**Why did Windows Update do nothing?**
Most often a reboot is pending from an earlier install. `Get-WinUpdateAllStatus`
shows it; reboot and run again.

**Where are the logs?**
In `%LOCALAPPDATA%\WinUpdateAll`. `Get-WinUpdateAllHistory` lists the recent
runs.

## Documentation

- [ROADMAP.md](ROADMAP.md): where the project is going
- [SECURITY.md](SECURITY.md): security model and how to report a vulnerability
- [ACCESSIBILITY.md](ACCESSIBILITY.md): console, screen readers, reports and languages
- [CONTRIBUTING.md](CONTRIBUTING.md): development setup, tests and pull requests
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md): community standards
- [CHANGELOG.md](CHANGELOG.md): release history
- [docs/RELEASING.md](docs/RELEASING.md): how releases are made

## License

WinUpdateAll is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version (SPDX: `GPL-3.0-or-later`).

It is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR
A PARTICULAR PURPOSE. See [LICENSE](LICENSE) for the full text.

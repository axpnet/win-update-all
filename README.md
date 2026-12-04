# WinUpdateAll

A PowerShell module that updates everything Windows offers in one run:

1. **Apps and programs** — winget
2. **Microsoft Store apps** — MDM/WinRT scan
3. **Windows Update** — the native COM API (`Microsoft.Update.Session`)
4. **Microsoft Defender** — antivirus definitions

It is built for people who run it by hand on their own machines, on clients'
machines, and from scheduled tasks: visible progress, time limits, honest
per-update results, sane reboot logic, and a machine-readable report at the
end.

## Why it differs from a plain updater

- **No phase can stay silent.** Every long operation runs in a separate job
  and the window prints a heartbeat with the elapsed time; past a per-phase
  time limit the job is stopped and the run moves on instead of hanging
  forever.
- **Pending reboots are detected first.** If updates are already installed
  and waiting for the reboot, Windows Update is skipped: reinstalling on top
  of a pending reboot is the fastest way to get `0x8024200B` and long
  fruitless waits. Only the `RebootRequired` and `RebootPending` registry
  keys block; `PendingFileRenameOperations` is almost always installer
  leftover and counts as a warning, not a block.
- **The Windows version upgrade is treated separately.** Feature updates
  (for example "Windows 11, version 26H2") take tens of minutes and are not
  installed unless you ask for them — never from a scheduled task unless you
  explicitly enable them.
- **The outcome is per single update**, not one verdict for the whole batch.
- **Leftover winget packages get real advice.** When an app stays behind,
  the two possible causes are explained and, when winget declares the
  install-technology mismatch, ready-to-paste `winget uninstall`/`install`
  commands with the real package ids are printed.
- **Everything is logged** to `%LOCALAPPDATA%\WinUpdateAll\`, and a JSON or
  HTML report can be written next to it.

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 or PowerShell 7
- Administrator rights for real updates (`-CheckOnly`, `-WhatIf` and
  `-SelfTest` do not need them; without admin the command relaunches itself
  with UAC)

## Install

From the PowerShell Gallery (once published):

```powershell
Install-Module WinUpdateAll -Scope CurrentUser
Import-Module WinUpdateAll
```

Or from a GitHub Release zip:

```powershell
# download WinUpdateAll-vX.Y.Z.zip from the releases page, then:
Expand-Archive .\WinUpdateAll-vX.Y.Z.zip -DestinationPath $env:USERPROFILE\Modules
Import-Module "$env:USERPROFILE\Modules\WinUpdateAll\WinUpdateAll.psd1"
```

From a clone of this repository:

```powershell
Import-Module .\WinUpdateAll\WinUpdateAll.psd1
```

**Recommended, optional:** `Install-Module Microsoft.WinGet.Client -Scope CurrentUser`.
It is the official winget PowerShell module; when present, the winget
scan uses its structured objects instead of parsing winget's text table
(`-WingetBackend` / the `wingetBackend` config key control this; the
module never installs it for you).

## Quick start

```powershell
Invoke-WinUpdateAll                          # asks before installing
Invoke-WinUpdateAll -Auto                   # installs everything, no prompts
Invoke-WinUpdateAll -CheckOnly -Auto        # reports only, installs nothing
Invoke-WinUpdateAll -WhatIf -Auto           # lists what would be installed
Invoke-WinUpdateAll -Auto -ReportPath .\run.html   # HTML report afterwards
Invoke-WinUpdateAll -SelfTest               # built-in diagnostics
```

Or run it as a script, which also gives you a process exit code:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinUpdateAll.ps1 -Auto -Quiet
```

## Commands

### Invoke-WinUpdateAll

Runs the four phases. Returns one `WinUpdateAll.RunResult` object on the
pipeline (start/end time, machine, PowerShell version, per-phase status,
winget packages with from/to/result, Windows Update entries with KB, kind
and HResult, Defender signature before/after, reboot state with blocking and
advisory reasons, log path).

| Parameter | Effect |
| --- | --- |
| `-Auto` | Installs everything without asking for confirmation |
| `-CheckOnly` | Only checks; installs nothing |
| `-WhatIf` | Lists what would be installed; changes nothing |
| `-Confirm` | Forces the interactive confirmation prompts |
| `-IncludeFeatureUpdates` | Also installs the Windows version upgrade |
| `-SkipDrivers` | Leaves drivers alone |
| `-IgnorePendingReboot` | Forces Windows Update even with a pending reboot |
| `-SkipWinget` `-SkipStore` `-SkipWindowsUpdate` `-SkipDefender` | Skip a single phase |
| `-Exclude <id...>` | Winget package ids to leave alone (exact match) |
| `-ReportPath <file>` | Writes the result as `.json` or `.html` |
| `-Quiet` | Only the summary on the console; details go to the log |
| `-Language <culture>` | UI culture override (`it-IT`, `de-DE`, `fr-FR`, `es-ES`, `pt-BR`) |
| `-WingetBackend <auto\|client\|text>` | Winget scan backend (`auto` = client module if installed, else text) |
| `-SelfTest` | Self-diagnostics; alias for `Test-WinUpdateAll` |

```powershell
Invoke-WinUpdateAll -Auto -Exclude 'Git.Git','7zip.7zip' -ReportPath .\run.html
$r = Invoke-WinUpdateAll -CheckOnly -Auto
$r.WingetPackages | Format-Table Id, From, To, Result
```

### Get-WinUpdateAllStatus

Read-only health check; no elevation needed where possible. Returns an
object (and prints a pretty table) with: pending reboot (blocking and
advisory, with reasons), Windows Update service state, last successful WU
install date, Defender signature version and age, winget version, free space
on the system drive, and whether a WU install is already running.

```powershell
Get-WinUpdateAllStatus
```

### Test-WinUpdateAll

The built-in self-diagnostics as its own command: console, job heartbeat,
job time limit and job output encoding. Returns pass/fail per check. Does
not touch any update and does not need admin. `-SelfTest` on
`Invoke-WinUpdateAll` still works as an alias.

```powershell
Test-WinUpdateAll
```

### Get-WinUpdateAllConfig / Set-WinUpdateAllConfig

Optional JSON config at `%APPDATA%\WinUpdateAll\config.json`. Explicit
parameters on `Invoke-WinUpdateAll` always win over the file.

```powershell
Get-WinUpdateAllConfig
Set-WinUpdateAllConfig -SkipDrivers:$true -LogRetention 30 -WhatIf
Set-WinUpdateAllConfig -Exclude 'Git.Git' -Language it-IT
Set-WinUpdateAllConfig -Clear
```

Supported keys: `exclude`, `skipDrivers`, `includeFeatureUpdates`,
`skipStore`, `skipDefender`, `logRetention` (default 15), `language`,
`wingetBackend` (`auto`, `client` or `text`).
Unknown keys in the file are refused with a clear message.

### Register-WinUpdateAllTask / Unregister-WinUpdateAllTask

Scheduled task that runs `Invoke-WinUpdateAll -Auto -ReportPath ...` at a
chosen time, with highest privileges, on AC power only by default.
Feature updates are never enabled in a task unless you ask for them.

```powershell
Register-WinUpdateAllTask -At '2026-12-07 03:00' -WhatIf   # preview the task
Register-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -At '03:00' -Daily `
    -ReportPath 'D:\reports\wu.html'
Unregister-WinUpdateAllTask -TaskName 'WinUpdateAll Nightly' -WhatIf
```

`-IncludeFeatureUpdates` exists but is off by default on purpose: a
scheduled feature update takes tens of minutes.

The task is registered with `-LogonType Interactive`: it runs only while
you are logged on and no password is stored. If the PC reboots or nobody
is logged on at the scheduled time, the run is skipped. Running whether
or not someone is logged on (for example as `SYSTEM`) is possible but a
deliberate non-default: it widens what unattended code can touch.

### New-WinUpdateAllShortcut

Desktop shortcut that launches the module command interactively, elevated
via the .lnk RunAsUser flag with `powershell.exe`.

```powershell
New-WinUpdateAllShortcut -WhatIf
New-WinUpdateAllShortcut -Name 'Aggiorna PC.lnk'
```

### Get-WinUpdateAllHistory

Reads the last N JSON reports / logs and lists runs with their outcome.

```powershell
Get-WinUpdateAllHistory -Last 10
```

## Script entry point and exit codes

`WinUpdateAll.ps1` at the repository root runs the module command and exits
with a code, for Task Scheduler or other scripts:

| Code | Meaning |
| --- | --- |
| 0 | everything fine |
| 1 | something failed |
| 2 | nothing failed but a reboot is required |
| 3 | run aborted (no elevation, UAC cancelled, phase timeout) |

Note: when the script is not elevated it relaunches itself with UAC and the
parent exits 3 while the elevated child keeps running and writes its own
report; run scheduled tasks elevated to get a meaningful exit code.

## Configuration file

`%APPDATA%\WinUpdateAll\config.json`, optional. Example:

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

## Languages

UI languages: `en-US` (base), `it-IT`, `de-DE`, `fr-FR`, `es-ES`, `pt-BR`.
Override with `-Language` or the `language` config key; unknown cultures
fall back to `en-US`. All tables carry the same keys — a Pester test fails
on any missing or extra key.

## Security

- The module elevates only to do what you asked: installing updates,
  writing the scheduled task or the shortcut. `-CheckOnly`, `-WhatIf`
  and `-SelfTest` never need admin and never install anything.
- It never reboots the machine by itself: a reboot is offered only at
  the end of an interactive run and only after your confirmation.
- It never installs `Microsoft.WinGet.Client` or any other module on
  its own; the structured winget backend is used only when you install
  it yourself.
- Scheduled tasks run only while you are logged on (`Interactive`
  logon type); no password is stored.
- Releases from `v0.1.0` on are Authenticode-signed when the release
  secrets are configured. Verify a downloaded copy with:

  ```powershell
  Get-AuthenticodeSignature .\WinUpdateAll\WinUpdateAll.psd1
  ```

  `Status` should read `Valid` (or `UnknownError` for a self-signed
  dev certificate — check the signer yourself in that case).

## Safety notes

- The Store phase cannot be checked read-only: the MDM scan installs updates
  directly, so it is skipped under `-CheckOnly`.
- The WU install re-reads the update list inside the job and installs by
  UpdateID, so the selection cannot go stale between search and install.
- If winget reports an app still behind after the upgrade, the output
  explains the two possible causes:
  1. the app needs a restart and still reports the old version — reboot and
     re-check;
  2. the new version uses a different install technology and winget will
     not overwrite it. In that case only `winget uninstall --id <id> --exact`
     followed by `winget install --id <id> --exact` gets through, with the
     real ids printed for you. Back up the app's data first (some
     uninstallers also delete `%APPDATA%\<app>`), wait for the old install
     folder to disappear before installing, and check for a UAC prompt
     hidden in the taskbar if the install seems stuck.
- The module **never** suggests `winget upgrade --uninstall-previous` for
  this case: measured in the field, winget refuses it with the same block.
- The module never reboots the machine by itself unless you confirm at the
  end of an interactive run.
- Scheduled tasks never enable feature updates unless asked.

## FAQ

**An app is still on the old version after the run — why?**
Either it needs a restart (winget still sees the old version until the app
restarts) or the new package uses a different install technology and winget
cannot overwrite in place. The run output tells you which case applies and,
for the second, prints the exact uninstall/install commands.

**Can I run it unattended?**
Yes: `Invoke-WinUpdateAll -Auto -Quiet -ReportPath .\run.json` from a
scheduled task or `WinUpdateAll.ps1` for a real exit code.

**Where are the logs?**
`%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll_*.log`; the last `logRetention`
files (default 15) are kept. JSON/HTML reports go wherever `-ReportPath`
points.

## Development

```powershell
# lint (must report nothing)
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1

# tests (Pester 5, on both shells)
Invoke-Pester ./tests
```

CI runs both on `windows-latest` for Windows PowerShell 5.1 and PowerShell 7.

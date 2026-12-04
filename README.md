# WinUpdateAll

A PowerShell module that updates everything Windows offers in one run:

1. **Apps and programs** — winget
2. **Microsoft Store apps** — MDM/WinRT scan
3. **Windows Update** — the native COM API (`Microsoft.Update.Session`)
4. **Microsoft Defender** — antivirus definitions

It started as a single-file script hardened against real failures on Windows
10 and 11, and is now published as a module with unit tests, lint and CI.
Behaviour is unchanged; only the shape is new.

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
  installed unless you ask for them.
- **The outcome is per single update**, not one verdict for the whole batch.
- **Everything is logged** to `%LOCALAPPDATA%\WinUpdateAll\`.

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 or PowerShell 7
- Administrator rights for real updates (`-CheckOnly` and `-SelfTest` do not
  need them; without admin the command relaunches itself with UAC)

## Usage

```powershell
Import-Module .\WinUpdateAll\WinUpdateAll.psd1

Invoke-WinUpdateAll                          # asks before installing
Invoke-WinUpdateAll -Auto                   # installs everything, no prompts
Invoke-WinUpdateAll -CheckOnly              # reports only, installs nothing
Invoke-WinUpdateAll -Auto -IncludeFeatureUpdates   # also the version upgrade
Invoke-WinUpdateAll -SelfTest               # built-in diagnostics
Invoke-WinUpdateAll -SkipWinget -SkipStore -SkipWindowsUpdate -SkipDefender
```

### Parameters

| Parameter | Effect |
| --- | --- |
| `-Auto` | Installs everything without asking for confirmation |
| `-CheckOnly` | Only checks; installs nothing |
| `-IncludeFeatureUpdates` | Also installs the Windows version upgrade |
| `-SkipDrivers` | Leaves drivers alone |
| `-IgnorePendingReboot` | Forces Windows Update even with a pending reboot |
| `-SkipWinget` `-SkipStore` `-SkipWindowsUpdate` `-SkipDefender` | Skip a single phase |
| `-SelfTest` | Self-diagnostics; touches no update, needs no admin |

## Safety notes

- The Store phase cannot be checked read-only: the MDM scan installs updates
  directly, so it is skipped under `-CheckOnly`.
- The WU install re-reads the update list inside the job and installs by
  UpdateID, so the selection cannot go stale between search and install.
- If winget reports an app still behind after the upgrade, the output lists
  the two possible causes and the exact `winget upgrade --uninstall-previous`
  command — only for apps that do not lose data or settings.
- The module never reboots the machine by itself unless you confirm at the
  end of an interactive run.

## Development

```powershell
# lint (must report nothing)
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1

# tests (Pester 5, on both shells)
Invoke-Pester ./tests
```

CI runs both on `windows-latest` for Windows PowerShell 5.1 and PowerShell 7.

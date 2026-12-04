# Security Policy

## Supported versions

While the project is in the `0.x` series, only the latest minor release line
receives fixes. Earlier `0.x` minors and unreleased source snapshots are not
supported.

| Version | Supported |
| --- | --- |
| 0.1.x | Yes |
| Unreleased source snapshots | No |

## Reporting a vulnerability

Report vulnerabilities privately through GitHub private vulnerability
reporting: open the repository's **Security** tab and choose **Report a
vulnerability**. Do not open a public issue for a suspected vulnerability.
If that option is not available, open an issue that only asks for a private
contact, without any detail of the problem.

Please include:

- the WinUpdateAll version or commit you tested
- Windows edition/build and PowerShell version (`$PSVersionTable`)
- whether you ran from the PowerShell Gallery, a release package or source
- a minimal reproduction using `-CheckOnly` or `-SelfTest` where possible
- relevant log/report excerpts with personal data removed

Response expectations are modest: the maintainers will try to acknowledge a
report within a few days and will work on it on a best-effort basis. There is
no guaranteed fix deadline before the first stable release line exists.

## Security model

### Why it needs administrator rights

Real updates need elevation because they change system state:

- winget package installation can write to Program Files and invoke
  installers.
- The Microsoft Store phase uses the elevated MDM bridge.
- Windows Update download/install uses the Windows Update COM API.
- Defender signature updates use Defender cmdlets.

`Invoke-WinUpdateAll` relaunches itself with UAC when it is not elevated,
except for `-CheckOnly`, `-WhatIf` and `-SelfTest`, which do not install.
Cancelling UAC aborts the run.

### What it runs

WinUpdateAll delegates updates to Windows and winget components:

| Area | What is invoked |
| --- | --- |
| winget | `winget.exe source update --disable-interactivity`. The scan and the check after the upgrade use `Get-WinGetPackage -Source winget` from the `Microsoft.WinGet.Client` module when it is installed, otherwise `winget.exe upgrade --include-unknown --accept-source-agreements --disable-interactivity --source winget`. The install runs `winget.exe upgrade --all --source winget --include-unknown --silent --accept-package-agreements --accept-source-agreements --disable-interactivity`, or the same command with `--id <id> --exact` for each package when `-Exclude` is in use. |
| Windows Update | `Microsoft.Update.Session` COM search (`IsInstalled=0 AND IsHidden=0`), download and install of selected UpdateIDs. The installer re-reads the list and accepts update EULAs before installing. If the COM search returns an error during a real run, it starts `UsoClient.exe StartInteractiveScan` as a fallback, which lets Windows apply its own update policy; `-CheckOnly` and `-WhatIf` only report the error. A search timeout never starts the fallback. |
| Microsoft Store | `Get-CimInstance`/`Invoke-CimMethod` against `MDM_EnterpriseModernAppManagement_AppManagement01.UpdateScanMethod`. Windows Store components handle the rest in the background. |
| Defender | `Get-MpComputerStatus` and `Update-MpSignature`. |
| Status/history | Read-only WU history queries, Defender status, `winget.exe --version`, disk and process checks, and local report/log parsing. |

The winget install command asks winget to run silently and non-interactively
and accepts package/source agreements. Individual vendor installers may still
perform their own elevation or fail if they require interaction.

### What it never does on its own

- It does not install Windows feature/version updates unless you pass
  `-IncludeFeatureUpdates`, set `includeFeatureUpdates` in config, or register
  a task with `-IncludeFeatureUpdates`.
- It does not add `-IncludeFeatureUpdates` to task actions unless you pass
  `-IncludeFeatureUpdates` at registration. The task still reads
  `config.json`, so `includeFeatureUpdates` there can enable feature updates
  for scheduled runs.
- It does not invoke `winget uninstall` itself. When winget leaves a package
  behind, it may print suggested `winget uninstall`/`winget install`
  commands for you to run yourself.
- It does not reboot the computer unless an interactive run reaches the end,
  a reboot is required, and you answer yes to the reboot prompt. `-Auto`,
  `-CheckOnly`, `-WhatIf` and scheduled-task runs do not schedule a reboot.
- It does not add telemetry or phone home directly. The module contains no
  HTTP/network client calls of its own; network activity comes from winget,
  Windows Update, Store/MDM, Defender or `UsoClient` when those tools run.
- It does not change Windows Update policies, Defender settings, Store
  policies or winget sources/settings.

### Data written locally

- Logs: `%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll_yyyyMMdd-HHmmss.log`.
  These are console transcripts and can contain the computer name, update and
  package names/ids/versions, Windows Update titles and result codes,
  Defender signature versions, file paths and error text.
- Log retention: the newest `logRetention` logs are kept; default is 15 and
  the minimum is 1.
- Reports: `-ReportPath` writes `.json` or self-contained `.html` wherever
  you choose. JSON contains the `WinUpdateAll.RunResult` fields described in
  [README.md](README.md). The HTML report uses inline CSS, localized labels,
  a `lang` attribute and HTML-encoded values.
- Config: `%APPDATA%\WinUpdateAll\config.json` stores only the documented
  preference keys; it should not contain secrets.
- Scheduled-task reports default to
  `%LOCALAPPDATA%\WinUpdateAll\Reports\WinUpdateAll-report.json` unless you
  pass another `-ReportPath`.

Review logs and reports before sharing them; they can contain machine and
software inventory details.

### Scheduled task identity

`Register-WinUpdateAllTask` must be run elevated. It creates a task that runs
as the user who registered it, with the highest privileges. It uses `powershell.exe`,
`-NoProfile` and `-ExecutionPolicy Bypass` for that process only, imports the
module from its current path and runs `Invoke-WinUpdateAll -Auto -Quiet
-ReportPath ...`. The task:

- runs only while that user is logged on
- stores no password
- does not start on battery power, and stops if the computer switches to
  battery
- passes `-IncludeFeatureUpdates` only when registered with it (the
  `includeFeatureUpdates` config key still applies, see above)

Because the action embeds the module and report paths, review the generated
task before relying on it, and re-register if the module folder moves.

### Verifying releases

Releases are Authenticode-signed only once a code-signing certificate is
configured for the project; until then releases are unsigned. The zip itself is not signed: the signatures are on the module
files inside it. After extracting, check every file:

```powershell
Get-ChildItem .\WinUpdateAll -Recurse -Include *.ps1,*.psm1,*.psd1,*.ps1xml |
    Get-AuthenticodeSignature |
    Format-Table Status, @{ n = 'Signer'; e = { $_.SignerCertificate.Subject } }, Path
```

Every file must show `Valid` and the expected signer. Do not use a copy that
shows `NotSigned`, `HashMismatch` or an untrusted signer.

## Scope

Vulnerabilities in winget, Windows Update, Microsoft Store, Defender or
Windows itself should be reported to the corresponding vendor. Report to this
project when WinUpdateAll's own code creates, exposes or worsens a security
problem.

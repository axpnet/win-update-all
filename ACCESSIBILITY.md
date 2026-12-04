# Accessibility

WinUpdateAll is a console application. It writes plain text to the console,
creates transcript logs and can write JSON or HTML reports. This document
describes what is available today and where the current implementation has
gaps.

## Color and text

WinUpdateAll's own status writers are not color-only:

- `Write-Ok` prints `[OK]`
- `Write-Warn` prints `[!]`
- `Write-Err` prints `[X]`
- `Write-Step` prints `->`
- sections are delimited by `=` lines and a title

That marker convention holds for success, warning, error and step/progress
lines. It does not mean every colored line has a marker: banners, mode lines,
heartbeats, summaries and some emphasis/detail lines may be colored or plain
without a status marker. Those lines still contain text, so the meaning is
not carried by color alone.

Raw winget output is passed through as text produced by winget. Any spinner,
progress or table formatting in that output is controlled by winget, not by
WinUpdateAll.

## Screen readers and alternative output

- Console output is plain text and can be read by screen readers or captured
  from the transcript.
- Watched jobs print status lines and a heartbeat about every 15 seconds for
  the first two minutes, then about every minute. See
  [README.md](README.md#run-limits-and-heartbeats) for the operation limits.
- `-Quiet` keeps only the summary on the console and moves detail to the log.
  It also suppresses live heartbeats/status detail while the run is in
  progress, so it is best for unattended runs rather than interactive screen
  reader use.
- In normal mode the log file path is printed during the run; under `-Quiet`
  it appears in the final summary. Logs are console transcripts and contain
  the same detail that would have been displayed.
- `-ReportPath file.json` produces a machine-readable report.
- `-ReportPath file.html` produces a self-contained HTML report with a
  localized `<html lang="...">` attribute, `h1`/`h2` headings and tables.
  The phase, winget-package and Windows Update tables use `<th>` header
  cells; the run-summary, Defender and reboot tables are label/value rows
  without column headers. Values are HTML-encoded.
- `Get-WinUpdateAllStatus`, `Get-WinUpdateAllHistory` and `Test-WinUpdateAll`
  return structured objects that can be exported or formatted without
  reading the console.

## Prompts and time limits

There are no countdown or time-limited prompts. `Read-Host` prompts wait for
input:

- winget and Windows Update install prompts show `[S/n]`; pressing Enter
  accepts the default Yes.
- the reboot prompt shows `[s/N]`; pressing Enter accepts the default No.
- unless `-Auto` or `-WhatIf` is used, interactive runs end with a
  "press ENTER" pause.

`-Auto` bypasses the winget and Windows Update install prompts but does not
bypass elevation or schedule a reboot. Phase/job time limits stop background
operations; they do not answer prompts for you.

## Localization

The UI string tables are available for `en-US`, `it-IT`, `de-DE`, `fr-FR`,
`es-ES` and `pt-BR`. Choose a language with `-Language <culture>` or the
`language` config key; use the full culture name. Unsupported non-empty
values fall back to `en-US`; an empty value means no override. If no
override is given, the module checks the Windows UI culture at import time
and uses a matching table when one exists.

## Known gaps

- Console resizing is best-effort. Windows Terminal skips it by design, and
  the classic console may refuse the requested size; the winget table can
  wrap on narrow windows.
- `-Quiet` gives no live console detail, including heartbeats, until the run
  finishes.
- Some informational lines use color for emphasis without a status marker.
- winget's own output can contain formatting outside WinUpdateAll's control.
- The HTML report has headings and `lang`, but not every table has `<th>`
  header cells.
- The winget and Windows Update install prompts default to Yes. Review the
  listed updates before pressing Enter.
- The winget package-list scan and post-upgrade re-check are not separately
  time-limited, so a hung winget scan can delay those steps without a
  heartbeat.

## Reporting an accessibility problem

Open a GitHub issue and include `accessibility` in the title; ask the
maintainer to apply the `accessibility` label if it is not already present.
Please include:

- Windows build and PowerShell version
- whether you use Windows Terminal, classic console or another terminal
- screen reader and console settings, if relevant
- output from `Test-WinUpdateAll`
- a short description of the task you were trying to complete

Remove personal data from logs or reports before attaching them.

---
name: Bug report
about: Report something that went wrong
title: "[Bug]: "
---

## What happened

Describe the problem and what you expected to happen.

## Environment

- WinUpdateAll version or commit:
- Install source (PowerShell Gallery, release package or source checkout):
- Windows edition and build (`winver`):
- PowerShell version (`$PSVersionTable.PSVersion` and edition):
- winget version (`winget --version`), if relevant:

## Command run

```powershell
# Paste the exact command here, with secrets removed.
```

## Diagnostics

Please run these read-only commands and paste the output, removing personal
data first:

```powershell
Test-WinUpdateAll
Get-WinUpdateAllStatus
```

## Log and report

If available, attach or paste the relevant part of the newest file matching:

```text
%LOCALAPPDATA%\WinUpdateAll\WinUpdateAll_*.log
```

Also attach the `-ReportPath` JSON or HTML report if you generated one.

**Warning:** logs and reports can contain your computer name, installed
software names and versions, update titles, file paths and error details.
Review and remove personal data before posting.

## Additional context

Add screenshots, links or anything else that helps reproduce the issue.

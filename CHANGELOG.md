# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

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

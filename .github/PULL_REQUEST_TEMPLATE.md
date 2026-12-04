# Pull request

## Summary

<!-- What does this change and why? -->

## Related issue

<!-- Link the issue or explain why there is none. -->

## Changes

<!-- List the user-visible and technical changes. -->

## Testing

- [ ] Pester passes on Windows PowerShell 5.1
- [ ] Pester passes on PowerShell 7
- [ ] `Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1` reports nothing
- [ ] User-facing strings were added to every culture string table with matching keys and placeholders
- [ ] README/docs were updated for user-visible changes
- [ ] CHANGELOG.md was updated under `Unreleased` when appropriate
- [ ] Only `-CheckOnly`, `-WhatIf` or `-SelfTest` was used; no real updates were run
- [ ] No secrets, personal data or machine-specific paths are included

## Notes for reviewers

<!-- Call out compatibility, security, behavior-parity or migration concerns. -->

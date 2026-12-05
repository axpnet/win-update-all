# Roadmap

This is a direction, not a promise of dates. Priorities can change with
feedback from people who use WinUpdateAll on real machines.

## Now: 0.1.x

- The PowerShell module for Windows PowerShell 5.1 and PowerShell 7, with
  the commands described in the [README](README.md).
- Distribution through the PowerShell Gallery and as a zip attached to each
  GitHub release.
- Authenticode-signed releases as soon as a code-signing certificate is
  available. Until then, releases are unsigned and say so.

## Next

- A winget package, so that `winget install WinUpdateAll` installs the
  module and offers to create the desktop shortcut.
- The structured `Microsoft.WinGet.Client` backend becomes the recommended
  default wherever that module is present; the text parser stays as the
  fallback.
- Time limits and heartbeats for the winget package-list scan and the
  post-upgrade re-check, which today run without them.

## Later, only if there is demand

- A small signed native launcher, or a graphical front end, built on top of
  the same module so that the console and the GUI never disagree about what
  happened. An MSIX or Microsoft Store package could follow from there.

## Not planned

- Executables made by wrapping the scripts (PS2EXE and similar tools). They
  are often flagged by antivirus software, and they hide the code that
  people should be able to read before running something with administrator
  rights.

## Suggesting a change

Open a feature request issue describing the problem you want solved. See
[CONTRIBUTING.md](CONTRIBUTING.md) for how changes are made.

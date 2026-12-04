# Releasing WinUpdateAll

Releases are cut by pushing a tag `v<version>` (for example `v0.1.0`). The
`Release` workflow in `.github/workflows/release.yml` then:

1. Runs PSScriptAnalyzer and the Pester suite on Windows PowerShell 5.1
   and PowerShell 7 (same steps as CI).
2. Verifies the tag matches `ModuleVersion` in
   `WinUpdateAll/WinUpdateAll.psd1`; the run fails otherwise.
3. Authenticode-signs every `.ps1`, `.psm1`, `.psd1` and `.ps1xml` under
   `WinUpdateAll/` with an RFC 3161 timestamp — **only if the signing
   secrets are set**. Without them the step is skipped with a warning in
   the job summary.
4. Zips the `WinUpdateAll` module folder and creates a GitHub Release
   for the tag with the zip and the matching `## [x.y.z]` CHANGELOG
   section as notes.
5. Runs `Publish-Module` to the PowerShell Gallery — **only if
   `PSGALLERY_API_KEY` is set**. Without it the step is skipped with a
   warning in the job summary.

No secret value is ever written to the log: secrets are exposed to the
steps only through environment variables, which GitHub masks.

## Secrets

Set these under **Settings → Secrets and variables → Actions**:

| Secret | Content | Used for |
| --- | --- | --- |
| `SIGNING_CERT_PFX_BASE64` | Base64 of a `.pfx`/`.p12` code-signing certificate (`[Convert]::ToBase64String([IO.File]::ReadAllBytes('cert.pfx'))`) | Authenticode signing of the module files |
| `SIGNING_CERT_PASSWORD` | Password of that PFX (empty string if unprotected) | Unlocking the PFX in the runner |
| `PSGALLERY_API_KEY` | API key from https://www.powershellgallery.com/account (never commit it) | `Publish-Module` to the gallery |

Both signing secrets must be present for signing to run; the gallery
publish needs only `PSGALLERY_API_KEY`. Missing secrets never fail the
release: the corresponding step is skipped and the job summary says so.

## Cutting a release

1. Make sure `CHANGELOG.md` has a `## [x.y.z] - YYYY-MM-DD` section and
   `WinUpdateAll.psd1` has the same `ModuleVersion`.
2. Merge to `main`, then `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. Watch the `Release` workflow; download the zip from the GitHub Release
   or install from the gallery once `PSGALLERY_API_KEY` is configured.

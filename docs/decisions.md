# Decision record

The full product spec lives outside the repo. This file records decisions
that shape the code and the pipeline, with the reason for each. Add an entry
whenever a choice is made that a future change would otherwise re-open.

## Product

| Decision | Reason |
| --- | --- |
| Native macOS menubar app, latest macOS only (deployment target 27.0) | Lowest RAM, Apple HIG by default, no compatibility code |
| Swift 6 + SwiftUI (`MenuBarExtra`, `Window`, `Settings`), Apple frameworks only | Zero third-party dependencies |
| No timers or background polling; checks on launch, login, wake and Check Now | Idle between checks |
| Outbound network: TMDB, EZTV API, YTS API, GitHub API (update check, opt-in) | Privacy; nothing else, no telemetry |
| Base URLs are settings, never in code | Sites change; nothing user-specific in the repo |
| TMDB key pasted once, stored in Keychain | Never in files or the repo |
| Data: one readable JSON file in a user-chosen folder via security-scoped bookmark | Works with iCloud Drive without a paid developer account |
| No feature that is not in the spec | Scope control |

## Build and signing

| Decision | Reason |
| --- | --- |
| Xcode project using folder-synchronised groups | Standard for an app bundle; adding a file needs no project edit |
| Bundle ID `io.github.persutils.cue` | Stable identity for Keychain and notifications; no personal data |
| App Sandbox on: network client + user-selected files only | Least privilege; required pattern for security-scoped bookmarks |
| Hardened runtime on | Default protection, free |
| No Dock icon (`LSUIElement`) | Menubar-only app |
| Signed with one stable self-signed certificate ("Cue Code Signing") kept as a GitHub secret | Keychain recognises updates as the same app, so no re-auth prompts. Not notarised (no paid account); the update script clears quarantine |
| Signing by certificate SHA-1 in a temporary keychain, `--timestamp=none` | Self-signed certs are untrusted, so name lookup and Apple timestamping are unreliable |
| Builds stored as a 90-day Actions artifact named `Cue` (zipped with `ditto`), no Releases | Private to the repo; `ditto` keeps the bundle's permissions and symlinks |

## CI

| Decision | Reason |
| --- | --- |
| One workflow, `ci.yml`, with a `changes` job that gates the rest | Path filtering without third-party actions; skipped jobs report success, so they can be required checks |
| `build` runs the Swift build under CodeQL on the `xcode-27` runner | One macOS build gives both the compile check and the Swift scan |
| `codeql-actions` scans workflows when they change | Catches unsafe workflow patterns |
| Merge to `main`: same build, then sign and upload | Every merge that touches the app produces an installable build |
| Docs-only merges produce no new build | Nothing to rebuild; the update check must look for the latest run that has a `Cue` artifact, not just the latest successful run |
| Weekly scheduled run | Keeps CodeQL results fresh |
| Third-party actions: none. GitHub-owned actions pinned by commit SHA; Dependabot updates them weekly | Supply-chain safety |
| No test target yet; added in Phase 4 with the matching tests | Tests only cover matching/quality logic and monitoring rules, using fixed JSON samples |

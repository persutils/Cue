# Cue

Native macOS menubar app (Swift 6, SwiftUI), macOS 27 only. Bundle ID `io.github.persutils.cue`.

## Rules
- Apple frameworks only. No third-party dependencies, packages or actions.
- No personal data anywhere: code, comments, commits, PR text, config, sample data.
- No attribution trailers or footers in commits or PRs.
- Site base URLs and keys are user settings; never hard-code them.
- No timers or polling. Checks run on launch, login, wake and Check Now only.
- Add no feature that is not in the spec. Pick the lowest-code option.
- Order of preference: is it needed at all → existing code → Apple frameworks → shortest working code.
- Never cut: input validation at trust boundaries, error handling that prevents data loss, security, accessibility.
- End every PR description with a short note of what was skipped or left unchecked, and any risks.
- Branch commit messages: one short line (squash-merge discards them). Squash commits on `main`
  use the PR title only, so make the title say what changed. Keep the description short:
  what, why, then the skipped/risks note.
- Code comments only for non-obvious "why"; never narrate what the code does.
- Tests only for matching/quality-picking and monitoring rules, using fixed JSON samples. No UI tests.
- All work via draft PRs; the owner reviews and squash-merges.
- One folder per feature under `Cue/` (e.g. `Storage/`, `TMDB/`, `Matching/`, `Notifications/`, `Settings/`),
  one concern per file, each under ~300 lines; don't split into tiny files. `CueApp.swift` stays a thin entry point.

## Build (macOS with Xcode 27)
```sh
xcodebuild -project Cue.xcodeproj -scheme Cue -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```
Source files go in `Cue/`, tests (Swift Testing, hosted in the app) in `CueTests/`; both folder-synchronised,
so no project edits are needed. Run tests with `test` instead of `build` (Debug).

## CI
`.github/workflows/ci.yml`: `changes` decides; `build` (Xcode 27; runs the tests on PRs) and `codeql-swift`
(Xcode 26, since CodeQL can't trace on 27) run when `Cue/`, `CueTests/`, the project, entitlements or `ci.yml` change;
`codeql-actions` runs on every PR and when workflows change. Builds on `main` (push, dispatch, schedule) sign and upload
the `Cue` artifact (90 days). `auto-merge.yml` squash-merges a ready-for-review PR once required
checks pass, then dispatches the `main` build (GITHUB_TOKEN merges don't fire `push`). Pin actions by full commit SHA with a version comment.

## Gotchas
- Signing uses a self-signed cert ("Cue Code Signing", secrets `CUE_SIGNING_P12`,
  `CUE_SIGNING_P12_PASSWORD`). It is untrusted, so CI signs by SHA-1 with
  `--timestamp=none`. Keep the same cert so Keychain trusts updates.
- App Sandbox is on (network client, user-selected files). Add entitlements only when needed.
- Docs-only merges skip `build`, so no artifact. The update check must find the
  latest `main` run that has a `Cue` artifact, not just the latest successful run.
- CodeQL default setup must stay off; it rejects the workflow's results.
- Zip the app with `ditto`; artifacts otherwise lose permissions and symlinks.

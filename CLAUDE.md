# Cue

Native macOS menubar app (Swift 6, SwiftUI). Decisions and reasons: `docs/decisions.md`.

## Rules
- Apple frameworks only. No third-party dependencies, packages or actions.
- No personal data anywhere: code, comments, commits, PR text, config, sample data.
- No attribution trailers or footers in commits or PRs.
- Site base URLs and keys are user settings; never hard-code them.
- No timers or polling. Checks run on launch, login, wake and Check Now only.
- Add no feature that is not in the spec. Pick the lowest-code option.
- Tests only for matching/quality-picking and monitoring rules, using fixed JSON samples. No UI tests.
- All work via draft PRs; the owner reviews and squash-merges.

## Build (macOS with Xcode 27)
```sh
xcodebuild -project Cue.xcodeproj -scheme Cue -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```
Source files go in `Cue/` (folder-synchronised; no project edits needed).

## CI
`.github/workflows/ci.yml`: `changes` decides; `build` (Swift build + CodeQL)
runs when `Cue/`, the project, entitlements or `ci.yml` change;
`codeql-actions` runs when workflows change. Merges to `main` sign and upload
the `Cue` artifact (90 days). Pin actions by full commit SHA with a version comment.

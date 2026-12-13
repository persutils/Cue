#!/bin/zsh
# Installs the newest Cue build from CI. Needs gh, signed in with access to the repo.
# Files downloaded by gh aren't quarantined, so Gatekeeper doesn't block the self-signed app.
# Wrapped in a function so the whole script is read before it runs when piped into zsh.
main() {
  set -euo pipefail
  local repo=persutils/Cue app=/Applications/Cue.app bundle=io.github.persutils.cue
  local tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT

  local run=$(gh api "repos/$repo/actions/artifacts?name=Cue&per_page=1" \
    --jq '.artifacts[0] | select(.expired | not) | .workflow_run.id')
  [[ -n $run ]] || { echo "No Cue build is available." >&2; return 1; }
  gh run download "$run" -R "$repo" -n Cue -D "$tmp"
  ditto -x -k "$tmp/Cue.zip" "$tmp"

  codesign --verify --strict "$tmp/Cue.app"
  codesign -dvv "$tmp/Cue.app" 2>&1 | grep -qx 'Authority=Cue Code Signing' \
    || { echo "The build isn't signed with the Cue certificate." >&2; return 1; }

  if pgrep -xq Cue; then
    osascript -e "tell application id \"$bundle\" to quit"
    local i
    for i in {1..20}; do pgrep -xq Cue || break; sleep 0.5; done
    ! pgrep -xq Cue || { echo "Cue didn't quit." >&2; return 1; }
  fi

  # Copy beside the old app first, so a failed copy leaves the installed app intact.
  rm -rf "$app.new"
  ditto "$tmp/Cue.app" "$app.new"
  rm -rf "$app"
  mv "$app.new" "$app"
  open "$app"
  echo "Cue updated."
}
main "$@"

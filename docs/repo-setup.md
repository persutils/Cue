# Repository setup (one-time, needs admin)

Run these from a Mac with the GitHub CLI signed in as a repo admin.
Replace nothing: every command targets `persutils/Cue`.

## 1. Signing certificate and secrets

Creates a self-signed code-signing certificate valid for 10 years. Keep
`cue.p12` and its password somewhere safe (for example Apple Passwords). If it
is ever lost, a new certificate means Keychain asks once to trust the app again.

```sh
cd "$(mktemp -d)"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -subj "/CN=Cue Code Signing" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -keyout cue.key -out cue.crt
P12_PASSWORD=$(uuidgen)
/usr/bin/openssl pkcs12 -export -inkey cue.key -in cue.crt \
  -name "Cue Code Signing" -out cue.p12 -passout pass:"$P12_PASSWORD"
base64 -i cue.p12 | gh secret set CUE_SIGNING_P12 -R persutils/Cue
printf '%s' "$P12_PASSWORD" | gh secret set CUE_SIGNING_P12_PASSWORD -R persutils/Cue
echo "Store this password with cue.p12: $P12_PASSWORD"
rm cue.key cue.crt
```

Use `/usr/bin/openssl` (the macOS one): a `.p12` from Homebrew OpenSSL 3
uses algorithms the macOS `security` tool cannot import.

## 2. Merge, Actions and security settings

```sh
R=repos/persutils/Cue

# Squash merges only; delete branches after merge
gh api -X PATCH $R -F allow_squash_merge=true -F allow_merge_commit=false \
  -F allow_rebase_merge=false -F delete_branch_on_merge=true

# Secret scanning and push protection
gh api -X PATCH $R \
  -f 'security_and_analysis[secret_scanning][status]=enabled' \
  -f 'security_and_analysis[secret_scanning_push_protection][status]=enabled'

# Dependabot alerts and security updates
gh api -X PUT $R/vulnerability-alerts
gh api -X PUT $R/automated-security-fixes

# Only GitHub-owned actions, pinned to a full commit SHA
gh api -X PUT $R/actions/permissions -F enabled=true \
  -f allowed_actions=selected -F sha_pinning_required=true
gh api -X PUT $R/actions/permissions/selected-actions \
  -F github_owned_allowed=true -F verified_allowed=false

# Workflow token read-only by default; workflows cannot approve PRs
gh api -X PUT $R/actions/permissions/workflow \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
```

Code scanning uses the workflow ("advanced setup"). CodeQL "default setup"
must be off, or every CodeQL upload from CI fails:

```sh
gh api -X PATCH $R/code-scanning/default-setup -f state=not-configured
```

## 3. Ruleset for `main`

Settings > Rules > Rulesets > `main` (target: default branch, no bypass):

- Restrict deletions; block force pushes
- Require linear history
- Require signed commits (squash merges in the web UI are signed by GitHub)
- Require a pull request before merging; allowed merge method: squash
- Require status checks to pass: `changes`, `build`, `codeql-actions`
  (they appear in the picker after the first CI run)

## 4. Check

```sh
gh api repos/persutils/Cue --jq '{allow_squash_merge, allow_merge_commit, allow_rebase_merge, security_and_analysis}'
gh api repos/persutils/Cue/rulesets --jq '.[] | {name, enforcement}'
gh secret list -R persutils/Cue
```

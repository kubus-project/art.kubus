#!/usr/bin/env bash
set -euo pipefail

# The workflow runs this exact-head gate before preparation and again before promotion. Its public
# browser smoke is bound to the same SHA and checks the five-second rest period, own-link tap, and exact readiness.
latest_sha="$(curl --fail --silent --show-error --location --max-time 30 \
  --header "Authorization: Bearer $GH_TOKEN" \
  --header 'Cache-Control: no-cache' \
  --header 'X-GitHub-Api-Version: 2022-11-28' "$1" |
  node -p "JSON.parse(require('node:fs').readFileSync(0, 'utf8')).commit.sha")"
[[ "$latest_sha" =~ ^[0-9a-f]{40}$ ]]
if [[ "$latest_sha" != "$SOURCE_SHA" ]]; then
  printf '## Superseded — no promotion\n\nRequested `%s`. Current `%s` head is `%s`.\n' \
    "$SOURCE_SHA" "$SOURCE_BRANCH" "$latest_sha" >> "$GITHUB_STEP_SUMMARY"
  echo 'stale=true' >> "$GITHUB_OUTPUT"
  echo "::error::Superseded by $latest_sha. No release."
  exit 1
fi
echo 'stale=false' >> "$GITHUB_OUTPUT"

#!/usr/bin/env bash
set -euo pipefail

origin=https://app.kubus.site
[[ "$WEB_SMOKE_URL" = "$origin" || "$WEB_SMOKE_URL" = "$origin/"* ]]
[[ "$SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]]
receipt="$RUNNER_TEMP/production-receipt.md"
body="$(mktemp "$RUNNER_TEMP/web-body.XXXXXX")"
trap 'rm -f "$body"' EXIT
asset_files=(
  main.dart.js
  flutter_bootstrap.js
  assets/FontManifest.json
  assets/AssetManifest.bin.json
  canvaskit/canvaskit.js
  canvaskit/canvaskit.wasm
  canvaskit/chromium/canvaskit.js
  canvaskit/chromium/canvaskit.wasm
)
if [[ ${1:-} == public ]]; then
  # The origin is final. Check ordinary public GETs with one elapsed budget.
  deadline=$(( $(date +%s) + 180 ))
  public_matches() {
    local file left status
    for file in kubus-web-revision.txt "${asset_files[@]}"; do
      left=$(( deadline - $(date +%s) ))
      (( left > 0 )) || return 1
      status="$(curl -q --noproxy '*' --silent --fail --compressed --connect-timeout 4 \
        --max-time "$(( left < 60 ? left : 60 ))" --output "$body" --write-out '%{http_code}' "$origin/$file")" || return 1
      [[ $status == 200 ]] || return 1
      if [[ $file == kubus-web-revision.txt ]]; then
        printf '%s\n' "$SOURCE_SHA" | cmp -s - "$body" || return 1
      else
        local digest
        digest="$(sha256sum "build/web/$file")" || return 1
        printf '%s  %s\n' "${digest%% *}" "$body" | sha256sum --status -c - || return 1
      fi
    done
  }
  while :; do
    if public_matches && (( $(date +%s) <= deadline )); then
      printf -- '- Public revision and all entry and runtime-prefetch asset hashes verified at %s.\n' "$(date -u +%FT%TZ)" >> "$receipt"
      exit 0
    fi
    left=$(( deadline - $(date +%s) ))
    (( left > 0 )) || break
    # Leave room for a final observation just before the deadline.
    sleep "$(( left > 10 ? 10 : left > 1 ? left - 1 : 1 ))"
  done
  echo '- Public revision or script verification failed after 180 seconds. Origin remains finalized.' >> "$receipt"
  exit 1
fi
rm -f "$receipt"
read_live() {
  curl --fail --silent --show-error --compressed --connect-timeout 10 --max-time 60 --retry 2 --retry-max-time 180 \
    --header 'Cache-Control: no-cache' --output "$body" "$origin/$1"
}
read_live kubus-web-revision.txt
served_revision="$(cat "$body")"
[[ "$served_revision" = "$SOURCE_SHA" ]] || { echo 'Live revision changed' >&2; exit 1; }
{
  printf '## Production origin verified\n\n%s served `%s` at %s.\n\n' "$origin" "$served_revision" "$(date -u +%FT%TZ)"
  for file in "${asset_files[@]}"; do
    read_live "$file"
    served="$(sha256sum < "$body" | cut -d ' ' -f 1)"
    sealed="$(sha256sum "build/web/$file" | cut -d ' ' -f 1)"
    [[ "$served" = "$sealed" ]] || { echo "Live $file differs from the sealed artifact" >&2; exit 1; }
    printf -- '- `%s` SHA-256 `%s`\n' "$file" "$served"
  done
  read_live kubus-web-revision.txt
  [[ "$(cat "$body")" = "$served_revision" ]]
} > "$receipt.tmp"
mv "$receipt.tmp" "$receipt"

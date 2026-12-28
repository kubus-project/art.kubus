#!/usr/bin/env bash
# No listener, credentials or network. Serve the fixture through a Bash function.
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
cd "$root"
export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef SOURCE_BRANCH=master
export GITHUB_OUTPUT="$root/output" GITHUB_STEP_SUMMARY="$root/summary" RUNNER_TEMP="$root"
export WEB_SMOKE_URL=https://app.kubus.site GH_TOKEN=fake
asset_files=(
  main.dart.js flutter_bootstrap.js assets/FontManifest.json assets/AssetManifest.bin.json
  canvaskit/canvaskit.js canvaskit/canvaskit.wasm
  canvaskit/chromium/canvaskit.js canvaskit/chromium/canvaskit.wasm
)
mkdir -p build/web live
echo "$SOURCE_SHA" > live/kubus-web-revision.txt
for file in "${asset_files[@]}"; do
  live_file="live/$file"
  build_file="build/web/$file"
  mkdir -p "$(dirname "$live_file")" "$(dirname "$build_file")"
  printf '%s\n' "$file" > "$live_file"
  cp "$live_file" "$build_file"
done
curl() {
  local url="${!#}"
  case "$url" in
    https://example.test/branches/master) printf '{"commit":{"sha":"%s"}}' "$HEAD_FIXTURE" ;;
    https://app.kubus.site/*)
      local file="${url#https://app.kubus.site/}"
      if [[ $1 == -q ]]; then
        [[ "$*" != *--header* && "$*" != *--resolve* && "$*" == *--noproxy* ]] || return 1
        local body='' limit=0
        while (($#)); do
          case $1 in --output) body=$2 ;; --max-time) limit=$2 ;; esac
          shift
        done
        echo "$file" >> public.calls
        local now="$(cat clock)"
        (( limit > 0 && limit + now <= 180 )) || return 1
        if [[ $file == "$STALE_FILE" && now -lt $STALE_UNTIL ]]; then
          echo stale > "$body"
        else
          cp "live/$file" "$body"
        fi
        printf '200'
      else
        # A retry rewinds a regular output file, but cannot rewind stdout.
        local body=''
        while (($#)); do
          if [[ $1 == --output ]]; then body=$2; fi
          shift
        done
        if [[ -n $body ]]; then
          printf partial > "$body"
          cat "live/$file" > "$body"
        else
          if [[ $url == */main.dart.js ]]; then printf partial; fi
          cat "live/$file"
        fi
      fi ;;
    *) return 1 ;;
  esac
}
export -f curl
head_check() { bash "$scripts/check_web_head.sh" https://example.test/branches/master; }
export HEAD_FIXTURE="$SOURCE_SHA"
head_check
grep -qx 'stale=false' "$GITHUB_OUTPUT"
export HEAD_FIXTURE=0123456789abcdef0123456789abcdef01234567
if head_check >/dev/null; then exit 1; fi
grep -q 'Superseded' "$GITHUB_STEP_SUMMARY"
receipt() { bash "$scripts/verify_live_web.sh"; }
receipt
grep -qi 'origin' production-receipt.md
date() { if [[ $1 == +%s ]]; then cat clock; else command date "$@"; fi; }
sleep() { echo $(( $(cat clock) + $1 )) > clock; }
export -f sleep date
public() { bash "$scripts/verify_live_web.sh" public; }
echo 0 > clock
STALE_FILE=kubus-web-revision.txt STALE_UNTIL=65 public
grep -q 'Public.*verified' production-receipt.md
test "$(cat clock)" -ge 65
echo 0 > clock
STALE_FILE=main.dart.js STALE_UNTIL=175 public
test "$(cat clock)" -ge 175
for file in kubus-web-revision.txt "${asset_files[@]}"; do
  echo 0 > clock
  : > public.calls
  receipt
  if STALE_FILE="$file" STALE_UNTIL=999 public; then exit 1; fi
  grep -Fxq "$file" public.calls
  test "$(cat clock)" = 180
  grep -q 'Public.*failed' production-receipt.md
done
for file in "${asset_files[@]}"; do
  grep -Fq "$(sha256sum "live/$file" | cut -d ' ' -f1)" "$root/production-receipt.md"
  echo stale > "live/$file"
  if receipt; then exit 1; fi
  cp "build/web/$file" "live/$file"
  receipt
done
echo "$HEAD_FIXTURE" > live/kubus-web-revision.txt
if receipt; then exit 1; fi
echo 'Branch supersession and live artifact receipt passed.'

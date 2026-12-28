#!/usr/bin/env bash
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/atomic_web_release.sh"
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
export KUBUS_DEPLOY_TEST_MODE=1 DEPLOYMENT_ENVIRONMENT=production
export RELEASE_ROOT="$root/releases-root" LIVE_DIR="$root/current"
source "$(dirname "$script")/web_tools_fixture.sh"
mkdir -p "$LIVE_DIR" "$root/new"
echo old > "$LIVE_DIR/index.html"
echo new > "$root/new/index.html"
echo 'RewriteEngine On' > "$root/new/.htaccess"
live=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
upload() {
  attempt=$1
  export INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA-$attempt"
  mkdir -p "$INCOMING_DIR"
  echo "$SOURCE_SHA" > "$root/new/kubus-web-revision.txt"
  (cd "$root/new" && sha256sum ./.htaccess ./index.html ./kubus-web-revision.txt > SHA256SUMS)
  archive="art-kubus-web-$SOURCE_SHA.tar.gz"
  tar -C "$root/new" -czf "$INCOMING_DIR/$archive" .
  (cd "$INCOMING_DIR" && sha256sum "$archive" > "$archive.sha256")
}
discard() { CLEANUP_ATTEMPT="$attempt" sh < "$script"; }
run_release() { sh "$script" "$1" "$attempt" >/dev/null; }
for SOURCE_SHA in 0123456789abcdef0123456789abcdef01234567 89abcdef0123456789abcdef0123456789abcdef; do
  export SOURCE_SHA RELEASE_DIR="$RELEASE_ROOT/releases/$SOURCE_SHA"
  helper="$RELEASE_ROOT/host-scripts/$SOURCE_SHA.sh"
  upload 90-1
  discard # failed SCP, no helper uploaded
  test ! -e "$INCOMING_DIR"
  upload 90-2
  echo corrupt >> "$INCOMING_DIR/$archive"
  if run_release prepare 2>/dev/null; then exit 1; fi
  discard
  test ! -e "$INCOMING_DIR"
  upload 90-3
  run_release prepare
  run_release stage
  echo "$SOURCE_SHA 99-2" > "$RELEASE_ROOT/promotion.pending"
  discard
  test ! -e "$INCOMING_DIR"
  test -d "$RELEASE_DIR"
  rm "$RELEASE_ROOT/promotion.pending"
  echo "$SOURCE_SHA" > "$LIVE_DIR/kubus-web-revision.txt"
  upload 90-5
  discard
  test ! -e "$INCOMING_DIR"
  test -d "$RELEASE_DIR"
  echo "$live" > "$LIVE_DIR/kubus-web-revision.txt"
  mkdir -p "$RELEASE_ROOT/rollback-$live"
  echo "$SOURCE_SHA" > "$RELEASE_ROOT/rollback-$live/kubus-web-revision.txt"
  upload 90-6
  discard
  test ! -e "$INCOMING_DIR"
  test -d "$RELEASE_DIR"
  rm "$LIVE_DIR/kubus-web-revision.txt"
  # Return to a clean fixture with no protected shared release.
  rm -r "$RELEASE_DIR"
  rm "$RELEASE_ROOT/host-policy/$SOURCE_SHA"
  upload 90-7
  run_release prepare
  run_release stage
  discard # superseded
  test ! -e "$INCOMING_DIR"
  test ! -e "$RELEASE_DIR"
  test ! -e "$RELEASE_ROOT/host-policy/$SOURCE_SHA"
  # Interrupt cleanup just after the policy disappears, before recursive deletion.
  upload 90-8
  run_release prepare
  run_release stage
  mkdir -p "$root/bin"
  export FIXTURE_RM="$(command -v rm)"
  cat > "$root/bin/rm" <<'STUB'
#!/usr/bin/env bash
"$FIXTURE_RM" "$@" || exit 1
if [[ $2 == "$RELEASE_ROOT/host-policy/$SOURCE_SHA" ]]; then exit 97; fi
STUB
  chmod +x "$root/bin/rm"
  if PATH="$root/bin:$PATH" discard; then exit 1; else test "$?" = 97; fi
  interrupted="$INCOMING_DIR"
  upload 90-9
  run_release prepare
  run_release stage
  test "$(stat -c '%d:%i' "$interrupted/payload")" = "$(cat "$interrupted/release.id")"
  INCOMING_DIR="$interrupted" attempt=90-8 discard
  discard
  test ! -e "$RELEASE_DIR"
  upload 90-4
  run_release prepare
  run_release stage
  if KUBUS_TEST_LEASE=6 KUBUS_TEST_STOP=helper run_release promote; then exit 1; else test "$?" = 97; fi
  test -f "$helper"
  discard
  test ! -e "$helper"
  test ! -e "$RELEASE_DIR"
  upload 91-1
  run_release prepare
  first="$INCOMING_DIR"
  cp "$script" "$helper"
  helper_id="$(stat -c '%d:%i' "$helper")"
  upload 91-2
  run_release prepare
  if CLEANUP_ATTEMPT=91-1 sh < "$script" 2>/dev/null; then exit 1; fi
  INCOMING_DIR="$first" attempt=91-1 discard
  test -f "$INCOMING_DIR/$archive"
  test -d "$RELEASE_DIR"
  run_release stage
  if KUBUS_TEST_LEASE=6 KUBUS_TEST_STOP=helper run_release promote; then exit 1; else test "$?" = 97; fi
  discard
  test -d "$RELEASE_DIR" # reused, not created by this attempt
  test "$(stat -c '%d:%i' "$helper")" = "$helper_id"
done
echo 'Superseded, cancelled, failed and overlapping upload cleanup passed.'

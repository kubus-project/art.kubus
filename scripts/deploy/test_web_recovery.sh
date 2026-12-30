#!/usr/bin/env bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
script="$scripts_dir/atomic_web_release.sh"
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
export KUBUS_DEPLOY_TEST_MODE=1 DEPLOYMENT_ENVIRONMENT=production
export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
export RELEASE_ROOT="$root/releases-root" LIVE_DIR="$root/current"
source "$scripts_dir/web_tools_fixture.sh"
export RELEASE_DIR="$RELEASE_ROOT/releases/$SOURCE_SHA" INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA"
old="$RELEASE_ROOT/rollback-$SOURCE_SHA"
mkdir -p "$INCOMING_DIR" "$root/new/assets" "$LIVE_DIR/assets"
for dir in "$root/new" "$LIVE_DIR"; do
  echo 'RewriteEngine On' > "$dir/.htaccess"
  echo "$dir" > "$dir/index.html"
  echo "$dir" > "$dir/assets/shared.png"
done
echo "$SOURCE_SHA" > "$root/new/kubus-web-revision.txt"
echo 0123456789abcdef0123456789abcdef01234567 > "$LIVE_DIR/kubus-web-revision.txt"
echo old > "$LIVE_DIR/assets/retired.woff2"
echo old > "$LIVE_DIR/main.dart.js_1.part.js"
echo private > "$LIVE_DIR/unlisted.php"
for dir in "$root/new" "$LIVE_DIR"; do
  (cd "$dir" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
done
archive="art-kubus-web-$SOURCE_SHA.tar.gz"
tar -C "$root/new" -czf "$INCOMING_DIR/$archive" .
(cd "$INCOMING_DIR" && sha256sum "$archive" > "$archive.sha256")
run_release() {
  local incoming="$RELEASE_ROOT/incoming-$SOURCE_SHA"
  if [[ -n ${2:-} ]]; then incoming+="-$2"; fi
  INCOMING_DIR="$incoming" sh "$script" "$@" >/dev/null
}
assert_old() {
  test "$(cat "$LIVE_DIR/index.html")" = "$LIVE_DIR"
  (cd "$LIVE_DIR" && sha256sum -c SHA256SUMS >/dev/null)
}

run_release prepare
export KUBUS_TEST_RENAME_ONLY=1
# Fail the second rename, then deny inventory creation even when testing as root.
# The EXIT handler must restore service without needing a scratch file.
(
  mkdir "$root/no-space"
  export FIXTURE_MV="$(command -v mv)"
  cat > "$root/no-space/mv" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == "$LIVE_DIR.next-$SOURCE_SHA" && "$2" == "$LIVE_DIR" ]]; then
  echo 'second rename failed' >&2
  exit 1
fi
exec "$FIXTURE_MV" "$@"
STUB
  chmod +x "$root/no-space/mv"
  if [[ $(uname -s) == Linux ]]; then
    # Apply the write limit only to the recovery process, after promotion
    # captured the predecessor. Diagnostics go to a pipe, not a regular file.
    export FIXTURE_SH="$(command -v sh)"
    cat > "$root/no-space/sh" <<'STUB'
#!/usr/bin/env bash
set -eu
if [[ ${2:-} == recover ]]; then
  trap '' XFSZ
  ulimit -f 0
fi
exec "$FIXTURE_SH" "$@"
STUB
    chmod +x "$root/no-space/sh"
  else
    # Git Bash does not implement RLIMIT_FSIZE.
    mkdir "$RELEASE_ROOT/promotion-$SOURCE_SHA.files.check"
  fi
  export PATH="$root/no-space:$PATH"
  if error="$(run_release promote 2>&1)"; then exit 1; fi
  grep -q 'second rename failed' <<<"$error"
  assert_old
  grep -qi 'warning.*inventory' <<<"$error"
  test ! -e "$RELEASE_ROOT/promotion.pending"
  if [[ $(uname -s) == Linux ]]; then
    export PATH="${PATH#*:}"
  else
    rmdir "$RELEASE_ROOT/promotion-$SOURCE_SHA.files.check"
  fi
  run_release recover
  run_release recover
  test ! -e "$RELEASE_ROOT/promotion.pending"
  assert_old
)
# A long smoke keeps its own attempt alive past the first expiry. When the
# runner loses contact, the last successful heartbeat must age out.
(
  source "$scripts_dir/with_web_heartbeat.sh"
  mkdir "$INCOMING_DIR-71-3"
  run_release stage 71-3
  KUBUS_TEST_LEASE=6 run_release promote 71-3
  heartbeat() {
    if [[ -f "$root/disconnected" ]]; then return 1; fi
    run_release heartbeat 71-3
  }
  echo 'sleep 11' > "$root/smoke"
  cat > "$root/live" <<'STUB'
set -eu
sleep 11
test "$(cat "$LIVE_DIR/kubus-web-revision.txt")" = "$SOURCE_SHA"
touch "$RELEASE_ROOT/../disconnected"
for _ in {1..25}; do
  if [[ ! -e "$RELEASE_ROOT/promotion.pending" ]]; then exit 0; fi
  sleep 1
done
exit 2
STUB
  # Transport loss does not rewrite a check's status. The independent
  # watchdog must still restore the root and prevent finalization.
  run_web_checks 2 "$root/smoke" "$root/live" 2>"$root/misses"
  if run_release finalize 71-3 2>/dev/null; then exit 1; fi
  test -f "$root/disconnected"
  grep -q 'heartbeat missed' "$root/misses"
)
test ! -e "$RELEASE_ROOT/promotion.pending"
assert_old
# Seed retained history with an older timestamp on the immediate predecessor.
(
  prev="$(cat "$LIVE_DIR/kubus-web-revision.txt")"
  obsolete=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  orphan=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
  scripts="$RELEASE_ROOT/host-scripts"
  mkdir -p "$scripts" "$RELEASE_ROOT/rollback-$prev" "$RELEASE_ROOT/rollback-$obsolete"
  touch -t 202001010000 "$RELEASE_ROOT/rollback-$prev"
  for sha in "$SOURCE_SHA" "$prev" "$obsolete" "$orphan"; do
    cp "$script" "$scripts/$sha.sh"
  done
  touch "$scripts/operator.sh"
  run_release promote
  RETAIN_RELEASE_COUNT=2 run_release finalize
  test -f "$scripts/$obsolete.sh"
  test ! -e "$scripts/$orphan.sh"
  run_release rollback
  assert_old
  run_release promote
  RETAIN_RELEASE_COUNT=1 run_release finalize
  test -f "$scripts/$SOURCE_SHA.sh"
  test -f "$scripts/$prev.sh"
  test -f "$scripts/operator.sh"
  test ! -e "$scripts/$obsolete.sh"
  test ! -e "$scripts/$orphan.sh"
  test -d "$RELEASE_ROOT/rollback-$prev"
  test ! -e "$RELEASE_ROOT/rollback-$obsolete"
  run_release rollback
  assert_old
  run_release promote
  RETAIN_RELEASE_COUNT=0 run_release finalize
  test -f "$scripts/$SOURCE_SHA.sh"
  test -f "$scripts/$prev.sh"
  run_release rollback
  assert_old
)
for step in staged recorded moved_old switched verified; do
  if KUBUS_TEST_STOP="$step" run_release promote; then echo "did not interrupt $step"; exit 1; else test "$?" = 97; fi
  if [[ "$step" == moved_old ]]; then test ! -e "$LIVE_DIR"; fi
  run_release recover
  assert_old
  run_release recover
done
run_release promote
test "$(cat "$LIVE_DIR/assets/retired.woff2")" = old
test "$(cat "$LIVE_DIR/main.dart.js_1.part.js")" = old
test "$(cat "$LIVE_DIR/assets/shared.png")" = "$root/new"
test ! -e "$LIVE_DIR/unlisted.php"
test ! -e "$RELEASE_DIR/assets/retired.woff2"
echo damaged > "$old/assets/shared.png"
id="$(stat -c '%d:%i' "$old")"
error="$(run_release recover 2>&1)"
[[ $error == *warning*inventory* && $error != *"$root"* ]]
test "$(stat -c '%d:%i' "$LIVE_DIR")" = "$id"
test ! -e "$RELEASE_ROOT/promotion.pending"
echo "$LIVE_DIR" > "$LIVE_DIR/assets/shared.png"
run_release promote
if KUBUS_TEST_STOP=removed_new run_release recover; then exit 1; else test "$?" = 97; fi
test ! -e "$LIVE_DIR"
run_release recover
assert_old
run_release promote
if KUBUS_TEST_STOP=restored run_release recover; then exit 1; else test "$?" = 97; fi
run_release recover
assert_old
# A cancelled runner may never invoke recover. The detached host command
# owns only this attempt and cannot undo a later retry of the same revision.
mkdir "$INCOMING_DIR-71-1" "$INCOMING_DIR-71-2"
run_release stage 71-1
KUBUS_TEST_LEASE=5 run_release promote 71-1
if run_release heartbeat 70-1 2>/dev/null; then echo 'stale heartbeat accepted'; exit 1; else test "$?" = 42; fi
run_release recover 70-1
pending_before="$(cat "$RELEASE_ROOT/promotion.pending")"
live_before="$(cat "$LIVE_DIR/index.html")"
manual_recovery_output="$(INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA" sh "$script" recover 2>&1)"
test "$manual_recovery_output" = 'No switch matched this manual attempt; a pending record remains.'
test "$(cat "$RELEASE_ROOT/promotion.pending")" = "$pending_before"
test "$(cat "$LIVE_DIR/index.html")" = "$live_before"
test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
if [[ -v KUBUS_TEST_BUSYBOX ]]; then
  # Discard can race the sleeping watchdog after runner cancellation.
  INCOMING_DIR="$INCOMING_DIR-71-1" CLEANUP_ATTEMPT=71-1 sh < "$script"
  test ! -e "$INCOMING_DIR-71-1"
  test -x "$RELEASE_ROOT/tools/$SOURCE_SHA/busybox"
fi
: > "$LIVE_DIR/kubus-web-revision.txt"
for _ in {1..25}; do
  if [[ ! -e "$RELEASE_ROOT/promotion.pending" ]]; then break; fi
  sleep 1
done
test ! -e "$RELEASE_ROOT/promotion.pending"
assert_old
run_release stage 71-2
echo corrupt >> "$INCOMING_DIR-71-2/staged/index.html"
if run_release promote 71-2 2>/dev/null; then echo 'promoted changed bytes'; exit 1; fi
assert_old
unset KUBUS_TEST_RENAME_ONLY
# Simulate the mv interface where Git Bash lacks renameat2. This tests the
# post-exchange directory identities and journal, not kernel atomicity.
(
  mkdir -p "$root/bin"
  export FIXTURE_MV="$(command -v mv)"
  cat > "$root/bin/mv" <<'STUB'
#!/usr/bin/env bash
set -eu
if [[ $1 == --help ]]; then echo --exchange; exit; fi
if [[ $1 == -T && $2 == --exchange ]]; then
  "$FIXTURE_MV" "$3" "$3.temp"
  "$FIXTURE_MV" "$4" "$3"
  "$FIXTURE_MV" "$3.temp" "$4"
  exit
fi
exec "$FIXTURE_MV" "$@"
STUB
  chmod +x "$root/bin/mv"
  export PATH="$root/bin:$PATH"
  if KUBUS_TEST_STOP=exchanged run_release promote; then exit 1; else test "$?" = 97; fi
  test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
  run_release recover
  assert_old
  run_release promote
  if KUBUS_TEST_STOP=exchanged_back run_release recover; then exit 1; else test "$?" = 97; fi
  assert_old
  run_release recover
  assert_old
)
run_release promote
run_release finalize
run_release recover
test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
if KUBUS_TEST_STOP=manual_rollback_before_pending run_release rollback; then exit 1; else test "$?" = 97; fi
recovery_output="$(INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA" sh "$script" recover 2>&1)"
test "$recovery_output" = "No interrupted switch found, nothing was moved. Live revision: $SOURCE_SHA"
test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
run_release rollback
assert_old
if [[ -v KUBUS_TEST_BUSYBOX ]]; then
  run_release promote
  run_release finalize
  rm -r "$INCOMING_DIR"
  sh "$RELEASE_ROOT/host-scripts/$SOURCE_SHA.sh" rollback
  assert_old
fi
echo 'Interrupted physical web promotions and verified recovery passed.'

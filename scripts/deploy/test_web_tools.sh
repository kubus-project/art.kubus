#!/usr/bin/env bash
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
script="$scripts/atomic_web_release.sh"
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
export RELEASE_ROOT="$root/releases-root" KUBUS_DEPLOY_TEST_MODE=1
export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
(
  web_tools_only=1 source "$script"
  if error="$(PATH="$root" check_web_commands 2>&1)"; then exit 1; fi
  [[ $error == "Missing web release commands: $web_commands" ]]
  mkdir "$RELEASE_ROOT"
  mode=promote
  elapsed=0
  date() { echo "$elapsed"; }
  sleep() { elapsed=$((elapsed + $1)); }
  flock() { [[ $* == '-n 9' && $elapsed -ge $available ]]; }
  available=121
  if lock_promotion; then exit 1; fi
  test "$elapsed" = 120
  mode=watch
  available=123
  lock_promotion
  test "$elapsed" = 123
)
echo 'All missing commands reported on one line. Promotion lock wait bounded at 120 seconds.'
if [[ ! -v KUBUS_TEST_BUSYBOX ]]; then exit 0; fi

source "$scripts/web_tools_fixture.sh"
unset -f stat
# Run the exact remote preflight in a child shell against the private fixture.
export DEPLOY_ATTEMPT=10-2
stage_fixture_tools "$DEPLOY_ATTEMPT"
sed -n '/^      id: capabilities$/,/^    - name:/s/^          //p' \
  "$scripts/../../.github/actions/deploy-web-artifact/action.yml" > "$root/preflight"
grep -q 'install-tools' "$root/preflight"
sh "$root/preflight"
test ! -e "$upload"
test ! -e "$RELEASE_ROOT/capability-$SOURCE_SHA"
published="$RELEASE_ROOT/tools/$SOURCE_SHA"
load_path() { web_tools_only=1 source "$published/atomic_web_release.sh"; }
(
  load_path
  for applet in stat cmp flock nohup; do
    [[ $(command -v "$applet") == "$published/bin/$applet" ]]
  done
  test "$(stat -c '%d:%i' "$root")" = "$(find "$root" -maxdepth 0 -printf '%D:%i')"
  test "$(stat -c %i "$root")" = "$(find "$root" -maxdepth 0 -printf '%i')"
  test "$(stat -c %d "$root")" = "$(find "$root" -maxdepth 0 -printf '%D')"
  test "$(stat -c %Y "$root")" -gt 0
  printf 'ok\n' > "$root/data"
  printf 'ok\n' | cmp -s - "$root/data"
  if printf 'bad\n' | cmp -s - "$root/data"; then exit 1; fi
  cmp -s "$root/data" "$root/data"
  exec 9>>"$root/lock"
  flock -n 9
  if (exec 9>>"$root/lock"; flock -n 9); then exit 1; fi
  nohup sh -c 'exit 0' </dev/null >"$root/log" 2>&1
)
printf '#!/bin/sh\necho native\n' > "$host_bin/stat"
chmod +x "$host_bin/stat"
(load_path; test "$(stat)" = native)
rm "$host_bin/stat"

# Reusing a version must leave the original inode intact.
id="$(find "$published/busybox" -printf '%D:%i')"
install_fixture_tools "$SOURCE_SHA"
[[ $(find "$published/busybox" -printf '%D:%i') == "$id" ]]
(
  export SOURCE_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  for fault in absent truncated; do
    stage_fixture_tools 13-1
    if [[ $fault == absent ]]; then rm "$upload/busybox"; else printf truncated > "$upload/busybox"; fi
    if sh "$upload/atomic_web_release.sh" install-tools 13-1 2>"$root/error"; then exit 1; fi
    grep -q 'missing or damaged BusyBox' "$root/error"
    test ! -e "$RELEASE_ROOT/tools/$SOURCE_SHA"
  done
)

# Prune only strictly named, inactive generations. Simulate a watcher still
# sleeping after its pending file was cleared and its helper retired.
(
  load_path
  previous=''
  old="$RELEASE_ROOT/tools/0123456789abcdef0123456789abcdef01234567"
  mkdir "$RELEASE_ROOT/tools/operator"
  link="$RELEASE_ROOT/tools/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  ln -s "$old" "$link"
  exec 6<"$old/busybox"
  flock -sn 6
  prune_web_tools
  test -d "$old"
  exec 6<&-
  prune_web_tools
  test ! -e "$old"
  test -L "$link"
  test -d "$published"
  test -d "$RELEASE_ROOT/tools/operator"
)
mv "$published/version" "$root/version"
if error="$(load_path 2>&1)"; then exit 1; fi
[[ $error == *'incomplete web tools directory'* ]]
mv "$root/version" "$published/version"
rm "$published/bin/stat" "$published/bin/nohup"
if error="$(load_path 2>&1)"; then exit 1; fi
[[ $error == 'Missing web release commands: stat nohup' ]]
printf corrupt >> "$published/busybox"
if error="$(load_path 2>&1)"; then exit 1; fi
[[ $error == *'missing or damaged BusyBox'* ]]
echo 'BusyBox upload integrity, PATH precedence, applets and retention passed.'

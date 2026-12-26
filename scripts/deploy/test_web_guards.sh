#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
script="$here/atomic_web_release.sh"
if [[ $# == 0 ]]; then
  for scenario in revision watchdog drift association challenge automatic link prune expired manual replaced retry manifest helper \
      damaged full unusable renew prune_failure journals published challenge_failure; do
    bash "$0" "$scenario" >/dev/null
    echo "Release guard passed: $scenario"
  done
  exit
fi
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
export KUBUS_DEPLOY_TEST_MODE=1 DEPLOYMENT_ENVIRONMENT=production
export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
export RELEASE_ROOT="$root/releases-root" LIVE_DIR="$root/current"
source "$here/web_tools_fixture.sh"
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
  INCOMING_DIR="$incoming" sh "$script" "$@"
}
assert_old() {
  test "$(cat "$LIVE_DIR/index.html")" = "$LIVE_DIR"
  (cd "$LIVE_DIR" && sha256sum -c SHA256SUMS >/dev/null)
}

if [[ $1 == published ]]; then
  cp -a "$INCOMING_DIR" "$INCOMING_DIR-81-2"
  if KUBUS_TEST_STOP=published run_release prepare; then exit 1; else test "$?" = 97; fi
  test -d "$RELEASE_DIR"
  run_release prepare 81-2
  exit
fi
run_release prepare
export KUBUS_TEST_RENAME_ONLY=1

# Exercise each destructive boundary with a fresh pair of physical directories.
journal="$RELEASE_ROOT/promotion-$SOURCE_SHA"
pending="$RELEASE_ROOT/promotion.pending"
mkdir "$INCOMING_DIR-81-1"
if [[ $1 == challenge || $1 == automatic || $1 == link ]]; then
  mkdir -p "$LIVE_DIR/.well-known/acme-challenge"
  echo stale > "$LIVE_DIR/.well-known/acme-challenge/old"
  if [[ $1 == link ]]; then
    ln -s old "$LIVE_DIR/.well-known/acme-challenge/token"
  fi
fi
mkdir -p "$LIVE_DIR/.well-known"
echo association > "$LIVE_DIR/.well-known/assetlinks.json"
run_release stage 81-1
fail_acme_copy() {
  mkdir "$root/bin"
  export FIXTURE_CP="$(command -v cp)"
  cat > "$root/bin/cp" <<'STUB'
#!/usr/bin/env bash
if [[ $2 == "$LIVE_DIR/.well-known/acme-challenge" ]]; then exit 1; fi
exec "$FIXTURE_CP" "$@"
STUB
  chmod +x "$root/bin/cp"
}
case "$1" in
  challenge_failure)
    mkdir "$LIVE_DIR/.well-known/acme-challenge"
    fail_acme_copy
    if PATH="$root/bin:$PATH" run_release promote 81-1; then exit 1; fi
    assert_old
    test ! -e "$pending"
    run_release stage 81-1 ;;
  drift|association)
    if [[ $1 == drift ]]; then echo operator > "$LIVE_DIR/added"
    else echo changed > "$LIVE_DIR/.well-known/assetlinks.json"; fi
    if result="$(run_release promote 81-1 2>&1)"; then exit 1; fi
    [[ $result == *'run again'* && $result != *"$root"* ]]
    test ! -e "$INCOMING_DIR-81-1/staged"
    test ! -e "$pending"
    assert_old
    exit ;;
  challenge|automatic)
    rm "$LIVE_DIR/.well-known/acme-challenge/old"
    echo fresh > "$LIVE_DIR/.well-known/acme-challenge/new" ;;
  manifest)
    echo bad >> "$INCOMING_DIR-81-1/staged/SHA256SUMS"
    if result="$(run_release promote 81-1 2>&1)"; then exit 1; fi
    [[ $result == *'manifest'* && $result != *"$root"* ]]
    assert_old
    exit ;;
  helper)
    mkdir "$RELEASE_ROOT/host-scripts"
    echo stale > "$RELEASE_ROOT/host-scripts/$SOURCE_SHA.sh"
    if result="$(KUBUS_TEST_LEASE=6 run_release promote 81-1 2>&1)"; then exit 1; fi
    [[ $result == *'helper differs'* && $result != *"$root"* ]]
    assert_old
    exit ;;
esac
run_release promote 81-1
case "$1" in
  challenge_failure)
    mkdir "$LIVE_DIR/.well-known/pki-validation"
    echo current > "$LIVE_DIR/.well-known/pki-validation/token"
    result="$(PATH="$root/bin:$PATH" run_release recover 81-1 2>&1)"
    [[ $result == *warning* ]]
    test "$(cat "$LIVE_DIR/.well-known/pki-validation/token")" = current ;;
  revision)
    : > "$LIVE_DIR/kubus-web-revision.txt"
    run_release rollback 81-1 ;;
  manual)
    run_release recover
    test -s "$pending"
    if run_release rollback 2>/dev/null; then exit 1; fi
    if run_release finalize 2>/dev/null; then exit 1; fi
    test -s "$pending"
    run_release recover 81-1 ;;
  expired)
    touch -t 202001010000 "$pending"
    if run_release heartbeat 81-1 2>/dev/null; then exit 1; else test "$?" = 42; fi
    if run_release finalize 81-1 2>/dev/null; then exit 1; fi
    test -s "$pending"
    run_release recover 81-1 ;;
  replaced)
    mv "$old" "$old.real"
    cp -a "$old.real" "$old"
    if run_release finalize 81-1 2>/dev/null; then exit 1; fi
    test -s "$pending"
    mv "$old" "$old.copy"
    mv "$old.real" "$old"
    run_release recover 81-1 ;;
  link)
    test "$(cat "$LIVE_DIR/.well-known/acme-challenge/token")" = stale
    test -L "$LIVE_DIR/.well-known/acme-challenge/token"
    run_release recover 81-1 ;;
  challenge|automatic)
    test ! -e "$LIVE_DIR/.well-known/acme-challenge/old"
    test -s "$LIVE_DIR/.well-known/acme-challenge/new"
    rm -r "$LIVE_DIR/.well-known/acme-challenge"
    mkdir "$LIVE_DIR/.well-known/pki-validation"
    echo current > "$LIVE_DIR/.well-known/pki-validation/token"
    if [[ $1 == challenge ]]; then
      run_release finalize 81-1
      run_release rollback
    else
      if KUBUS_TEST_STOP=challenges run_release recover 81-1; then exit 1; else test "$?" = 97; fi
      test -s "$pending"
      run_release recover 81-1
    fi
    test ! -e "$LIVE_DIR/.well-known/acme-challenge"
    test "$(cat "$LIVE_DIR/.well-known/pki-validation/token")" = current
    test "$(cat "$LIVE_DIR/.well-known/assetlinks.json")" = association
    test ! -e "$RELEASE_ROOT/failed-$SOURCE_SHA/.well-known/assetlinks.json" ;;
  damaged)
    run_release finalize 81-1
    echo damaged > "$old/index.html"
    if run_release rollback 2>/dev/null; then exit 1; fi
    test ! -e "$pending"
    grep -q '^81-1 ' "$journal"
    test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
    exit ;;
  full)
    mkdir "$LIVE_DIR/.well-known/acme-challenge"
    echo token > "$LIVE_DIR/.well-known/acme-challenge/token"
    token="$(stat -c %i "$LIVE_DIR/.well-known/acme-challenge/token")"
    mkdir "$journal.files.check" "$journal.files.tmp"
    result="$(run_release recover 81-1 2>&1)"
    [[ $result == *warning* && $result != *"$root"* ]]
    test "$(cat "$LIVE_DIR/.well-known/acme-challenge/token")" = token
    test "$(stat -c %i "$RELEASE_ROOT/failed-$SOURCE_SHA/.well-known/acme-challenge/token")" = "$token" ;;
  unusable)
    run_release finalize 81-1
    mv "$old" "$old.real"
    cp -a "$old.real" "$old"
    cp -a "$INCOMING_DIR" "$INCOMING_DIR-81-2"
    for operation in prepare stage promote; do run_release "$operation" 81-2; done
    result="$(run_release finalize 81-2 2>&1)"
    [[ $result == *warning*rollback* && $result != *"$root"* ]]
    test ! -e "$pending"
    test "$(cat "$LIVE_DIR/index.html")" = "$root/new"
    mv "$old" "$old.copy"
    mv "$old.real" "$old"
    echo damaged > "$old/.well-known/assetlinks.json"
    result="$(run_release finalize 81-2 2>&1)"
    [[ $result == *warning*rollback* ]]
    exit ;;
  renew)
    touch -d '19 minutes ago' "$pending"
    mkdir "$root/bin"
    # Simulate the end of verification 90 seconds after admission.
    echo '#!/usr/bin/env bash' > "$root/bin/date"
    echo 'if [[ -f "$RELEASE_ROOT/clock" ]]; then echo $(( $(command -p date +%s) + 90 ))
      else touch "$RELEASE_ROOT/clock"; command -p date "$@"; fi' >> "$root/bin/date"
    chmod +x "$root/bin/date"
    PATH="$root/bin:$PATH" run_release finalize 81-1
    run_release rollback ;;
  prune_failure)
    mkdir "$INCOMING_DIR-81-1/history"
    result="$(run_release finalize 81-1 2>&1)"
    [[ $result == *warning*prun* && $result != *"$root"* ]]
    test ! -e "$pending"
    run_release rollback ;;
  journals)
    gone=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    for rev in "$SOURCE_SHA" "$gone"; do
      mkdir "$RELEASE_ROOT/failed-$rev" "$RELEASE_ROOT/failed-$rev.retry-1"
      touch "$RELEASE_ROOT/promotion-$rev"{,.files,.watch}
    done
    RETAIN_RELEASE_COUNT=0 run_release finalize 81-1
    for suffix in '' .files .watch; do
      test ! -e "$RELEASE_ROOT/promotion-$gone$suffix"
      test -f "$journal$suffix"
    done
    run_release rollback ;;
  prune)
    mkdir "$RELEASE_ROOT/rollback-notes rollback-$SOURCE_SHA"
    (cd "$RELEASE_ROOT" && RETAIN_RELEASE_COUNT=0 run_release finalize 81-1)
    test -d "$old"
    test -s "$journal"
    run_release rollback ;;
  watchdog)
    run_release finalize 81-1
    : > "$LIVE_DIR/kubus-web-revision.txt"
    if run_release rollback 2>/dev/null; then exit 1; fi
    echo "$SOURCE_SHA" > "$LIVE_DIR/kubus-web-revision.txt"
    if KUBUS_TEST_LEASE=2 KUBUS_TEST_STOP=removed_new run_release rollback; then exit 1; else test "$?" = 97; fi
    test ! -e "$LIVE_DIR"
    for _ in {1..15}; do
      if [[ ! -e $pending ]]; then break; fi
      sleep 1
    done ;;
  retry)
    run_release finalize 81-1
    id="$(stat -c '%d:%i' "$LIVE_DIR")"
    cp -a "$INCOMING_DIR" "$INCOMING_DIR-81-2"
    for operation in prepare stage promote heartbeat finalize discard; do run_release "$operation" 81-2; done
    test ! -e "$INCOMING_DIR-81-2"
    test "$(stat -c '%d:%i' "$LIVE_DIR")" = "$id"
    test ! -e "$pending"
    mkdir "$INCOMING_DIR-81-3"
    echo corrupt > "$LIVE_DIR/index.html"
    if run_release stage 81-3 2>/dev/null; then exit 1; fi
    run_release rollback ;;
  *) exit 2 ;;
esac
test ! -e "$pending"
assert_old

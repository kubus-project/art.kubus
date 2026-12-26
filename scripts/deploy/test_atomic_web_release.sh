#!/usr/bin/env sh
set -eu

script_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
release_script="$script_dir/atomic_web_release.sh"
tmp_root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$tmp_root"' EXIT HUP INT TERM

export KUBUS_DEPLOY_TEST_MODE=1
export LIVE_DIR="$tmp_root/current"
export RELEASE_ROOT="$tmp_root/releases-root"
export RETAIN_RELEASE_COUNT=3
mkdir -p "$LIVE_DIR" "$RELEASE_ROOT"
script="$release_script"
. "$script_dir/web_tools_fixture.sh"
release_script="$script"
printf 'previous placeholder\n' > "$LIVE_DIR/index.html"
mkdir -p "$LIVE_DIR/.well-known/acme-challenge"
printf 'host-owned validation\n' > "$LIVE_DIR/.well-known/acme-challenge/token"
# A previous release already published an association file; a new release that
# ships a changed one must win over this stale live copy.
printf 'stale live association\n' > "$LIVE_DIR/.well-known/assetlinks.json"

build_archive() {
  payload="$1"
  mkdir -p "$INCOMING_DIR"
  (
    cd "$payload"
    find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
  )
  archive="art-kubus-web-$SOURCE_SHA.tar.gz"
  tar -C "$payload" -czf "$INCOMING_DIR/$archive" .
  (cd "$INCOMING_DIR" && sha256sum "$archive" > "$archive.sha256")
}

export SOURCE_SHA=0123456789abcdef0123456789abcdef01234567
export DEPLOYMENT_ENVIRONMENT=development
export INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA"
export RELEASE_DIR="$RELEASE_ROOT/releases/$SOURCE_SHA"
payload="$tmp_root/dev-payload"
mkdir -p "$payload"
printf '<html>development</html>\n' > "$payload/index.html"
printf '%s\n' "$SOURCE_SHA" > "$payload/kubus-web-revision.txt"
printf 'RewriteEngine On\nRewriteRule ^app$ index.html [L]\n' > "$payload/.htaccess"
mkdir -p "$payload/.well-known"
printf 'artifact association\n' > "$payload/.well-known/assetlinks.json"
build_archive "$payload"

if sh "$release_script" prepare >/dev/null 2>&1; then
  echo 'development preparation accepted a missing private password file' >&2
  exit 1
fi
[ -d "$LIVE_DIR" ] && [ ! -e "$RELEASE_DIR" ]
mkdir -p "$RELEASE_ROOT/auth"
chmod 0711 "$RELEASE_ROOT/auth"
printf 'test-user:$2y$test-only-hash\n' > "$RELEASE_ROOT/auth/passwd"
chmod 0600 "$RELEASE_ROOT/auth/passwd"
if sh "$release_script" prepare >/dev/null 2>&1; then
  echo 'development preparation accepted a password file unreadable by Apache' >&2
  exit 1
fi
chmod 0644 "$RELEASE_ROOT/auth/passwd"
chmod 0700 "$RELEASE_ROOT/auth"
if sh "$release_script" prepare >/dev/null 2>&1; then
  echo 'development preparation accepted an auth directory Apache cannot traverse' >&2
  exit 1
fi
chmod 0711 "$RELEASE_ROOT/auth"
sh "$release_script" prepare >/dev/null
[ -d "$RELEASE_DIR" ]
grep -Fq 'AuthUserFile "'"$RELEASE_ROOT/auth/passwd"'"' "$RELEASE_DIR/.htaccess"
grep -Fq 'RewriteRule ^app$ index.html [L]' "$RELEASE_DIR/.htaccess"
[ -f "$RELEASE_ROOT/host-policy/$SOURCE_SHA" ]
sh "$release_script" promote >/dev/null
[ -d "$LIVE_DIR" ] && [ ! -L "$LIVE_DIR" ]
[ "$(cat "$LIVE_DIR/kubus-web-revision.txt")" = "$SOURCE_SHA" ]
[ -d "$RELEASE_ROOT/rollback-$SOURCE_SHA" ]
sh "$release_script" recover >/dev/null
[ "$(cat "$LIVE_DIR/index.html")" = 'previous placeholder' ]
# Repeating a failed smoke on the same immutable SHA must always restore live.
sh "$release_script" promote >/dev/null
[ "$(cat "$LIVE_DIR/.well-known/acme-challenge/token")" = 'host-owned validation' ]
[ "$(cat "$LIVE_DIR/.well-known/assetlinks.json")" = 'artifact association' ]
sh "$release_script" recover >/dev/null
[ "$(cat "$LIVE_DIR/index.html")" = 'previous placeholder' ]
[ -d "$RELEASE_ROOT/failed-$SOURCE_SHA.retry-1" ]

# The immutable directory cannot be silently replaced by a changed artifact.
printf '<html>changed</html>\n' > "$payload/index.html"
rm -rf "$INCOMING_DIR"
build_archive "$payload"
if sh "$release_script" prepare >/dev/null 2>&1; then
  echo 'an existing SHA release accepted different payload bytes' >&2
  exit 1
fi

export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
export DEPLOYMENT_ENVIRONMENT=production
export INCOMING_DIR="$RELEASE_ROOT/incoming-$SOURCE_SHA"
export RELEASE_DIR="$RELEASE_ROOT/releases/$SOURCE_SHA"
production="$tmp_root/prod-payload"
mkdir -p "$production"
printf '<html>production</html>\n' > "$production/index.html"
printf '%s\n' "$SOURCE_SHA" > "$production/kubus-web-revision.txt"
printf 'AuthType Basic\nRequire valid-user\n' > "$production/.htaccess"
build_archive "$production"
if sh "$release_script" prepare >/dev/null 2>&1; then
  echo 'production accepted development auth directives' >&2
  exit 1
fi
printf 'RewriteEngine On\n' > "$production/.htaccess"
rm -rf "$INCOMING_DIR"
build_archive "$production"
sh "$release_script" prepare >/dev/null
sh "$release_script" promote >/dev/null
mkdir "$RELEASE_ROOT/rollback-0000000000000000000000000000000000000000"
mkdir "$RELEASE_ROOT/failed-0000000000000000000000000000000000000000"
mkdir "$RELEASE_ROOT/rollback-domenca-initial"
export RETAIN_RELEASE_COUNT=0
sh "$release_script" finalize >/dev/null
[ ! -e "$RELEASE_ROOT/rollback-0000000000000000000000000000000000000000" ]
[ ! -e "$RELEASE_ROOT/failed-0000000000000000000000000000000000000000" ]
[ -d "$RELEASE_ROOT/rollback-domenca-initial" ]
if grep -Eiq 'AuthType|AuthUserFile|KUBUS HOST DEVELOPMENT AUTH' "$LIVE_DIR/.htaccess"; then
  echo 'production inherited development authentication' >&2
  exit 1
fi
[ -d "$RELEASE_ROOT/rollback-$SOURCE_SHA" ]
sh "$release_script" rollback >/dev/null
[ "$(cat "$LIVE_DIR/index.html")" = 'previous placeholder' ]
sh "$release_script" promote >/dev/null
sh "$release_script" recover >/dev/null
[ "$(cat "$LIVE_DIR/index.html")" = 'previous placeholder' ]

echo 'Netcup physical release, private auth, checksum and rollback tests passed.'

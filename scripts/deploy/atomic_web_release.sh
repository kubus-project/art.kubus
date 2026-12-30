#!/usr/bin/env sh

set -eu

development_policy_begin='# BEGIN KUBUS HOST DEVELOPMENT AUTH'
development_policy_end='# END KUBUS HOST DEVELOPMENT AUTH'

die() {
  echo "atomic web release: $*" >&2
  exit 1
}

# The retained helper carries its own pin. A fresh rollback shell needs only
# the same release contract as promotion, even after the upload is discarded.
busybox_sha256=a8f8e4d190ee9a769d8e9487c3fd4b7031c7f3c3163bd20ab8a86d309c0a28eb
web_commands='grep sed cut tr sha256sum tar gzip cp mv find chmod stat cmp sort flock nohup sleep date touch mkdir rm ls cat dirname sh readlink'

check_web_commands() {
  missing=''
  for command_name in $web_commands; do
    command -v "$command_name" >/dev/null 2>&1 || missing="$missing $command_name"
  done
  if [ -n "$missing" ]; then
    printf 'Missing web release commands:%s\n' "$missing" >&2
    return 1
  fi
}

verify_busybox() {
  [ -f "$1/busybox" ] && [ ! -L "$1/busybox" ] &&
    [ "${#busybox_sha256}" = 64 ] &&
    printf '%s  %s\n' "$busybox_sha256" "$1/busybox" | sha256sum -c - >/dev/null ||
    die "missing or damaged BusyBox"
}

tools_version_matches() {
  [ -f "$1/version" ] && [ ! -L "$1/version" ] &&
    read -r tools_revision < "$1/version" && [ "$tools_revision" = "$2" ]
}

web_tools_path() {
  tools="${1:-$RELEASE_ROOT/tools/$SOURCE_SHA}"
  # Ordinary developer fixtures can still exercise the native commands.
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ] && [ ! -e "$RELEASE_ROOT/tools" ]; then return; fi
  [ -d "$RELEASE_ROOT" ] && [ ! -L "$RELEASE_ROOT" ] && [ ! -L "$RELEASE_ROOT/tools" ] &&
    [ -d "$tools" ] && [ ! -L "$tools" ] && [ -d "$tools/bin" ] && [ ! -L "$tools/bin" ] &&
    tools_version_matches "$tools" "$SOURCE_SHA" ||
    die "incomplete web tools directory"
  verify_busybox "$tools"
  [ -x "$tools/busybox" ] || die "BusyBox is not executable"
  for applet in "$tools/bin/"*; do
    if [ ! -e "$applet" ] && [ ! -L "$applet" ]; then continue; fi
    case " $web_commands " in
      *" ${applet##*/} "*) ;;
      *) die "unexpected web tool" ;;
    esac
    [ -L "$applet" ] && [ "$(readlink "$applet")" = ../busybox ] || die "invalid web tool link"
  done
  # Watch and trap-driven recovery may have inherited the parent's PATH.
  case ":$PATH:" in *":$tools/bin:"*) ;; *) PATH="$PATH:$tools/bin" ;; esac
  export PATH
  check_web_commands || exit 1
  # Keep a shared lock for the entire process, including a sleeping watchdog.
  exec 8<"$tools/busybox"
  flock -sn 8 || die "web tools are being retired"
}

install_web_tools() {
  case "$RELEASE_ROOT" in
    /deploy/app.kubus.site|/deploy/dev.kubus.site) ;;
    /tmp/kubus-netcup-test-*/releases-root) [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ] || die "invalid test root" ;;
    *) die "invalid web tools root" ;;
  esac
  [ ! -L "$RELEASE_ROOT" ] && [ ! -L "$RELEASE_ROOT/tools" ] || die "unsafe tools parent"
  printf '%s' "$SOURCE_SHA" | grep -Eq '^[0-9a-f]{40}$' || die "invalid tools revision"
  printf '%s' "$1" | grep -Eq '^[0-9]+-[0-9]+$' || die "invalid tools attempt"
  upload="$RELEASE_ROOT/tools/.upload-$SOURCE_SHA-$1"
  destination="$RELEASE_ROOT/tools/$SOURCE_SHA"
  [ -d "$upload" ] && [ ! -L "$upload" ] && [ -f "$upload/atomic_web_release.sh" ] &&
    [ ! -L "$upload/atomic_web_release.sh" ] || die "incomplete tools upload"
  trap 'rm -rf -- "$upload"' EXIT
  verify_busybox "$upload"
  chmod 700 "$upload" "$upload/busybox"
  mkdir "$upload/bin"
  applets="$("$upload/busybox" --list)" || die "cannot list BusyBox applets"
  for name in $web_commands; do
    if printf '%s\n' "$applets" | grep -Fxq "$name"; then
      "$upload/busybox" ln -s ../busybox "$upload/bin/$name"
    fi
  done
  printf '%s\n' "$SOURCE_SHA" > "$upload/version"
  # Check the combined PATH and the lock implementation before publication.
  (web_tools_path "$upload")
  # Publish only a complete directory. Never merge with or overwrite a retry.
  if [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
    mv -Tn "$upload" "$destination"
  fi
  web_tools_path
  [ -f "$tools/atomic_web_release.sh" ] && [ ! -L "$tools/atomic_web_release.sh" ] &&
    printf '%s  %s\n' "$WEB_HELPER_SHA256" "$tools/atomic_web_release.sh" | sha256sum -c - >/dev/null ||
    die "different tools helper"
}

require_absolute_path() {
  label="$1"
  value="$2"
  case "$value" in
    /*) ;;
    *) die "$label must be an absolute path" ;;
  esac
  case "$value" in
    *..*) die "$label must not contain '..'" ;;
  esac
  [ "$value" != "/" ] || die "$label must not be the filesystem root"
}

validate_contract() {
  printf '%s' "$SOURCE_SHA" | grep -Eq '^[0-9a-f]{40}$' \
    || die "SOURCE_SHA must be a full lowercase commit SHA"
  case "$DEPLOYMENT_ENVIRONMENT" in
    development|production) ;;
    *) die "DEPLOYMENT_ENVIRONMENT must be development or production" ;;
  esac
  require_absolute_path LIVE_DIR "$LIVE_DIR"
  require_absolute_path RELEASE_ROOT "$RELEASE_ROOT"
  require_absolute_path INCOMING_DIR "$INCOMING_DIR"
  require_absolute_path RELEASE_DIR "$RELEASE_DIR"

  expected_incoming="$RELEASE_ROOT/incoming-$SOURCE_SHA"
  if [ "$attempt" != manual ]; then expected_incoming="$expected_incoming-$attempt"; fi
  [ "$INCOMING_DIR" = "$expected_incoming" ] && [ ! -L "$INCOMING_DIR" ] \
    || die "INCOMING_DIR is outside the release contract"
  [ "$RELEASE_DIR" = "$RELEASE_ROOT/releases/$SOURCE_SHA" ] \
    || die "RELEASE_DIR is outside the release contract"
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ]; then
    case "$SOURCE_SHA" in
      0123456789abcdef0123456789abcdef01234567|89abcdef0123456789abcdef0123456789abcdef) ;;
      *) die "test mode requires a test-only source SHA" ;;
    esac
    test_root="${LIVE_DIR%/current}"
    case "$test_root" in /tmp/kubus-netcup-test-*) ;; *) die "test mode requires an isolated /tmp root" ;; esac
    [ "$LIVE_DIR" = "$test_root/current" ] \
      && [ "$RELEASE_ROOT" = "$test_root/releases-root" ] \
      || die "test mode paths differ from the isolated fixture"
  else
    case "$DEPLOYMENT_ENVIRONMENT:$LIVE_DIR:$RELEASE_ROOT" in
      production:/app.kubus.site/httpdocs:/deploy/app.kubus.site|development:/dev.kubus.site/httpdocs:/deploy/dev.kubus.site) ;;
      *) die "deployment paths are not the approved Netcup environment pair" ;;
    esac
  fi
  if [ -L "$LIVE_DIR" ] || [ ! -d "$LIVE_DIR" ]; then
    [ ! -e "$LIVE_DIR" ] && [ ! -L "$LIVE_DIR" ] && { [ "$mode" = recover ] || [ "$mode" = watch ]; } \
      || die "LIVE_DIR must be a physical Netcup document root"
  fi
  printf '%s' "$RETAIN_RELEASE_COUNT" | grep -Eq '^[0-9]+$' \
    || die "RETAIN_RELEASE_COUNT must be a non-negative integer"
  [ "$RETAIN_RELEASE_COUNT" -le 50 ] \
    || die "RETAIN_RELEASE_COUNT must not exceed 50"
}

verify_artifact_release() {
  candidate="$1"
  [ -f "$candidate/index.html" ] || die "release is missing index.html"
  [ -f "$candidate/.htaccess" ] || die "release is missing .htaccess"
  [ -f "$candidate/SHA256SUMS" ] || die "release is missing SHA256SUMS"
  [ "$(tr -d '\r\n' < "$candidate/kubus-web-revision.txt")" = "$SOURCE_SHA" ] \
    || die "release revision does not match SOURCE_SHA"
  (cd "$candidate" && sha256sum -c SHA256SUMS)
}

reject_auth_policy() {
  htaccess="$1"
  if grep -Eiq \
    '^[[:space:]]*(AuthType|AuthName|AuthUserFile|Require[[:space:]]+valid-user)([[:space:]]|$)' \
    "$htaccess"; then
    die "source artifact unexpectedly contains HTTP authentication policy"
  fi
  if grep -Fq "$development_policy_begin" "$htaccess" \
    || grep -Fq "$development_policy_end" "$htaccess"; then
    die "source artifact unexpectedly contains development host policy markers"
  fi
}

development_auth_file() {
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ]; then
    printf '%s' "$RELEASE_ROOT/auth/passwd"
  else
    # Apache sees the subscription's real filesystem, while SSH is chrooted.
    # An AuthUserFile starting with /deploy therefore returns HTTP 500.
    printf '%s' '/var/www/vhosts/hosting249437.a153b.netcup.net/deploy/dev.kubus.site/auth/passwd'
  fi
}

validate_auth_source() {
  readable_auth_file='/deploy/dev.kubus.site/auth/passwd'
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ]; then readable_auth_file="$RELEASE_ROOT/auth/passwd"; fi
  [ -f "$readable_auth_file" ] && [ -r "$readable_auth_file" ] && [ -s "$readable_auth_file" ] \
    || die "development authentication source is not a readable non-empty file"
  # Readability as the SSH user does not imply readability as Apache. Require
  # the host's proven read/traverse policy before changing the public root.
  [ "$(ls -ld "$readable_auth_file" | cut -c 8)" = r ] \
    || die "development password file must be readable by Apache (mode 0644)"
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ]; then
    auth_directories="$RELEASE_ROOT/auth"
  else
    auth_directories='/deploy /deploy/dev.kubus.site /deploy/dev.kubus.site/auth'
  fi
  for auth_directory in $auth_directories; do
    [ "$(ls -ld "$auth_directory" | cut -c 10)" = x ] \
      || die "development authentication directory must be traversable by Apache"
  done
  grep -Eq '^[^:[:space:]]+:[^:[:space:]]+' "$readable_auth_file" \
    || die "development authentication source has no usable credential record"
}

expected_application_htaccess_hash() {
  manifest="$1"
  entry_count="$(grep -Ec '^[0-9a-f]{64} [ *]\./\.htaccess$' "$manifest" || true)"
  [ "$entry_count" -eq 1 ] \
    || die "artifact checksum manifest must contain exactly one .htaccess entry"
  grep -E '^[0-9a-f]{64} [ *]\./\.htaccess$' "$manifest" | cut -d ' ' -f 1
}

# Use the same canonical record for writing and exact verification.
host_policy() {
  printf 'version=1\nenvironment=%s\nsource_sha=%s\napplication_htaccess_sha256=%s\nfinal_htaccess_sha256=%s\n' \
    "$DEPLOYMENT_ENVIRONMENT" "$SOURCE_SHA" "$2" "$(sha256sum "$1/.htaccess" | cut -d ' ' -f 1)"
}

write_host_policy_manifest() {
  mkdir -p "$RELEASE_ROOT/host-policy"
  umask 077
  host_policy "$@" > "$INCOMING_DIR/policy.tmp"
  stat -c '%d:%i' "$INCOMING_DIR/policy.tmp" > "$INCOMING_DIR/policy.id"
  mv "$INCOMING_DIR/policy.tmp" "$RELEASE_ROOT/host-policy/$SOURCE_SHA"
}

verify_host_policy_manifest() {
  host_policy "$@" | cmp -s - "$RELEASE_ROOT/host-policy/$SOURCE_SHA" || die "host-policy record mismatch"
}

apply_development_policy() {
  candidate="$1"
  application_htaccess="$candidate/.htaccess"
  reject_auth_policy "$application_htaccess"

  auth_file="$(development_auth_file)"
  validate_auth_source

  prepared_htaccess="$candidate/.htaccess.host-policy"
  {
    printf '%s\n' "$development_policy_begin"
    printf 'AuthType Basic\n'
    printf 'AuthName "Protected development site"\n'
    printf 'AuthUserFile "%s"\n' "$auth_file"
    printf 'Require valid-user\n'
    printf '%s\n\n' "$development_policy_end"
    cat "$application_htaccess"
  } > "$prepared_htaccess"
  chmod 0644 "$prepared_htaccess"
  mv "$prepared_htaccess" "$application_htaccess"
}

verify_development_policy() {
  release="$1"
  htaccess="$release/.htaccess"
  manifest="$release/SHA256SUMS"
  application_hash="$(expected_application_htaccess_hash "$manifest")"
  verification_dir="$INCOMING_DIR/host-policy-verification"
  application_copy="$verification_dir/application.htaccess"
  filtered_manifest="$verification_dir/SHA256SUMS.without-htaccess"

  [ "$(sed -n '1p' "$htaccess")" = "$development_policy_begin" ] \
    || die "development authentication policy is not the first .htaccess block"
  [ "$(grep -Fxc "$development_policy_begin" "$htaccess" || true)" -eq 1 ] \
    || die "development authentication policy begin marker is duplicated"
  [ "$(grep -Fxc "$development_policy_end" "$htaccess" || true)" -eq 1 ] \
    || die "development authentication policy end marker is missing or duplicated"
  [ "$(grep -Eic '^[[:space:]]*AuthType[[:space:]]+Basic[[:space:]]*$' "$htaccess" || true)" -eq 1 ] \
    || die "development authentication policy must contain exactly one AuthType Basic directive"
  [ "$(grep -Eic '^[[:space:]]*Require[[:space:]]+valid-user[[:space:]]*$' "$htaccess" || true)" -eq 1 ] \
    || die "development authentication policy must contain exactly one Require valid-user directive"
  auth_file="$(development_auth_file)"
  [ "$(grep -Eic '^[[:space:]]*AuthUserFile[[:space:]]+' "$htaccess")" = 1 ] &&
    grep -Fxq "AuthUserFile \"$auth_file\"" "$htaccess" || die "unexpected development authentication source"
  validate_auth_source

  rm -rf "$verification_dir"
  mkdir -p "$verification_dir"
  sed "1,/^${development_policy_end}$/d" "$htaccess" | sed '1{/^$/d;}' > "$application_copy"
  [ "$(sha256sum "$application_copy" | cut -d ' ' -f 1)" = "$application_hash" ] \
    || die "development policy did not preserve the application .htaccess rules"
  grep -Ev '^[0-9a-f]{64} [ *]\./\.htaccess$' "$manifest" > "$filtered_manifest"
  (cd "$release" && sha256sum -c "$filtered_manifest")
  rm -rf "$verification_dir"
  verify_host_policy_manifest "$release" "$application_hash"
}

verify_production_policy() {
  release="$1"
  reject_auth_policy "$release/.htaccess"
  verify_artifact_release "$release"
  application_hash="$(expected_application_htaccess_hash "$release/SHA256SUMS")"
  verify_host_policy_manifest "$release" "$application_hash"
}

verify_prepared_release() {
  release="$1"
  [ -d "$release" ] || die "prepared release directory is missing"
  [ "$(tr -d '\r\n' < "$release/kubus-web-revision.txt")" = "$SOURCE_SHA" ] \
    || die "prepared release revision does not match SOURCE_SHA"
  case "$DEPLOYMENT_ENVIRONMENT" in
    development) verify_development_policy "$release" ;;
    production) verify_production_policy "$release" ;;
  esac
}

prepare() {
  archive="art-kubus-web-$SOURCE_SHA.tar.gz"
  archive_path="$INCOMING_DIR/$archive"
  checksum_path="$archive_path.sha256"
  candidate="$INCOMING_DIR/payload"

  [ -f "$archive_path" ] || die "incoming archive is missing"
  [ -f "$checksum_path" ] || die "incoming archive checksum is missing"
  (cd "$INCOMING_DIR" && sha256sum -c "$archive.sha256")

  rm -rf "$candidate"
  mkdir "$candidate"
  tar -xzf "$archive_path" -C "$candidate"
  verify_artifact_release "$candidate"
  reject_auth_policy "$candidate/.htaccess"
  application_hash="$(expected_application_htaccess_hash "$candidate/SHA256SUMS")"

  case "$DEPLOYMENT_ENVIRONMENT" in
    development) apply_development_policy "$candidate" ;;
    production) ;;
  esac

  if [ -e "$RELEASE_DIR" ] || [ -L "$RELEASE_DIR" ]; then
    [ -d "$RELEASE_DIR" ] || die "immutable release path is not a directory"
    [ "$(sha256sum "$candidate/SHA256SUMS" | cut -d ' ' -f 1)" = "$(sha256sum "$RELEASE_DIR/SHA256SUMS" | cut -d ' ' -f 1)" ] \
      || die "existing immutable release does not match the uploaded artifact manifest"
    [ "$(sha256sum "$candidate/.htaccess" | cut -d ' ' -f 1)" = "$(sha256sum "$RELEASE_DIR/.htaccess" | cut -d ' ' -f 1)" ] \
      || die "existing immutable release does not match the current host policy"
    rm -rf "$candidate"
    verify_prepared_release "$RELEASE_DIR"
    return
  fi

  mkdir -p "$RELEASE_ROOT/releases"
  identity "$candidate" > "$INCOMING_DIR/release.id"
  write_host_policy_manifest "$candidate" "$application_hash"
  mv "$candidate" "$RELEASE_DIR"
  checkpoint published
  verify_prepared_release "$RELEASE_DIR"
}

next_failed_path() {
  failed_base="$RELEASE_ROOT/failed-$SOURCE_SHA"
  failed_result="$failed_base"
  failed_attempt=0
  while [ -e "$failed_result" ] || [ -L "$failed_result" ]; do
    failed_attempt=$((failed_attempt + 1))
    failed_result="$failed_base.retry-$failed_attempt"
  done
  printf '%s\n' "$failed_result"
}

# Only files listed in the previous sealed artifact are eligible. Never inherit
# arbitrary files, host rules or another generation of compatibility copies.
retain_previous_assets() {
  [ -f "$LIVE_DIR/SHA256SUMS" ] || return 0
  while read -r hash file; do
    file="${file#\*}"
    case "$file" in
      ./*) file="${file#./}" ;;
      *) die "unexpected predecessor manifest path" ;;
    esac
    case "/$file" in */.*|*\\*) continue ;; esac
    case "$file" in
      assets/*|canvaskit/*|family/*|splash/*|seo-fonts/*|images/*|app-icons/*|local/*|*.part.js|*.wasm|*.mjs|*.js|*.png|*.ico) ;;
      *) continue ;;
    esac
    case "$file" in
      *.php*|*.phtml|*.cgi|*.pl|*.sh|*.html) continue ;;
    esac
    if [ ! -e "$candidate_dir/$file" ]; then
      [ -f "$LIVE_DIR/$file" ] && [ ! -L "$LIVE_DIR/$file" ] || die "unsafe predecessor asset"
      mkdir -p "$(dirname "$candidate_dir/$file")"
      cp "$LIVE_DIR/$file" "$candidate_dir/$file"
      [ "$(sha256sum "$candidate_dir/$file" | cut -d ' ' -f 1)" = "$hash" ] || die "asset copy changed"
    fi
  done < "$LIVE_DIR/SHA256SUMS"
}

# Hash every predecessor file, including the original SHA256SUMS and host
# policy. Exclude only the two mutable certificate directories.
inventory() (
  cd "$1"
  walk() { find . \( -path ./.well-known/acme-challenge -o -path ./.well-known/pki-validation \) -prune -o "$@"; }
  special="$(walk ! -type f ! -type d -print -quit)"
  [ -z "$special" ] || die "non-regular file in document root"
  walk -type f -exec sha256sum {} + > "$inventory_file.tmp"
  LC_ALL=C sort "$inventory_file.tmp"
  rm -f "$inventory_file.tmp"
)

verify_previous() (
  trap 'rm -f "$inventory_file.check" "$inventory_file.tmp"' EXIT
  [ -d "$1" ] && [ ! -L "$1" ] || die "unsafe predecessor"
  inventory "$1" > "$inventory_file.check"
  cmp -s "$inventory_file" "$inventory_file.check" || die "predecessor inventory changed"
)

challenges='acme-challenge pki-validation'
carry_challenge() {
  src="$LIVE_DIR/.well-known" dst="$1/.well-known"
  [ ! -L "$src" ] && [ ! -L "$dst" ] || die "unsafe validation directory"
  mkdir -p "$src" "$dst"
  rm -rf "$dst/$2"
  [ -e "$src/$2" ] || [ -L "$src/$2" ] || return 0
  cp -a "$src/$2" "$dst/"
}

# Run a non-critical operation with errexit intact inside its own shell.
warn_on_failure() {
  warning="$1"
  shift
  set +e
  (set -e; "$@") 2>/dev/null
  if [ "$?" != 0 ]; then echo "atomic web release: warning: $warning" >&2; fi
  set -e
}

# Identity survives rename/exchange even if the new revision file is damaged.
identity() {
  [ -d "$1" ] && [ ! -L "$1" ] || die "expected a physical directory"
  stat -c '%d:%i' "$1"
}

checkpoint() {
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ] && [ "${KUBUS_TEST_STOP:-}" = "$1" ]; then
    # Simulate loss of the process without running any signal/exit handler.
    trap - EXIT
    exit 97
  fi
}

exchange() {
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ] && [ "${KUBUS_TEST_RENAME_ONLY:-}" = 1 ]; then return 1; fi
  # The operation itself is the capability probe (tool, kernel and mount).
  if mv --help 2>&1 | grep -q -- '--exchange'; then
    if mv -T --exchange "$1" "$2"; then return 0; fi
  fi
  command -v uname >/dev/null && [ "$(uname -s)" = Linux ] && command -v python3 >/dev/null || return 1
  python3 - "$1" "$2" <<'PY'
import ctypes, os, sys
rename = getattr(ctypes.CDLL(None), "renameat2", None)
if rename is None:
    sys.exit(1)
# AT_FDCWD, RENAME_EXCHANGE. Failure leaves both names untouched.
sys.exit(0 if rename(-100, os.fsencode(sys.argv[1]), -100, os.fsencode(sys.argv[2]), 2) == 0 else 1)
PY
}

stage() {
  [ ! -e "$pending" ] || die "another promotion needs recovery"
  verify_prepared_release "$RELEASE_DIR"
  [ "$(stat -c %d "$LIVE_DIR")" = "$(stat -c %d "$RELEASE_ROOT")" ] &&
    [ "$(stat -c %d "$LIVE_DIR")" = "$(stat -c %d "$INCOMING_DIR")" ] &&
    [ "$(stat -c %d "$LIVE_DIR")" = "$(stat -c %d "$(dirname "$LIVE_DIR")")" ] ||
    die "promotion requires one filesystem"
  if [ -f "$LIVE_DIR/kubus-web-revision.txt" ] &&
      [ "$(cat "$LIVE_DIR/kubus-web-revision.txt")" = "$SOURCE_SHA" ]; then
    [ "$attempt" != manual ] || die "revision is already live"
    verify_live_copy
    identity "$LIVE_DIR" > "$INCOMING_DIR/unchanged"
    return
  fi
  [ ! -e "$rollback_dir" ] && [ ! -L "$rollback_dir" ] &&
    [ ! -e "$next_dir" ] && [ ! -L "$next_dir" ] ||
    die "rollback or candidate directory already exists; refusing overwrite"
  if [ -f "$LIVE_DIR/kubus-web-revision.txt" ] || [ -f "$LIVE_DIR/SHA256SUMS" ]; then
    (
      SOURCE_SHA="$(cat "$LIVE_DIR/kubus-web-revision.txt")"
      printf '%s' "$SOURCE_SHA" | grep -Eq '^[0-9a-f]{40}$' || die "invalid predecessor revision"
      case "$DEPLOYMENT_ENVIRONMENT" in
        production) verify_artifact_release "$LIVE_DIR" ;;
        development) verify_prepared_release "$LIVE_DIR" ;;
      esac
    )
  fi
  inventory "$LIVE_DIR" > "$INCOMING_DIR/predecessor.files"
  candidate_dir="$INCOMING_DIR/staged"
  rm -rf "$candidate_dir"
  cp -a "$RELEASE_DIR" "$candidate_dir"
  retain_previous_assets
  find "$candidate_dir" -type d -exec chmod 755 {} +
  find "$candidate_dir" -type f -exec chmod 644 {} +
  verify_prepared_release "$candidate_dir"
  before="$(identity "$LIVE_DIR")"
  after="$(identity "$candidate_dir")"
  printf '%s %s %s\n' "$attempt" "$before" "$after" > "$INCOMING_DIR/stage"
  checkpoint staged
}

verify_live_copy() {
  cmp -s "$RELEASE_DIR/SHA256SUMS" "$LIVE_DIR/SHA256SUMS" || die "live manifest differs"
  verify_prepared_release "$LIVE_DIR"
}

check_unchanged() {
  [ ! -e "$pending" ] && [ "$(identity "$LIVE_DIR")" = "$(cat "$1")" ] || die "live deployment changed"
}

arm_watchdog() {
  # Arm an independent lease before moving anything. The runner may disappear
  # completely during a switch or smoke test. Never inherit the deployment lock.
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" != 1 ] || [ -n "${KUBUS_TEST_LEASE:-}" ]; then
    mkdir -p "$RELEASE_ROOT/host-scripts"
    helper="$RELEASE_ROOT/host-scripts/$SOURCE_SHA.sh"
    [ ! -L "$helper" ] || die "unsafe release helper"
    if [ -e "$helper" ]; then
      [ -f "$helper" ] && cmp -s "$0" "$helper" || die "existing release helper differs"
    else
      cp "$0" "$INCOMING_DIR/helper.tmp"
      chmod 700 "$INCOMING_DIR/helper.tmp"
      stat -c '%d:%i' "$INCOMING_DIR/helper.tmp" > "$INCOMING_DIR/helper.id"
      mv "$INCOMING_DIR/helper.tmp" "$helper"
    fi
    checkpoint helper
    nohup sh "$helper" watch "$attempt" 9>&- </dev/null > "$journal.watch" 2>&1 &
    watcher=$!
    sleep 1
    kill -0 "$watcher" || die "unable to arm promotion watchdog"
  fi
}

record_pending() {
  printf '%s %s\n' "$SOURCE_SHA" "$attempt" > "$pending.new"
  mv "$pending.new" "$pending"
}

read_pair() {
  read -r owner before after < "$1" || die "missing deployment journal"
  [ -n "$owner" ] && [ -n "$before" ] && [ -n "$after" ] && [ "$before" != "$after" ] || die "invalid deployment journal"
}

check_pair() {
  [ "$(identity "$1")" = "$before" ] && [ "$(identity "$2")" = "$after" ] ||
    die "deployment directory identity changed"
}

promote() {
  [ ! -e "$pending" ] || die "another promotion needs recovery"
  if [ "$attempt" = manual ]; then stage; fi
  if [ -f "$INCOMING_DIR/unchanged" ]; then
    check_unchanged "$INCOMING_DIR/unchanged"
    verify_live_copy
    mv "$INCOMING_DIR/unchanged" "$INCOMING_DIR/verified"
    echo "Verified release already live, no switch required"
    return
  fi
  staged="$INCOMING_DIR/staged"
  read_pair "$INCOMING_DIR/stage"
  [ "$owner" = "$attempt" ] || die "stale staged promotion"
  check_pair "$LIVE_DIR" "$staged"
  [ ! -e "$rollback_dir" ] && [ ! -e "$next_dir" ] || die "unexpected promotion state"
  cmp -s "$RELEASE_DIR/SHA256SUMS" "$staged/SHA256SUMS" || die "staged manifest changed"
  verify_prepared_release "$staged"
  arm_watchdog
  trap 'rm -rf "$staged"; rm -f "$INCOMING_DIR/stage" "$INCOMING_DIR/predecessor.files" "$inventory_file.switch"' EXIT
  inventory "$LIVE_DIR" > "$inventory_file.switch"
  cmp -s "$INCOMING_DIR/predecessor.files" "$inventory_file.switch" ||
    die "live inventory changed during staging, site untouched, run again"
  for name in $challenges; do carry_challenge "$staged" "$name"; done
  check_pair "$LIVE_DIR" "$staged"
  rm -f "$inventory_file.switch"
  mv "$INCOMING_DIR/predecessor.files" "$inventory_file"
  mv "$INCOMING_DIR/stage" "$journal"
  record_pending
  trap 'exit 1' HUP INT TERM
  trap 'exec 9>&-; sh "$0" recover "$attempt"' EXIT
  touch "$INCOMING_DIR/switch-started"
  mv "$INCOMING_DIR/staged" "$next_dir"
  checkpoint recorded
  if exchange "$LIVE_DIR" "$next_dir"; then
    checkpoint exchanged
    mv "$next_dir" "$rollback_dir"
  else
    [ "$(identity "$LIVE_DIR")" = "$before" ] || die "exchange outcome uncertain"
    # The fallback gap contains only the two renames. No journal I/O here.
    mv "$LIVE_DIR" "$rollback_dir"
    checkpoint moved_old
    mv "$next_dir" "$LIVE_DIR"
  fi
  checkpoint switched
  verify_prepared_release "$LIVE_DIR"
  checkpoint verified
  trap - EXIT HUP INT TERM
}

owns_pending() {
  [ -f "$pending" ] || return 1
  read -r revision owner < "$pending" || return 1
  [ "$SOURCE_SHA" = "$revision" ] && [ "$owner" = "$attempt" ] || return 1
  read_pair "$journal"
  [ "$owner" = "$attempt" ]
}

lease_active() {
  last="$(stat -c %Y "$pending")" || return 1
  now="$(date +%s)" || return 1
  [ "$((now - last))" -lt "$lease" ]
}

check_rollback() {
  read_pair "$journal"
  check_pair "$rollback_dir" "$LIVE_DIR"
  [ "$(cat "$LIVE_DIR/kubus-web-revision.txt")" = "$SOURCE_SHA" ] || die "refusing stale rollback"
  verify_previous "$rollback_dir"
}

manual_rollback() {
  [ ! -e "$pending" ] || die "deployment still pending"
  check_rollback
  arm_watchdog
  printf '%s %s %s\n' "$attempt" "$before" "$after" > "$journal.new"
  mv "$journal.new" "$journal"
  checkpoint manual_rollback_before_pending
  record_pending
  recover
}

recover() {
  if ! owns_pending; then
    [ "$mode" = recover ] || die "no matching pending deployment"
    if [ "$attempt" = manual ]; then
      live_revision="$(cat "$LIVE_DIR/kubus-web-revision.txt" 2>/dev/null || echo unavailable)"
      if [ -e "$pending" ]; then
        printf 'No switch matched this manual attempt; a pending record remains.\n'
      else
        printf 'No interrupted switch found, nothing was moved. Live revision: %s\n' "$live_revision"
      fi
    fi
    return 0
  fi
  current=missing
  if [ -e "$LIVE_DIR" ]; then current="$(identity "$LIVE_DIR")"; fi
  failed_dir="$(next_failed_path)"
  if [ "$current" != "$before" ]; then
    [ "$current" = missing ] || [ "$current" = "$after" ] || die "refusing stale rollback"
    prior="$rollback_dir"
    if [ ! -e "$prior" ]; then prior="$next_dir"; fi
    [ "$(identity "$prior")" = "$before" ] || die "predecessor changed"
    if [ "$current" = missing ]; then
      mv "$prior" "$LIVE_DIR"
    else
      for name in $challenges; do
        warn_on_failure "could not restore $name" carry_challenge "$prior" "$name"
      done
      checkpoint challenges
      if exchange "$LIVE_DIR" "$prior"; then
        checkpoint exchanged_back
      else
        [ "$(identity "$LIVE_DIR")" = "$after" ] || die "rollback exchange outcome uncertain"
        mv "$LIVE_DIR" "$failed_dir"
        checkpoint removed_new
        if ! mv "$prior" "$LIVE_DIR"; then
          mv "$failed_dir" "$LIVE_DIR"
          die "restore failed"
        fi
      fi
    fi
    checkpoint restored
  fi
  for leftover in "$rollback_dir" "$next_dir"; do
    if [ -e "$leftover" ]; then
      [ "$(identity "$leftover")" = "$after" ] || die "unexpected recovery directory"
      mv "$leftover" "$failed_dir"
    fi
  done
  rm -f "$pending"
  warn_on_failure "restored predecessor inventory changed or unavailable" verify_previous "$LIVE_DIR"
}

prune_web_tools() {
  [ -d "$RELEASE_ROOT/tools" ] || return 0
  [ ! -L "$RELEASE_ROOT/tools" ] || die "unsafe tools parent"
  for directory in "$RELEASE_ROOT"/tools/*; do
    [ -d "$directory" ] && [ ! -L "$directory" ] || continue
    revision="${directory##*/}"
    [ "${#revision}" = 40 ] || continue
    case "$revision" in *[!0-9a-f]*) continue ;; esac
    tools_version_matches "$directory" "$revision" || continue
    [ "$revision" != "$SOURCE_SHA" ] && [ "$revision" != "$previous" ] || continue
    [ ! -e "$RELEASE_ROOT/host-scripts/$revision.sh" ] &&
      [ ! -d "$RELEASE_ROOT/rollback-$revision" ] || continue
    for incoming in "$RELEASE_ROOT/incoming-$revision" "$RELEASE_ROOT/incoming-$revision-"*; do
      if [ -d "$incoming" ]; then continue 2; fi
    done
    [ -f "$directory/busybox" ] && [ ! -L "$directory/busybox" ] &&
      [ -f "$directory/atomic_web_release.sh" ] && [ ! -L "$directory/atomic_web_release.sh" ] || continue
    (
      exec 7<"$directory/busybox"
      flock -n 7 || exit 0
      rm -rf -- "$directory"
    )
  done
}

prune_releases() {
  previous=''
  if [ -f "$rollback_dir/kubus-web-revision.txt" ]; then
    previous="$(cat "$rollback_dir/kubus-web-revision.txt")"
    printf '%s' "$previous" | grep -Eq '^[0-9a-f]{40}$' || die "invalid previous revision"
  fi
  # Filter complete basenames before sorting. Only reconstruct absolute
  # children of the selected physical parent, even when cwd is RELEASE_ROOT.
  for category in releases rollback failed; do
    parent="$RELEASE_ROOT"
    prefix="$category-"
    suffix=''
    case "$category" in
      releases) parent="$RELEASE_ROOT/releases"; prefix='' ;;
      failed) suffix='(\.retry-[0-9]+)?' ;;
    esac
    [ ! -L "$parent" ] || die "unsafe history directory"
    list="$INCOMING_DIR/history"
    find "$parent" -mindepth 1 -maxdepth 1 -regextype posix-extended -type d \
      -regex ".*/$prefix[0-9a-f]{40}$suffix" -printf '%T@ %f\n' > "$list"
    sort -rn "$list" > "$list.sorted"
    kept=0
    if [ "$category" != failed ] && [ -n "$previous" ] && [ -d "$parent/$prefix$previous" ]; then kept=1; fi
    while read -r stamp name; do
      path="$parent/$name"
      if [ "$category" != failed ]; then
        [ "$path" != "$parent/$prefix$SOURCE_SHA" ] && [ "$path" != "$parent/$prefix$previous" ] || continue
      fi
      kept=$((kept + 1))
      [ "$kept" -gt "$RETAIN_RELEASE_COUNT" ] || continue
      [ "${path%/*}" = "$parent" ] && [ -d "$path" ] && [ ! -L "$path" ] || die "unsafe history path"
      rm -rf -- "$path"
      case "$category" in
        releases) rm -f "$RELEASE_ROOT/host-policy/$name" ;;
        rollback|failed)
          rev="${name#*-}"
          rev="${rev%%.*}"
          [ "$rev" != "$SOURCE_SHA" ] && [ ! -d "$RELEASE_ROOT/rollback-$rev" ] || continue
          for snapshot in "$RELEASE_ROOT/failed-$rev" "$RELEASE_ROOT/failed-$rev.retry-"*; do
            if [ -d "$snapshot" ]; then continue 2; fi
          done
          retired="$RELEASE_ROOT/promotion-$rev"
          rm -f "$retired" "$retired.files" "$retired.watch" "$retired.files.check" "$retired.files.tmp" ;;
      esac
    done < "$list.sorted"
    rm -f "$list" "$list.sorted"
  done
  # Sweep old or failed attempts too, including helpers orphaned before this
  # policy existed. Leave operator files and links outside the managed set.
  for helper in "$RELEASE_ROOT"/host-scripts/*.sh; do
    [ -f "$helper" ] && [ ! -L "$helper" ] || continue
    revision="${helper##*/}"
    revision="${revision%.sh}"
    printf '%s' "$revision" | grep -Eq '^[0-9a-f]{40}$' || continue
    [ "$revision" != "$SOURCE_SHA" ] && [ "$revision" != "$previous" ] || continue
    [ ! -d "$RELEASE_ROOT/rollback-$revision" ] || continue
    rm -f -- "$helper"
  done
  prune_web_tools
}

finalize() {
  if [ -f "$INCOMING_DIR/verified" ]; then
    verify_prepared_release "$RELEASE_DIR"
    check_unchanged "$INCOMING_DIR/verified"
    verify_live_copy
    warn_on_failure "kept rollback is unusable" check_rollback
    return
  fi
  owns_pending && lease_active || die "no matching unexpired deployment"
  touch -c "$pending"
  check_pair "$rollback_dir" "$LIVE_DIR"
  verify_prepared_release "$RELEASE_DIR"
  verify_live_copy
  verify_previous "$rollback_dir"
  lease_active || die "deployment expired during verification"
  rm -f "$pending"
  warn_on_failure "history pruning incomplete" prune_releases
}

# These receipts describe the original objects before their same-filesystem
# renames. A retry that reused an immutable release has no receipt for it.
created_here() {
  [ -f "$INCOMING_DIR/$1.id" ] && [ -e "$2" ] && [ ! -L "$2" ] &&
    [ "$(stat -c '%d:%i' "$2")" = "$(cat "$INCOMING_DIR/$1.id")" ]
}

discard_upload() {
  [ "$attempt" != manual ] || die "cleanup requires a run attempt"
  [ -d "$INCOMING_DIR" ] || return 0
  discard_shared
  rm -rf "$INCOMING_DIR"
}

discard_shared() {
  if [ -e "$pending" ]; then
    read -r revision owner < "$pending"
    [ "$revision" != "$SOURCE_SHA" ] || return 0
  fi
  if [ -f "$LIVE_DIR/kubus-web-revision.txt" ]; then
    live="$(cat "$LIVE_DIR/kubus-web-revision.txt")"
    printf '%s' "$live" | grep -Eq '^[0-9a-f]{40}$' || die "invalid live revision"
    [ "$live" != "$SOURCE_SHA" ] || return 0
    previous="$RELEASE_ROOT/rollback-$live/kubus-web-revision.txt"
    if [ -f "$previous" ]; then
      prior="$(cat "$previous")"
      printf '%s' "$prior" | grep -Eq '^[0-9a-f]{40}$' || die "invalid previous revision"
      [ "$prior" != "$SOURCE_SHA" ] || return 0
    elif [ -f "$RELEASE_ROOT/rollback-$live/SHA256SUMS" ]; then
      die "missing previous revision"
    fi
  elif [ -f "$LIVE_DIR/SHA256SUMS" ]; then
    die "missing live revision"
  fi

  # Keep rollback evidence and any shared objects a same-SHA retry may use.
  for other in "$RELEASE_ROOT/incoming-$SOURCE_SHA-"*; do
    if [ "$other" != "$INCOMING_DIR" ] && [ -d "$other" ]; then return 0; fi
  done
  if [ ! -e "$INCOMING_DIR/switch-started" ] && [ ! -e "$rollback_dir" ]; then
    for parent in releases host-policy host-scripts; do
      [ ! -L "$RELEASE_ROOT/$parent" ] || die "unsafe cleanup directory"
    done
    helper="$RELEASE_ROOT/host-scripts/$SOURCE_SHA.sh"
    policy="$RELEASE_ROOT/host-policy/$SOURCE_SHA"
    if created_here helper "$helper"; then rm -f "$helper"; fi
    if created_here release "$RELEASE_DIR"; then
      mv "$RELEASE_DIR" "$INCOMING_DIR/payload"
      if created_here policy "$policy"; then rm -f "$policy"; fi
    fi
  fi
}

# Serialize against a delayed SSH process or watchdog, including after SIGKILL.
lock_promotion() {
  if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ] && ! command -v flock >/dev/null; then return; fi
  case "$mode" in
    recover|watch) exec 9<"$RELEASE_ROOT/promotion.lock" ;;
    *) exec 9>>"$RELEASE_ROOT/promotion.lock" ;;
  esac
  flock -n 9 && return 0
  start="$(date +%s)" || return 1
  deadline=$((start + 120))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    sleep 1 || return 1
    flock -n 9 && return 0
  done
  return 1
}

# The action sources this same, checksum-verified helper for inline SSH steps.
if [ "${web_tools_only:-}" = 1 ]; then
  web_tools_path
  return 0
fi
if [ "${1:-}" = install-tools ]; then
  install_web_tools "${2:?missing tools attempt}"
  exit 0
fi

mode="${1:-}"
: "${DEPLOYMENT_ENVIRONMENT:?DEPLOYMENT_ENVIRONMENT is required}"
: "${SOURCE_SHA:?SOURCE_SHA is required}"
: "${LIVE_DIR:?LIVE_DIR is required}"
: "${RELEASE_ROOT:?RELEASE_ROOT is required}"
: "${INCOMING_DIR:?INCOMING_DIR is required}"
: "${RELEASE_DIR:?RELEASE_DIR is required}"
: "${RETAIN_RELEASE_COUNT:=5}"
attempt="${2:-manual}"
if [ -n "${CLEANUP_ATTEMPT:-}" ]; then
  mode=discard
  attempt="$CLEANUP_ATTEMPT"
fi
case "$attempt" in manual) ;; *) printf '%s' "$attempt" | grep -Eq '^[0-9]+-[0-9]+$' || die "invalid deployment attempt" ;; esac
pending="$RELEASE_ROOT/promotion.pending"
journal="$RELEASE_ROOT/promotion-$SOURCE_SHA"
inventory_file="$journal.files"
rollback_dir="$RELEASE_ROOT/rollback-$SOURCE_SHA"
next_dir="$LIVE_DIR.next-$SOURCE_SHA"

validate_contract
web_tools_path

lease=1200
if [ "${KUBUS_DEPLOY_TEST_MODE:-}" = 1 ]; then lease="${KUBUS_TEST_LEASE:-1200}"; fi
if [ "$mode" = watch ]; then
  # Only the matching runner touches the pending file. Check its host time
  # under the same lock as renewal and keep that lock through recovery.
  while :; do
    sleep 5
    lock_promotion || { exec 9>&-; continue; }
    owns_pending || exit 0
    if ! lease_active; then
      recover
      exit 0
    fi
    exec 9>&-
  done
fi
lock_promotion
case "$mode" in
  discard) discard_upload ;;
  prepare) prepare ;;
  stage) stage ;;
  promote) promote ;;
  heartbeat)
    if [ -f "$INCOMING_DIR/verified" ]; then check_unchanged "$INCOMING_DIR/verified"; exit; fi
    owns_pending && lease_active || {
      echo "atomic web release: no matching pending deployment" >&2
      exit 42
    }
    touch -c "$pending" ;;
  rollback) if [ "$attempt" = manual ]; then manual_rollback; else recover; fi ;;
  recover) recover ;;
  finalize) finalize ;;
  *) die "usage: atomic_web_release.sh <prepare|stage|promote|heartbeat|recover|rollback|finalize> [run-attempt]" ;;
esac

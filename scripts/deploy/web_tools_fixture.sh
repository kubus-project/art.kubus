#!/usr/bin/env sh
# Sourced by the host fixtures. Keep PATH bare between invocations so that
# recovery, discard over stdin and later manual rollback must rediscover tools.
if [ "${KUBUS_TEST_BUSYBOX+x}" != x ]; then return 0; fi
if [ ! -f "$KUBUS_TEST_BUSYBOX" ] || [ ! -x "$KUBUS_TEST_BUSYBOX" ]; then
  echo 'KUBUS_TEST_BUSYBOX must name an executable static Linux BusyBox' >&2
  exit 1
fi
fixture_root="${RELEASE_ROOT%/releases-root}"
host_bin="$fixture_root/host-bin"
mkdir -p "$host_bin" "$RELEASE_ROOT/tools"
for cmd in grep sed cut tr sha256sum tar cp mv find chmod sort sleep date touch mkdir rm ls cat dirname sh readlink \
    bash gzip ln rmdir head tail wc xargs mktemp uname; do
  ln -s "$(command -v "$cmd")" "$host_bin/$cmd"
done
fixture_sha="$(sha256sum "$KUBUS_TEST_BUSYBOX" | cut -d ' ' -f1)"
# Pin a disposable copy. The real helper has no environment override for its pin.
sed "s/^busybox_sha256=.*/busybox_sha256=$fixture_sha/" "$script" > "$fixture_root/atomic_web_release.sh"
script="$fixture_root/atomic_web_release.sh"
export WEB_HELPER_SHA256="$(sha256sum "$script" | cut -d ' ' -f1)"
export PATH="$host_bin"
for cmd in stat cmp flock nohup; do
  if command -v "$cmd" >/dev/null; then echo "host still has $cmd" >&2; exit 1; fi
done

stage_fixture_tools() {
  upload="$RELEASE_ROOT/tools/.upload-$SOURCE_SHA-$1"
  mkdir "$upload"
  cp "$KUBUS_TEST_BUSYBOX" "$upload/busybox"
  cp "$script" "$upload/atomic_web_release.sh"
}

install_fixture_tools() (
  export SOURCE_SHA="$1"
  stage_fixture_tools 10-1
  sh "$upload/atomic_web_release.sh" install-tools 10-1
)

# Only the fixture's own inode assertions use this unexported function.
# Every production sh process starts with the restricted host PATH.
stat() { "$RELEASE_ROOT/tools/$SOURCE_SHA/bin/stat" "$@"; }
install_fixture_tools 0123456789abcdef0123456789abcdef01234567
install_fixture_tools 89abcdef0123456789abcdef0123456789abcdef

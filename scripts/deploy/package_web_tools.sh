#!/usr/bin/env bash
# Runner only. Resolve the linux/amd64 manifest of docker.io/library/busybox:1.37.0-musl
# once, review it and record its digest here. Pin /bin/busybox separately in
# atomic_web_release.sh so retained helpers can verify it without runner state.
set -euo pipefail
manifest=47e8a8e752c64dd4f9135800f970f5a666ad53e2d3fea8e2fba8eea4ebe6fb1a
helper=scripts/deploy/atomic_web_release.sh
binary="$(sed -n 's/^busybox_sha256=//p' "$helper")"
if [[ ! $manifest =~ ^[0-9a-f]{64}$ || ! $binary =~ ^[0-9a-f]{64}$ ]]; then
  echo 'Missing reviewed BusyBox linux/amd64 manifest or binary SHA-256 pin' >&2
  exit 1
fi

mkdir web-tools
image="docker.io/library/busybox@sha256:$manifest"
container="$(docker create --platform linux/amd64 "$image" /bin/true)"
trap 'docker rm "$container" >/dev/null' EXIT
docker cp "$container:/bin/busybox" web-tools/busybox
printf '%s  web-tools/busybox\n' "$binary" | sha256sum -c -
export LC_ALL=C
readelf -hW web-tools/busybox | grep -q 'Machine:.*X86-64'
headers="$(readelf -lW web-tools/busybox)"
dynamic="$(readelf -dW web-tools/busybox)"
[[ $headers != *INTERP* && $dynamic != *NEEDED* ]] || {
  echo 'Expected a static BusyBox executable' >&2
  exit 1
}
cp "$helper" web-tools/
printf 'helper_sha256=%s\n' "$(sha256sum "$helper" | cut -d ' ' -f 1)" >> "$GITHUB_OUTPUT"

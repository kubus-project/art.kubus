#!/usr/bin/env bash
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
source "$scripts/with_web_heartbeat.sh"
root="$(mktemp -d /tmp/kubus-netcup-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
export root
if [[ -v KUBUS_TEST_BUSYBOX ]]; then
  export KUBUS_DEPLOY_TEST_MODE=1 RELEASE_ROOT="$root/releases-root"
  export SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
  script="$scripts/atomic_web_release.sh"
  source "$scripts/web_tools_fixture.sh"
  web_tools_only=1 source "$script"
fi
echo 'echo checked >> "$root/result"' > "$root/pass"
echo 'exit 37' > "$root/fail"

(
  calls=0
  heartbeat() {
    calls=$((calls + 1))
    case $calls in 1|3) return 255 ;; esac
  }
  run_web_checks 60 "$root/pass"
  test "$calls" = 4
  test "$(cat "$root/result")" = checked
  heartbeat() { return 255; }
  run_web_checks 60 "$root/pass"
  if run_web_checks 60 "$root/fail"; then exit 1; else test "$?" = 37; fi
  calls=0
  heartbeat() { calls=$((calls + 1)); return 42; }
  if run_web_checks 60 "$root/pass"; then exit 1; else test "$?" = 42; fi
  test "$calls" = 1
  test "$(wc -l < "$root/result")" = 2
)

cat > "$root/check" <<'CHECK'
echo "$$" > "$root/parent"
sleep 30 &
echo "$!" > "$root/child"
wait
CHECK
(
  source "$scripts/with_web_heartbeat.sh"
  # Cancel while renewal is in flight. A foreground transport can hold
  # Bash's TERM trap until after the runner has killed the wrapper.
  send_heartbeat() {
    if [[ -s "$root/child" ]]; then
      echo "$BASHPID" > "$root/transport"
      sleep 12
    fi
    return 0
  }
  trap 'exit 1' HUP INT TERM
  trap stop_web_check EXIT
  run_web_checks 1 "$root/check"
) &
wrapper=$!
for _ in {1..100}; do [[ ! -s "$root/transport" ]] || break; sleep .1; done
child="$(cat "$root/child")"
parent="$(cat "$root/parent")"
started=$SECONDS
kill -TERM "$wrapper"
if wait "$wrapper"; then exit 1; fi
for pid in "$child" "$parent" "$(cat "$root/transport")"; do
  # A killed orphan stays visible until init has reaped it.
  for _ in {1..20}; do kill -0 "$pid" 2>/dev/null || break; sleep .1; done
  if kill -0 "$pid" 2>/dev/null; then
    echo "process $pid survived cancellation" >&2
    kill "$pid" || true
    exit 1
  fi
done
if (( SECONDS - started >= 8 )); then echo 'cancellation blocked on heartbeat'; exit 1; fi
echo 'Heartbeat retry, refusal, check status and group cancellation passed.'

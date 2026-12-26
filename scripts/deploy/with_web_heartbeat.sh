#!/usr/bin/env bash
set -euo pipefail

# Only the host's explicit ownership refusal is fatal. Three bounded SSH
# calls and two pauses take at most 94 seconds of the 20-minute lease.
renew_web_lease() {
  local try status
  for try in 1 2 3; do
    heartbeat && return 0
    status=$?
    if (( status == 42 )); then return 42; fi
    echo "Web heartbeat missed (attempt $try of 3)" >&2
    if (( try < 3 )); then sleep 2; fi
  done
  return 0
}

stop_group() {
  local pid=$1 tick
  [[ -n $pid ]] || return 0
  kill -TERM -- "-$pid" 2>/dev/null || true
  for tick in {1..20}; do
    kill -0 -- "-$pid" 2>/dev/null || break
    sleep .1
  done
  kill -KILL -- "-$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

stop_web_check() {
  stop_group "${check_pid:-}"
  check_pid=''
  stop_group "${renewal_pid:-}"
  renewal_pid=''
}

# Keep renewal in the foreground runner. Killing this step cannot leave a
# detached loop on either side refreshing the pending file indefinitely.
run_web_checks() {
  local interval="$1" check next
  shift
  renew_web_lease || return $?
  for check in "$@"; do
    # Bash job control gives this check its own process group, led by $!.
    set -m
    bash "$check" &
    check_pid=$!
    set +m
    next=$((SECONDS + interval))
    while kill -0 "$check_pid" 2>/dev/null; do
      sleep 1
      if (( SECONDS >= next )); then
        renew_web_lease || { stop_web_check; return 42; }
        next=$((SECONDS + interval))
      fi
    done
    local status=0
    wait "$check_pid" || status=$?
    stop_web_check
    if (( status != 0 )); then return "$status"; fi
    renew_web_lease || return $?
  done
}

heartbeat() {
  # A signal interrupts the wait builtin immediately. A foreground SSH
  # command would delay the EXIT trap until after the runner's kill deadline.
  local status=0
  set -m
  send_heartbeat &
  renewal_pid=$!
  set +m
  wait "$renewal_pid" || status=$?
  renewal_pid=''
  return "$status"
}

send_heartbeat() {
  # Only heartbeat's ssh needs the agent. Smoke and npm never inherit it.
  # shellcheck disable=SC1091
  source "$SMOKE_EGRESS_STATE_DIR/agent.env" >/dev/null
  exec timeout -k 5s 25s ssh -n -o BatchMode=yes -o ConnectTimeout=10 \
    -o StrictHostKeyChecking=yes -o GlobalKnownHostsFile=/dev/null \
    -o UserKnownHostsFile="$SMOKE_EGRESS_STATE_DIR/known_hosts" \
    -p "$SFTP_PORT" "$SFTP_USERNAME@$SFTP_SERVER" \
    "DEPLOYMENT_ENVIRONMENT=$DEPLOYMENT_ENVIRONMENT SOURCE_SHA=$SOURCE_SHA LIVE_DIR=$LIVE_DIR RELEASE_ROOT=$RELEASE_ROOT INCOMING_DIR=$RELEASE_ROOT/incoming-$SOURCE_SHA-$DEPLOY_ATTEMPT RELEASE_DIR=$RELEASE_ROOT/releases/$SOURCE_SHA sh $RELEASE_ROOT/incoming-$SOURCE_SHA-$DEPLOY_ATTEMPT/atomic_web_release.sh heartbeat $DEPLOY_ATTEMPT"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  [[ $SOURCE_SHA =~ ^[0-9a-f]{40}$ && $DEPLOY_ATTEMPT =~ ^[0-9]+-[0-9]+$ ]]
  case "$DEPLOYMENT_ENVIRONMENT:$LIVE_DIR:$RELEASE_ROOT" in
    production:/app.kubus.site/httpdocs:/deploy/app.kubus.site|development:/dev.kubus.site/httpdocs:/deploy/dev.kubus.site) ;;
    *) exit 1 ;;
  esac
  scripts="$(cd "$(dirname "$0")" && pwd)"
  export SMOKE_EGRESS_STATE_DIR="$RUNNER_TEMP/web-heartbeat"
  cleanup() {
    trap '' HUP INT TERM
    stop_web_check
    bash "$scripts/close_smoke_ssh_egress.sh"
  }
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM
  [[ -s "$SMOKE_EGRESS_STATE_DIR/agent.env" && -s "$SMOKE_EGRESS_STATE_DIR/known_hosts" ]]
  run_web_checks 60 "$@"
fi

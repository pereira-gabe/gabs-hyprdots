#!/usr/bin/env bash
# Lid switch handler.
#
# This machine uses an NVIDIA-only (GP107M) display setup where S3/deep
# suspend can deadlock on resume, so the lid does NOT suspend.
# On close we just lock the session.
#
# Usage: lid.sh close|open|lock
set -euo pipefail

action="${1:-close}"

lock_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-lid.lock"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
log_file="$state_dir/lid.log"

mkdir -p "$state_dir"

log() {
	printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$log_file"
}

notify() {
	if command -v notify-send >/dev/null 2>&1; then
		notify-send -u critical -a "Lid" "$@"
	fi
}

lock_running() {
	pgrep -x hyprlock >/dev/null 2>&1
}

start_lock() {
	if lock_running; then
		return 0
	fi

	if ! command -v hyprlock >/dev/null 2>&1; then
		log "ERROR: hyprlock is not installed"
		notify "hyprlock is not installed; cannot lock the session."
		return 1
	fi

	log "starting hyprlock"
	hyprlock --immediate-render >/dev/null 2>&1 &

	# Wait briefly so we know the lock actually started.
	for _ in $(seq 1 20); do
		if lock_running; then
			return 0
		fi
		sleep 0.1
	done

	log "ERROR: hyprlock failed to start"
	notify "hyprlock failed to start; the session is NOT locked."
	return 1
}

# Serialize runs: a single switch press can emit duplicate events.
exec 9>"$lock_file"
if ! flock -w 3 9; then
	log "another lid.sh run is in progress; skipping '$action'"
	exit 0
fi

case "$action" in
close)
	log "lid closed"
	start_lock || true
	;;
open)
	log "lid opened"
	# Intentionally no-op: do not restart hyprlock (avoids a second password prompt).
	;;
lock)
	start_lock || exit 1
	;;
*)
	echo "usage: $0 {close|open|lock}" >&2
	exit 2
	;;
esac

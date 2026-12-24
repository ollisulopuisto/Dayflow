#!/bin/bash
# Start a built Dayflow.app and stop unless it really runs: the process stays up,
# a window is on screen, and Sparkle has started (when the build has a feed).
#
# Unit tests cannot see this. They run a Debug build, where updates are off.
set -euo pipefail

APP="$1"
SECONDS_UP="${LAUNCH_CHECK_SECONDS:-25}"
LOG="$(mktemp -d)/launch.log"
HERE="$(cd "$(dirname "$0")" && pwd)"
STARTED="$(mktemp)"

PID=""

# A normal stop makes the app flush what it has printed.
stop_app() {
  [[ -n "$PID" ]] || return 0
  kill "$PID" 2>/dev/null || true
  for _ in $(seq 20); do kill -0 "$PID" 2>/dev/null || break; sleep 0.5; done
  kill -9 "$PID" 2>/dev/null || true
  wait "$PID" 2>/dev/null || true
  PID=""
}
trap stop_app EXIT

fail() {
  echo "::error::$1"
  stop_app
  tail -n 100 "$LOG"
  # Reports are written a moment after the process ends.
  sleep 5
  find "$HOME/Library/Logs/DiagnosticReports" -name 'Dayflow*.ips' -newer "$STARTED" \
    -exec head -c 20000 {} \; 2>/dev/null || true
  exit 1
}

"$APP/Contents/MacOS/Dayflow" -analyticsOptIn NO > "$LOG" 2>&1 &
PID=$!
sleep "$SECONDS_UP"

if ! kill -0 "$PID" 2>/dev/null; then
  STATUS=0
  wait "$PID" || STATUS=$?
  fail "Dayflow quit within $SECONDS_UP seconds of launch (exit status $STATUS)."
fi
echo "Dayflow is still running after $SECONDS_UP seconds."

WINDOWS=$(swift "$HERE/count_windows.swift" "$PID") || fail "Could not count Dayflow's windows."
stop_app

[[ "$WINDOWS" -gt 0 ]] || fail "Dayflow is running but shows no window."
echo "Dayflow shows $WINDOWS window(s)."

if /usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$APP/Contents/Info.plist" >/dev/null 2>&1; then
  grep -qF '[Sparkle] updater.start() OK' "$LOG" || fail "Sparkle did not start."
  echo "Sparkle started."
fi

#!/bin/bash
# Temporary: which of the published builds start, by hand and after a self-update?
set -uo pipefail
ID=teleportlabs.com.Dayflow
APP=/Applications/Dayflow.app
RAW="https://raw.githubusercontent.com/ollisulopuisto/Dayflow/$GITHUB_SHA/tmp-experiment/appcast66.xml"
cd "$RUNNER_TEMP"
sw_vers
for v in 65.4 66.4; do
  curl -sfL -o "$v.dmg" "https://github.com/ollisulopuisto/Dayflow/releases/download/macos-v2.9.9-manual.$v/Dayflow-2.9.9-manual.$v-macos-arm64.dmg" &
done; wait
version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist" 2>&1; }
pids() { pgrep -f "^$APP/Contents/MacOS/Dayflow" | tr '\n' ' '; }
clean() {
  pkill -9 -f "$APP" ; pkill -9 -f Autoupdate; pkill -9 -f Updater.app; sleep 2
  rm -rf "$APP" "$HOME/Library/Caches/$ID" "$HOME/Library/Application Support/Dayflow"
  defaults delete $ID 2>/dev/null; defaults write $ID analyticsOptIn -bool false
}
install() {
  m=$(hdiutil attach -nobrowse -readonly "$1.dmg" | grep -o '/Volumes/.*' | tail -1)
  ditto "$m/Dayflow.app" "$APP"; hdiutil detach -quiet "$m"
}
report() {
  echo "version $(version); pids: $(pids)"
  codesign --verify --deep --strict "$APP" && echo "signature valid"
  [ -n "$(pids)" ] && swift "$GITHUB_WORKSPACE/scripts/ci/count_windows.swift" "$(pids | awk '{print $1}')"
  find "$HOME/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports -name 'Dayflow*' -newer "$RUNNER_TEMP/mark" -print -exec head -c 9000 {} \;
}
logs() {
  log show --last "$1" --style compact --predicate '(process == "Dayflow" OR process == "Autoupdate" OR process == "Updater" OR eventMessage CONTAINS "teleportlabs") AND (eventMessage CONTAINS[c] "sparkle" OR eventMessage CONTAINS[c] "terminat" OR eventMessage CONTAINS[c] "exit" OR eventMessage CONTAINS[c] "denied" OR eventMessage CONTAINS[c] "update" OR messageType >= 16)' | cut -c1-260 | tail -70
}
direct() {
  echo "::group::A: $1 installed by hand"; clean; touch mark; install "$1"
  "$APP/Contents/MacOS/Dayflow" > "direct-$1.log" 2>&1 & p=$!
  sleep 25
  if kill -0 $p 2>/dev/null; then echo "RESULT $1 by hand: running"; report; kill $p; sleep 4; kill -9 $p 2>/dev/null; wait $p; echo "status after stop $?"
  else wait $p; echo "RESULT $1 by hand: QUIT with status $?"; report; logs 1m; fi
  grep -i sparkle "direct-$1.log"; tail -20 "direct-$1.log"; echo "::endgroup::"
}
update() {
  echo "::group::B: 65.4 updates itself ($1)"; clean; touch mark; install 65.4
  [ -n "$2" ] && defaults write $ID SUFeedURL "$2"
  defaults write $ID SULastCheckTime -date "2026-01-01 00:00:00 +0000"
  open "$APP"
  for i in $(seq 60); do sleep 5; [ "$(version)" != 182.65.4 ] && break; done
  echo "after $((i * 5)) s: $(version)"; sleep 40
  if [ -n "$(pids)" ]; then echo "RESULT update to $1: $(version) running"; else echo "RESULT update to $1: $(version) NOT RUNNING"; fi
  report
  if [ -z "$(pids)" ]; then open "$APP"; sleep 20; echo "RESULT reopened after $1: pids $(pids)"; report; fi
  logs 6m; defaults read $ID | grep -i "SU" ; echo "::endgroup::"
}
direct 65.4
direct 66.4
update 66.4 "$RAW"
update 67.1 ""
exit 0

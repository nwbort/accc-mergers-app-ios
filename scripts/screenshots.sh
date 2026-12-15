#!/usr/bin/env bash
# Screenshots each screen of the simulator build against the live mergers.fyi data.
#
#   scripts/screenshots.sh boot              # start an iPhone simulator (CI runs it in the
#                                            # background at the start, so it's warm by the end)
#   scripts/screenshots.sh shots APP OUT     # wait for that boot, install APP, shoot into OUT
set -euo pipefail
BUNDLE=fyi.mergers.app
STATE="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/mergers-simulator"
log() { echo "$(date +%H:%M:%S) $*"; }

boot() {
  mkdir -p "$STATE"
  rm -f "$STATE/ready" "$STATE/failed"
  trap '[ -f "$STATE/ready" ] || touch "$STATE/failed"' EXIT
  # The newest iPhone Pro the runner's newest runtime has.
  local udid
  udid=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in d if "iOS" in r), key=lambda r: [int(x) for x in r.split("iOS-")[-1].split("-")])
for r in reversed(runtimes):
    phones = [x for x in d[r] if x["name"].startswith("iPhone") and "Pro" in x["name"] and "Max" not in x["name"]]
    phones = phones or [x for x in d[r] if x["name"].startswith("iPhone")]
    if phones:
        print(phones[-1]["udid"]); break
')
  echo "$udid" > "$STATE/udid"
  log "booting $udid"
  xcrun simctl boot "$udid" || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  xcrun simctl ui "$udid" appearance light
  log "booted"
  touch "$STATE/ready"
}

shots() {
  local app="$1" out="$2"
  mkdir -p "$out"
  [ -f "$STATE/udid" ] || boot
  log "waiting for the simulator"
  until [ -f "$STATE/ready" ]; do
    [ -f "$STATE/failed" ] && { echo "the simulator didn't boot"; exit 1; }
    sleep 2
  done
  local udid; udid=$(cat "$STATE/udid")
  log "installing"
  xcrun simctl install "$udid" "$app"

  # Wait for the screen to settle rather than a fixed time: a spinner keeps
  # changing, a loaded page doesn't. $2 is the least time to give it first.
  shot() {
    local prev="$out/.prev.png" cur="$out/.cur.png" tries=0
    sleep "$2"
    xcrun simctl io "$udid" screenshot --type=png "$prev" >/dev/null 2>&1
    while :; do
      sleep 1
      xcrun simctl io "$udid" screenshot --type=png "$cur" >/dev/null 2>&1
      # The launch screen holds still too, but it's a flat colour under the
      # status bar (about 77 KB as a PNG); the barest drawn screen, search, is
      # 170 KB. Only a drawn one counts as settled.
      if { cmp -s "$prev" "$cur" && [ "$(stat -f%z "$cur")" -gt 120000 ]; } || [ $((tries += 1)) -ge 25 ]; then break; fi
      mv "$cur" "$prev"
    done
    mv "$cur" "$out/$1.png"; rm -f "$prev"
    log "shot $1 (settled after $((tries + 1)) checks)"
  }
  # Relaunch on each screen: simctl's openurl stops at "Open in mergers.fyi?".
  open_url() { xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" -open "$1" >/dev/null; }

  xcrun simctl launch "$udid" "$BUNDLE" -follow MN-01068,WA-01087,MN-65005 >/dev/null
  log "launched"
  shot 01-dashboard 4
  open_url "mergersfyi://mergers"; shot 02-mergers 2
  open_url "mergersfyi://mergers/MN-01068"; shot 03-merger 2
  open_url "mergersfyi://following"; shot 04-following 2
  open_url "mergersfyi://industries/4110"; shot 05-industry 2
  open_url "mergersfyi://parties/coles"; shot 06-party 2
  open_url "mergersfyi://digest"; shot 07-digest 2
  open_url "mergersfyi://search"; shot 08-search 2
  open_url "mergersfyi://settings"; shot 09-settings 2
  open_url "mergersfyi://mergers/MN-99999"; shot 10-not-on-register 2

  xcrun simctl ui "$udid" appearance dark
  open_url "mergersfyi://dashboard"; shot 11-dashboard-dark 2
  open_url "mergersfyi://mergers/MN-65005"; shot 12-merger-dark 2

  xcrun simctl terminate "$udid" "$BUNDLE" || true
}

case "${1:-}" in
  boot) boot ;;
  shots) shift; shots "$@" ;;
  *) echo "usage: $0 boot | shots APP OUT" >&2; exit 2 ;;
esac

#!/usr/bin/env bash
# Opens the simulator build on a booted-for-the-purpose iPhone simulator and
# screenshots each screen, against the live mergers.fyi data, into $OUT.
#   scripts/screenshots.sh path/to/Mergers.app out-dir
set -euo pipefail
APP="$1"
OUT="$2"
BUNDLE=fyi.mergers.app
mkdir -p "$OUT"

# The newest iPhone Pro the runner's newest runtime has.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in d if "iOS" in r), key=lambda r: [int(x) for x in r.split("iOS-")[-1].split("-")])
for r in reversed(runtimes):
    phones = [x for x in d[r] if x["name"].startswith("iPhone") and "Pro" in x["name"] and "Max" not in x["name"]]
    phones = phones or [x for x in d[r] if x["name"].startswith("iPhone")]
    if phones:
        print(phones[-1]["udid"]); break
')
echo "Simulator: $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl ui "$UDID" appearance light
xcrun simctl install "$UDID" "$APP"

shot() { sleep "${2:-6}"; xcrun simctl io "$UDID" screenshot --type=png "$OUT/$1.png"; echo "shot $1"; }
# Relaunch on each screen: simctl's openurl stops at "Open in mergers.fyi?".
open_url() { xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -open "$1" >/dev/null; }

xcrun simctl launch "$UDID" "$BUNDLE" -follow MN-01068,WA-01087,MN-65005
shot 01-dashboard 20
open_url "mergersfyi://mergers"; shot 02-mergers 8
open_url "mergersfyi://mergers/MN-01068"; shot 03-merger 8
open_url "mergersfyi://following"; shot 04-following 10
open_url "mergersfyi://industries/4110"; shot 05-industry 8
open_url "mergersfyi://parties/coles"; shot 06-party 8
open_url "mergersfyi://digest"; shot 07-digest 8
open_url "mergersfyi://search"; shot 08-search 5
open_url "mergersfyi://settings"; shot 09-settings 5
open_url "mergersfyi://mergers/MN-99999"; shot 10-not-on-register 6

xcrun simctl ui "$UDID" appearance dark
open_url "mergersfyi://dashboard"; shot 11-dashboard-dark 8
open_url "mergersfyi://mergers/MN-65005"; shot 12-merger-dark 8

xcrun simctl terminate "$UDID" "$BUNDLE" || true

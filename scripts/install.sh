#!/usr/bin/env bash
# Builds To Do List on this Mac and installs it into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/bundle.sh
pkill -x JobDone 2>/dev/null || true
while pgrep -x JobDone >/dev/null; do sleep 0.2; done # opening it while the old one quits fails
rm -rf "/Applications/To Do List.app"
ditto "${TMPDIR:-/tmp}/job-done-build/To Do List.app" "/Applications/To Do List.app"

open "/Applications/To Do List.app"
echo "To Do List installed. Click its Dock icon, hover the notch, or press ⌃⌥N."

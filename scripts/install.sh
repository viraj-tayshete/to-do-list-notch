#!/usr/bin/env bash
# Builds Job Done on this Mac and installs it into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/bundle.sh
pkill -x JobDone 2>/dev/null || true
rm -rf "/Applications/Job Done.app"
ditto "${TMPDIR:-/tmp}/job-done-build/Job Done.app" "/Applications/Job Done.app"

open "/Applications/Job Done.app"
echo "Job Done installed. Click its Dock icon, hover the notch, or press ⌃⌥N."

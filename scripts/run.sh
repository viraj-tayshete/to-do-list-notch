#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/bundle.sh
open "${TMPDIR:-/tmp}/job-done-build/To Do List.app"

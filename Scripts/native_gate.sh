#!/usr/bin/env bash
set -euo pipefail

# swift-tui-charts native gate: run the chart gallery's command line, build +
# run the test suite with SwiftPM, then verify the public API baseline. The
# chart library is platform-portable (macOS and Linux; the WASI cross-compile
# runs in CI), so unlike the SwiftUI host gate there is no platform skip.
# Resolves the `swift-tui` dependency from the public 1.0.0-dev branch. Matches
# the org toolchain convention (swiftly-managed Swift). Run by this repo's CI
# and by the coordination repo's gates.

script_source="${BASH_SOURCE[0]}"
if command -v realpath >/dev/null 2>&1; then
  script_path="$(realpath "$script_source")"
else
  script_path="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$script_source")"
fi

# Structural resolution (script lives at Scripts/): the coordination overlay
# materializes this repo WITHOUT .git and nested inside the coordination repo's checkout, so a
# git-toplevel lookup would escape to the wrong root.
repo_root="$(cd "$(dirname "$script_path")/.." && pwd)"

cd "$repo_root"

run_swift() {
  if command -v swiftly >/dev/null 2>&1; then
    swiftly run swift "$@"
  else
    swift "$@"
  fi
}

# The gallery is an executable, so the gate runs it as a user does. Both
# flags parse the command line and exit before a terminal session starts.
run_swift run chart-gallery --list
run_swift run --skip-build chart-gallery --help

run_swift test

Scripts/check_public_api_baseline.sh

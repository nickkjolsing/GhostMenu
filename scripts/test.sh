#!/bin/bash
# Uses Command Line Tools; full Xcode is not required.
set -euo pipefail
cd "$(dirname "$0")/.."
swift run --disable-keychain --disable-netrc MenuBarChecks
python3 -m unittest discover -s tests -v

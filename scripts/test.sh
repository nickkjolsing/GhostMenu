#!/bin/bash
# Uses Command Line Tools; full Xcode is not required.
set -euo pipefail
cd "$(dirname "$0")/.."
# Compiled directly, because GitHub's Macs kill this program when `swift run` builds it.
OUT=build/checks
mkdir -p "$OUT"
swiftc -parse-as-library -emit-library -static -emit-module -module-name MenuBarCore \
    -emit-module-path "$OUT/MenuBarCore.swiftmodule" -o "$OUT/libMenuBarCore.a" Sources/MenuBarCore/*.swift
swiftc -I "$OUT" -L "$OUT" -lMenuBarCore -o "$OUT/checks" tests/Checks/main.swift
"$OUT/checks"
python3 -m unittest discover -s tests -v

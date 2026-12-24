#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Compare Clubs.app"
mkdir -p "$app/Contents/MacOS"
cp Calibration/Info.plist "$app/Contents/"
swiftc -O Calibration/CompareClubs.swift -o "$app/Contents/MacOS/ClubScan"
codesign --force --sign - "$app"

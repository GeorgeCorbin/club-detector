#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Club Detector.app"
mkdir -p "$app/Contents/MacOS"
cp Sources/Info.plist "$app/Contents/"
swiftc -O Sources/Detector.swift -o "$app/Contents/MacOS/Detector"
codesign --force --sign - "$app"
codesign --verify "$app"

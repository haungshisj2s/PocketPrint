#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun --sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios15.0-simulator" \
  ios/Raster.swift ios/Word.swift ios/Render.swift tests/NativeTests.swift -o "$tmp/NativeTests"
xcrun simctl spawn "${SIMULATOR_ID:-booted}" "$tmp/NativeTests" "$PWD/tests/fixtures"

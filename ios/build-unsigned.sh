#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
mkdir -p dist "$build/Payload"
xcodebuild -project ios/PocketLabel.xcodeproj -scheme PocketLabel -destination 'generic/platform=iOS' -derivedDataPath "$build/derived" -configuration Release CODE_SIGNING_ALLOWED=NO build
cp -R "$build/derived/Build/Products/Release-iphoneos/PocketLabel.app" "$build/Payload/"
version=$(plutil -extract CFBundleShortVersionString raw "$build/Payload/PocketLabel.app/Info.plist")
ipa="PocketLabel-unsigned-$version.ipa"
ditto -c -k --keepParent "$build/Payload" "$build/$ipa"
(cd "$build" && zip -q "PocketLabel-iPhone-$version.zip" "$ipa")
mv "$build/$ipa" "$build/PocketLabel-iPhone-$version.zip" dist/

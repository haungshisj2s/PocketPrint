#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Read both versions from the same staged snapshot as the archive.
tree=$(git write-tree)
ios=$(git show "$tree:ios/PocketLabel.xcodeproj/project.pbxproj" | sed -n 's/.*MARKETING_VERSION = \([^;]*\);.*/\1/p' | head -1)
android=$(git show "$tree:android/app/build.gradle" | awk -F"'" '/versionName /{print $2;exit}')
test -n "$ios" && test -n "$android" || exit 1
mkdir -p dist
git archive --format=zip --prefix=PocketLabel/ -o "dist/PocketLabel-source-iOS-$ios-Android-$android.zip" "$tree"

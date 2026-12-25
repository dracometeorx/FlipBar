#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${FOLDBAR_CACHE:-$PWD/.build/cache}"
mkdir -p .build "$cache"
xcrun clang -fobjc-arc -Wall -fmodules-cache-path="$cache" -mmacosx-version-min=27.0 -c Sources/Visibility.m -o .build/Visibility.o
args=(-swift-version 5 -module-cache-path "$cache" -target arm64-apple-macosx27.0 -import-objc-header Sources/Visibility.h .build/Visibility.o)
if [[ "${1:-}" == test ]]; then
    xcrun swiftc "${args[@]}" Sources/Policy.swift Sources/Appearance.swift Tests/Tests.swift -o .build/tests
    .build/tests
    exit 0
fi
app="${FOLDBAR_PRODUCT:-.build/FoldBar.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc "${args[@]}" -O -parse-as-library Sources/*.swift -o "$app/Contents/MacOS/FoldBar"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/FoldBar.icns "$app/Contents/Resources/"
/usr/bin/codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
/usr/bin/codesign --verify --strict --deep "$app"
echo "$app"

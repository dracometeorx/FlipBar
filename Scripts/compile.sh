#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${FLIPBAR_CACHE:-$PWD/.build/cache}"
mkdir -p .build "$cache"
xcrun clang -fobjc-arc -Wall -fmodules-cache-path="$cache" -mmacosx-version-min=27.0 -c Sources/Visibility.m -o .build/Visibility.o
args=(-swift-version 5 -module-cache-path "$cache" -target arm64-apple-macosx27.0 -import-objc-header Sources/Visibility.h .build/Visibility.o)
if [[ "${1:-}" == test ]]; then
    xcrun swiftc "${args[@]}" Sources/Localization.swift Sources/Policy.swift Sources/Appearance.swift Tests/Tests.swift -o .build/tests
    .build/tests
    exit 0
fi
app="${FLIPBAR_PRODUCT:-.build/FlipBar.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc "${args[@]}" -O -parse-as-library Sources/*.swift -o "$app/Contents/MacOS/FlipBar"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/FlipBar.icns "$app/Contents/Resources/"
resolve_sign_identity() {
  if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    printf '%s' "$SIGN_IDENTITY"
    return
  fi
  local identities
  identities="$(/usr/bin/security find-identity -p codesigning 2>/dev/null || true)"
  if [[ "$identities" == *'"FlipBar Dev"'* ]]; then
    printf '%s' "FlipBar Dev"
    return
  fi
  printf '%s' "-"
}
sign_id="$(resolve_sign_identity)"
/usr/bin/codesign --force --options runtime --sign "$sign_id" "$app"
/usr/bin/codesign --verify --strict --deep "$app"
echo "$app"

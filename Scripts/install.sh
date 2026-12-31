#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

skip_build=0
for arg in "$@"; do
  case "$arg" in
    --skip-build) skip_build=1 ;;
    -h|--help)
      echo "Usage: $0 [--skip-build]"
      echo "Env: INSTALL_DIR=/Applications NO_LAUNCH=0 SIGN_IDENTITY=- FLIPBAR_PRODUCT=.build/FlipBar.app"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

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

INSTALL_DIR="${INSTALL_DIR:-/Applications}"
NO_LAUNCH="${NO_LAUNCH:-0}"
sign_id="$(resolve_sign_identity)"
export SIGN_IDENTITY="$sign_id"
src="${FLIPBAR_PRODUCT:-.build/FlipBar.app}"
dst="$INSTALL_DIR/FlipBar.app"
staging="$INSTALL_DIR/.FlipBar.app.staging"

if [[ "$skip_build" -eq 0 ]]; then
  bash Scripts/compile.sh
  plutil -lint Resources/Info.plist
fi

if [[ ! -d "$src" ]]; then
  echo "App bundle not found: $src" >&2
  exit 1
fi

if [[ "$NO_LAUNCH" != "1" && "$INSTALL_DIR" == "/Applications" ]]; then
  osascript -e 'tell application id "org.flipbar.FlipBar" to quit' 2>/dev/null || true
  sleep 0.5
fi

mkdir -p "$INSTALL_DIR"
rm -rf "$staging"
ditto "$src" "$staging"
rm -rf "$dst"
mv "$staging" "$dst"
xattr -dr com.apple.quarantine "$dst" 2>/dev/null || true
/usr/bin/codesign --verify --strict --deep "$dst"

if [[ "$NO_LAUNCH" != "1" ]]; then
  open "$dst"
fi

echo "Installed: $dst"
echo "Signed with: $sign_id"
if [[ "$sign_id" == "-" ]]; then
  echo "Note: ad-hoc signing may require re-enabling FlipBar in System Settings → Privacy & Security → Accessibility (or pass SIGN_IDENTITY)."
fi

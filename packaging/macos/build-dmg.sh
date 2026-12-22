#!/usr/bin/env bash
# Build WolfWeb.dmg (compressed UDZO disk image) on macOS from dist/wolfweb.app.
# Usage: packaging/macos/build-dmg.sh <app-bundle-path> <tag-or-version-label> <platform> <out-dir>
set -euo pipefail

APP_SRC="${1:?app bundle path (e.g. dist/wolfweb.app)}"
LABEL="${2:?tag or version label (e.g. v0.1.3)}"
PLATFORM="${3:?platform (e.g. macos-arm64)}"
OUT_DIR="${4:?output directory}"

if [[ ! -d "$APP_SRC" ]]; then
  echo "Missing app bundle: $APP_SRC" >&2
  exit 1
fi
for rel in \
  "Contents/MacOS/wolfweb" \
  "Contents/Resources/extension/manifest.json" \
  "Contents/Frameworks/Chromium Embedded Framework.framework"; do
  if [[ ! -e "$APP_SRC/$rel" ]]; then
    echo "App bundle missing expected path: $APP_SRC/$rel" >&2
    exit 1
  fi
done

mkdir -p "$OUT_DIR"
OUT_ABS="$(cd -- "$OUT_DIR" && pwd)"
VER_CLEAN="${LABEL#v}"

WORK="$(mktemp -d)"
MNT="$WORK/mnt"
cleanup() {
  if [[ -d "$MNT" ]] && mount | grep -q "on $MNT "; then
    hdiutil detach "$MNT" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

DMG_STAGE="$WORK/dmg"
mkdir -p "$DMG_STAGE"
# Use ditto instead of cp -R so Chromium Embedded Framework.framework symlinks remain intact.
ditto "$APP_SRC" "$DMG_STAGE/WolfWeb.app"

# Ad-hoc sign the app bundle cleanly (required for Apple Silicon execution).
codesign --force --deep --sign - "$DMG_STAGE/WolfWeb.app"
codesign --verify --deep --strict "$DMG_STAGE/WolfWeb.app"

ln -s /Applications "$DMG_STAGE/Applications"

cat > "$DMG_STAGE/README-macOS.txt" <<'EOF'
WolfWeb for macOS
=================

1. Drag "WolfWeb.app" onto the "Applications" shortcut.
2. This build uses ad-hoc code signing rather than Apple notarization.
   If macOS blocks the first launch, clear the quarantine attribute in Terminal:

     xattr -cr /Applications/WolfWeb.app

Source: https://github.com/intelligentwolf/wolfweb
Copyright (c) IntelligentWolf Ltd
EOF

DMG_OUT="$OUT_ABS/WolfWeb-${LABEL}-${PLATFORM}.dmg"
hdiutil create -volname "WolfWeb ${VER_CLEAN}" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_OUT"

mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "$DMG_OUT"
test -x "$MNT/WolfWeb.app/Contents/MacOS/wolfweb"
test -f "$MNT/WolfWeb.app/Contents/Resources/extension/manifest.json"
test -d "$MNT/WolfWeb.app/Contents/Frameworks/Chromium Embedded Framework.framework"
test -L "$MNT/Applications"
hdiutil detach "$MNT" -force >/dev/null
echo "Built and verified macOS DMG: $DMG_OUT"

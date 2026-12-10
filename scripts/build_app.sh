#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/build/SniperHAT.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building SniperHAT (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/SniperHAT"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/SniperHAT"
cp "$ROOT_DIR/Packaging/Info.plist" "$CONTENTS_DIR/Info.plist"
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

# Generate AppIcon.icns
ICONSET_DIR="$ROOT_DIR/build/AppIcon.iconset"
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

# Copy SwiftPM resource bundle if present
BUNDLE_PATH="$(swift build -c release --show-bin-path)/SniperHAT_SniperHAT.bundle"
if [ -d "$BUNDLE_PATH" ]; then
    cp -R "$BUNDLE_PATH" "$RESOURCES_DIR/"
fi

# Use configured SIGNING_IDENTITY, or first available Keychain codesigning identity, or ad-hoc (-)
IDENTITY="${SIGNING_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/1\)/{print $2; exit}')"
fi
if [ -z "$IDENTITY" ]; then
    IDENTITY="$(security find-identity -p codesigning 2>/dev/null | awk -F'"' '/1\)/{print $2; exit}')"
fi
if [ -z "$IDENTITY" ]; then
    IDENTITY="-"
fi
codesign --force --deep --sign "$IDENTITY" "$APP_DIR"

echo "Built $APP_DIR"

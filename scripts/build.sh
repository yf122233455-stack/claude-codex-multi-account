#!/bin/bash
# Copyright 2026 jyito — Licensed under the Apache License, Version 2.0.
# See LICENSE and NOTICE in the repository root.
# build.sh — assemble "Claude & Codex Multi-Account.app" from app/ + src/ into dist/.
# The executable is the native SwiftUI `Profiles` binary (built from app/ with the
# Command Line Tools — no Xcode); engine.sh + badge-icon.applescript ship in
# Resources so the bundle is self-contained (the app's resolveEnginePath() falls
# back to Bundle.main.resourcePath/engine.sh — no SPIKE_ENGINE needed at runtime).
# Must succeed UNSIGNED (CI runs this with no identity); signing lives in sign.sh.
# zip always, DMG only on macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

# The app build is macOS-only (SwiftUI via the Command Line Tools); fail clearly off-Mac.
command -v swift >/dev/null 2>&1 || {
  echo "build.sh: needs the Swift toolchain (macOS Command Line Tools) to build app/. The bundle is a macOS app." >&2
  exit 1
}

APP="dist/Claude & Codex Multi-Account.app"

echo "==> Building the native SwiftUI app (Profiles binary, release)"
( cd app && swift build -c release "$@" )
BIN="app/.build/release/Profiles"
[ -f "$BIN" ] || { echo "missing $BIN — swift build did not produce the Profiles binary" >&2; exit 1; }

rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp src/Info.plist             "$APP/Contents/Info.plist"
cp "$BIN"                     "$APP/Contents/MacOS/Profiles"
# The shared-memory MCP server each Claude profile launches over stdio.
cp "$(dirname "$BIN")/ProfilesMemoryMCP" "$APP/Contents/MacOS/ProfilesMemoryMCP"
# Claude Code's status line for each Claude profile (records its usage limits).
cp "$(dirname "$BIN")/ProfilesStatusLine" "$APP/Contents/MacOS/ProfilesStatusLine"
cp -R "$(dirname "$BIN")/Profiles_ProfilesUI.bundle" "$APP/Contents/Resources/"
cp -R src/zh-Hans.lproj        "$APP/Contents/Resources/"
cp LICENSE NOTICE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
cp src/engine.sh             "$APP/Contents/Resources/engine.sh"
cp src/badge-icon.applescript "$APP/Contents/Resources/badge-icon.applescript"
chmod +x "$APP/Contents/MacOS/Profiles" "$APP/Contents/MacOS/ProfilesMemoryMCP" "$APP/Contents/MacOS/ProfilesStatusLine" "$APP/Contents/Resources/engine.sh"

# UNIVERSAL=1: also build for Intel and merge each executable into a universal
# (arm64 + x86_64) binary, then ad-hoc sign the bundle (lipo drops signatures).
if [ "${UNIVERSAL:-0}" = "1" ] && [ "$(uname)" = "Darwin" ]; then
    echo "==> Building the x86_64 slice (UNIVERSAL=1)"
    ( cd app && swift build -c release --triple x86_64-apple-macosx14.0 --scratch-path .build-x86 )
    X86="app/.build-x86/x86_64-apple-macosx/release"
    [ -f "$X86/Profiles" ] || X86="app/.build-x86/out/Products/Release"
    for exe in Profiles ProfilesMemoryMCP ProfilesStatusLine; do
        lipo -create "$APP/Contents/MacOS/$exe" "$X86/$exe" -output "$APP/Contents/MacOS/$exe.universal"
        mv "$APP/Contents/MacOS/$exe.universal" "$APP/Contents/MacOS/$exe"
        chmod +x "$APP/Contents/MacOS/$exe"
    done
fi

if command -v plutil >/dev/null 2>&1; then
    plutil -lint -s "$APP/Contents/Info.plist"
fi

if [ "$(uname)" = "Darwin" ] && command -v iconutil >/dev/null 2>&1 && [ -d assets/icon.iconset ]; then
    iconutil -c icns assets/icon.iconset -o "$APP/Contents/Resources/app.icns"
fi

# Ad-hoc signature over the whole bundle (no identity needed; sign.sh replaces it
# with a Developer ID signature for notarized releases).
if [ "$(uname)" = "Darwin" ] && command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
fi

( cd dist && zip -ryq Claude-Codex-Multi-Account.zip "Claude & Codex Multi-Account.app" )
cp docs/INSTALL.md dist/

if [ "$(uname)" = "Darwin" ]; then
    bash scripts/make-dmg.sh "$APP"
    mv Claude-Codex-Multi-Account.dmg dist/ 2>/dev/null || true
fi

echo "Built: $(ls dist)"

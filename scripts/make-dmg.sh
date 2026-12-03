#!/bin/bash
# Copyright 2026 jyito — Licensed under the Apache License, Version 2.0.
# See LICENSE and NOTICE in the repository root.
# make-dmg.sh — build the polished, native DMG on a Mac (one command, builder-only;
# end users never run this). Produces a compressed UDZO image with the standard
# drag-to-Applications layout.
#
#   bash make-dmg.sh "/path/to/Claude & Codex Multi-Account.app"
#
# Optional (for public distribution, requires an Apple Developer ID):
#   codesign --deep --force --options runtime -s "Developer ID Application: YOUR NAME" "Claude & Codex Multi-Account.app"
#   xcrun notarytool submit Claude-Codex-Multi-Account.dmg --keychain-profile "notary" --wait
#   xcrun stapler staple Claude-Codex-Multi-Account.dmg
set -euo pipefail

APP="${1:?usage: make-dmg.sh \"/path/to/Claude & Codex Multi-Account.app\"}"
NAME=$(basename "$APP" .app)
# File-safe image name: letters, digits and dashes only ("Claude & Codex X" → "Claude-Codex-X").
DMG_NAME=$(printf '%s' "$NAME" | tr -cs 'A-Za-z0-9' '-' | sed 's/^-//; s/-$//')
VOLUME_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" "$APP/Contents/Info.plist" 2>/dev/null) || VOLUME_NAME="$NAME"
if VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null); then
    VOLUME_NAME="$VOLUME_NAME $VERSION"
fi
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
[ -f "$(dirname "$APP")/INSTALL.md" ] && cp "$(dirname "$APP")/INSTALL.md" "$STAGE/Read Me First.md"

hdiutil create -volname "$VOLUME_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG_NAME.dmg"
echo "Built $DMG_NAME.dmg"

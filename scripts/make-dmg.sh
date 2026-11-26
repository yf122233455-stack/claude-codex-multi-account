#!/bin/bash
# Copyright 2026 jyito — Licensed under the Apache License, Version 2.0.
# See LICENSE and NOTICE in the repository root.
# make-dmg.sh — build the polished, native DMG on a Mac (one command, builder-only;
# end users never run this). Produces a compressed UDZO image with the standard
# drag-to-Applications layout.
#
#   bash make-dmg.sh "/path/to/Claude Profiles.app"
#
# Optional (for public distribution, requires an Apple Developer ID):
#   codesign --deep --force --options runtime -s "Developer ID Application: YOUR NAME" "Claude Profiles.app"
#   xcrun notarytool submit Claude-Profiles.dmg --keychain-profile "notary" --wait
#   xcrun stapler staple Claude-Profiles.dmg
set -euo pipefail

APP="${1:?usage: make-dmg.sh \"/path/to/Claude Profiles.app\"}"
NAME=$(basename "$APP" .app)
VOLUME_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" "$APP/Contents/Info.plist" 2>/dev/null) || VOLUME_NAME="$NAME"
if VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null); then
    VOLUME_NAME="$VOLUME_NAME $VERSION"
fi
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
[ -f "$(dirname "$APP")/INSTALL.md" ] && cp "$(dirname "$APP")/INSTALL.md" "$STAGE/Read Me First.md"

hdiutil create -volname "$VOLUME_NAME" -srcfolder "$STAGE" -ov -format UDZO "${NAME// /-}.dmg"
echo "Built ${NAME// /-}.dmg"

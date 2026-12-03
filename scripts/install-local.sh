#!/bin/bash
# install-local.sh — build the app for your own Mac, sign it with your Apple
# Development certificate, and install it into /Applications.
#
# Why sign: an ad-hoc signed app is identified by its code hash, so macOS
# forgets its Accessibility / Automation permissions after every rebuild. Signed
# with a stable certificate, the grants survive updates.
#
#   bash scripts/install-local.sh
#
# The identity is picked automatically (the first "Apple Development" one), or
# set LOCAL_SIGN_IDENTITY to a name or SHA-1 from:
#   security find-identity -v -p codesigning
# Nothing about the identity is written into the repo. Release builds
# (build.sh / sign.sh) are unaffected.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Claude & Codex Multi-Account"
APP="dist/$NAME.app"
DEST="/Applications/$NAME.app"

ID="${LOCAL_SIGN_IDENTITY:-}"
if [ -z "$ID" ]; then
    # SHA-1 of the first valid Apple Development identity (the hash, not the name).
    ID=$(security find-identity -v -p codesigning 2>/dev/null \
        | awk '/Apple Development/ { print $2; exit }')
fi
[ -n "$ID" ] || { echo "install-local.sh: no Apple Development identity found; set LOCAL_SIGN_IDENTITY" >&2; exit 1; }

UNIVERSAL="${UNIVERSAL:-1}" bash scripts/build.sh >/dev/null

echo "==> Signing with your development certificate"
# Nested executables first, then the bundle, with the Apple-events entitlement
# the sign-in router needs.
for exe in "$APP"/Contents/MacOS/*; do
    codesign --force --sign "$ID" "$exe"
done
codesign --force --sign "$ID" --entitlements packaging/entitlements.plist "$APP"
codesign --verify --deep --strict "$APP"

echo "==> Installing to $DEST"
# Quit the running copy (if any) so the bundle can be replaced.
pid=$(pgrep -f "$NAME.app/Contents/MacOS/Profiles$" || true)
if [ -n "$pid" ]; then
    # shellcheck disable=SC2086  # may be several pids
    kill -TERM $pid 2>/dev/null || true
    sleep 2
fi
ditto "$APP" "$DEST"
open "$DEST"
echo "Installed $DEST"

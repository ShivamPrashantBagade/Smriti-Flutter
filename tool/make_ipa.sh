#!/bin/bash
# Packs the built app into an .ipa for sideloading. It carries no Apple signature: Sideloadly or AltStore signs it with
# your own Apple ID. The ad-hoc signature here only records which rights the app and its widgets ask for (the app group).
set -euo pipefail
OUT="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
APP=build/ios/iphoneos/Runner.app
test -d "$APP/PlugIns/SmritiWidgets.appex"
for f in "$APP"/Frameworks/*; do codesign --force --sign - "$f"; done
codesign --force --sign - --entitlements ios/SmritiWidgets.entitlements "$APP/PlugIns/SmritiWidgets.appex"
codesign --force --sign - --entitlements ios/Runner/Runner.entitlements "$APP"
WORK=$(mktemp -d)
mkdir "$WORK/Payload"
cp -R "$APP" "$WORK/Payload/"
rm -f "$OUT"
(cd "$WORK" && zip -qry "$OUT" Payload)
ls -lh "$OUT"

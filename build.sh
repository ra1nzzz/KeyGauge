#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-./键盘电量.app}"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/check"; rmdir "$tmp"' EXIT
opts=(-fobjc-arc -mmacosx-version-min=13.0 -O2 -Wall -framework Foundation -framework IOKit)
clang "${opts[@]}" Power.m Tests.m -o "$tmp/check"
"$tmp/check"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
clang "${opts[@]}" -framework AppKit -framework ServiceManagement Power.m main.m -o "$app/Contents/MacOS/KeyGauge"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

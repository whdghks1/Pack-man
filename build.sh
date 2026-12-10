#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "The app build requires macOS." >&2
  exit 1
fi
APP="dist/Pack-man.app"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -swift-version 5 -O Sources/Game.swift Sources/main.swift \
  -framework AppKit -framework Carbon -o "$APP/Contents/MacOS/Pack-man"
codesign --force --sign - "$APP"
echo "Built $APP"

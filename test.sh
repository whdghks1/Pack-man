#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc -swift-version 5 Sources/Game.swift Tests/main.swift -o "$TMP/game-tests"
"$TMP/game-tests"

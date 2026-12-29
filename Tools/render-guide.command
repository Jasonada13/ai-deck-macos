#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p docs
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ai-deck-guide.XXXXXXXX")"
trap 'rm -f "$tmp/render"; rmdir "$tmp"' EXIT
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  Sources/{Library,Keys,Controller,Device,Grok,Trading,ChartTarget}.swift \
  Tools/main.swift -o "$tmp/render"
"$tmp/render"

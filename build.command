#!/bin/zsh
set -eu
if [[ "$(uname -s)" != Darwin ]]; then
    echo "AI Deck requires macOS and the Xcode command line tools." >&2
    exit 1
fi
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
app="$out/AI Deck"
if [[ -e "$app" || -e "$app.app" || -e "$out/Deck.iconset" ]]; then
    echo "Choose an empty output folder to protect the existing build."
    exit 1
fi
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$out/Deck.iconset"
cp -X Info.plist "$contents/"
xcrun swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$contents/MacOS/AIDeck"
"$contents/MacOS/AIDeck" --icon "$out/Deck.iconset"
iconutil -c icns "$out/Deck.iconset" -o "$contents/Resources/AI Deck.icns"
cp -X docs/guide.pdf "$contents/Resources/AI Deck Guide.pdf"
codesign --force --sign - --identifier "$(plutil -extract CFBundleIdentifier raw Info.plist)" --options runtime "$app"
codesign --verify --strict "$app"
"$contents/MacOS/AIDeck" --test
mv "$app" "$app.app"
echo "$app.app"

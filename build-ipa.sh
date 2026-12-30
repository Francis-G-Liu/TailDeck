#!/bin/bash
set -euo pipefail

CONFIG="${1:-Release}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "==> Regenerating Xcode project..."
xcodegen generate

echo "==> Building TailDeck ($CONFIG, generic/platform=iOS)..."
rm -rf build/DerivedData build/Payload build/TailDeck.app build/TailDeck.ipa
mkdir -p build

xcodebuild -project TailDeck.xcodeproj \
    -scheme TailDeck \
    -configuration "$CONFIG" \
    -derivedDataPath build/DerivedData \
    -destination 'generic/platform=iOS' \
    clean build \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_ENTITLEMENTS="" \
    CODE_SIGNING_ALLOWED=NO

APP_PATH="$(find build/DerivedData/Build/Products -name "TailDeck.app" -type d | head -n 1)"
if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
    echo "Error: TailDeck.app not found in DerivedData"
    exit 1
fi

echo "==> Packaging unsigned IPA..."
cp -R "$APP_PATH" build/TailDeck.app
rm -rf build/TailDeck.app/_CodeSignature
rm -rf build/TailDeck.app/embedded.mobileprovision

mkdir -p build/Payload
cp -R build/TailDeck.app build/Payload/TailDeck.app

cd build
zip -qr "TailDeck.ipa" Payload
rm -rf Payload TailDeck.app

echo "==> Done! IPA generated at: $ROOT/build/TailDeck.ipa"
ls -lh "$ROOT/build/TailDeck.ipa"

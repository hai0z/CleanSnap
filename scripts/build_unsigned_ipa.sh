#!/usr/bin/env bash
set -euo pipefail

# Build an unsigned iOS .ipa on macOS with Xcode installed.
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
PAYLOAD_DIR="$BUILD_DIR/Payload"
OUTPUT_IPA="$BUILD_DIR/CleanSnap-unsigned.ipa"

rm -rf "$BUILD_DIR"
mkdir -p "$PAYLOAD_DIR"

xcodebuild \
  -project "$ROOT_DIR/CleanSnap.xcodeproj" \
  -scheme CleanSnap \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  AD_HOC_CODE_SIGNING_ALLOWED=NO \
  build

APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/CleanSnap.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: CleanSnap.app not found at $APP_PATH" >&2
  exit 1
fi

cp -R "$APP_PATH" "$PAYLOAD_DIR/CleanSnap.app"
(cd "$BUILD_DIR" && zip -qry "$OUTPUT_IPA" Payload)

echo "Built unsigned IPA: $OUTPUT_IPA"

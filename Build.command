#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "请在 macOS 13+ 上构建。"; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then echo "请先安装 Xcode 或 Command Line Tools：xcode-select --install"; exit 1; fi
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SWIFTC="$(xcrun --find swiftc)"
OUT="${CODEXBAR_BUILD_DIR:-$PWD/build}"
mkdir -p "$OUT"
# Compile tests first; never overwrite the previous installed application.
"$SWIFTC" -swift-version 5 -sdk "$SDK" -target "$(uname -m)-apple-macos13.0" -parse-as-library Sources/Localization.swift Sources/ConfigDocument.swift Sources/LocalEnv.swift Sources/Discovery.swift Sources/Store.swift Tests/CoreTests.swift -o "$OUT/CoreTests"
"$OUT/CoreTests"
"$SWIFTC" -swift-version 5 -sdk "$SDK" -target "$(uname -m)-apple-macos13.0" -parse-as-library Sources/Localization.swift Sources/ConfigDocument.swift Sources/Discovery.swift Sources/OfficialModels.swift Tests/DiscoveryTests.swift -o "$OUT/DiscoveryTests"
"$OUT/DiscoveryTests"
for ARCH in arm64 x86_64; do
  "$SWIFTC" -swift-version 5 -sdk "$SDK" -target "$ARCH-apple-macos13.0" -O -parse-as-library Sources/*.swift -o "$OUT/CodexProviderBar-$ARCH"
done
STAGE="$(mktemp -d "$OUT/stage.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/CodexProviderBar.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$OUT/CodexProviderBar-arm64" "$OUT/CodexProviderBar-x86_64" -output "$APP/Contents/MacOS/CodexProviderBar"
cp -X Resources/Info.plist "$APP/Contents/"
cp -X Resources/AppIcon.icns Resources/StatusIcon.png LICENSE "$APP/Contents/Resources/"
cp -RX Resources/en.lproj Resources/zh-Hans.lproj "$APP/Contents/Resources/"
# Clear Finder metadata on the newly generated bundle before signing.
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
lipo -info "$APP/Contents/MacOS/CodexProviderBar"
if [[ -e "$OUT/CodexProviderBar.app" ]]; then mv "$OUT/CodexProviderBar.app" "$OUT/CodexProviderBar-previous-$(date +%Y%m%d%H%M%S).app"; fi
mv "$APP" "$OUT/"
codesign --verify --strict "$OUT/CodexProviderBar.app"
echo "构建完成：$OUT/CodexProviderBar.app"
if [[ "${CODEXBAR_NO_REVEAL:-0}" != 1 ]]; then open -R "$OUT/CodexProviderBar.app"; fi

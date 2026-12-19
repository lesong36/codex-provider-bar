#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:---local}"
if [[ "$#" -gt 1 || ( "$MODE" != --local && "$MODE" != --notarize ) ]]; then
  echo "用法：bash Release.command [--local | --notarize]" >&2
  exit 2
fi
if [[ "$MODE" == --notarize ]]; then
  : "${CODEXBAR_DEVELOPER_ID:?需要 Developer ID Application 签名身份}"
  : "${CODEXBAR_NOTARY_PROFILE:?需要已配置的 notarytool keychain profile}"
  if [[ "$CODEXBAR_DEVELOPER_ID" != "Developer ID Application: "* ]] ||
     ! security find-identity -v -p codesigning | grep -F -- "$CODEXBAR_DEVELOPER_ID" >/dev/null; then
    echo "未找到指定的 Developer ID Application 签名身份。" >&2
    exit 1
  fi
fi
OUT="${CODEXBAR_RELEASE_DIR:-$PWD/build}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -P)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Resources/Info.plist)"
SUFFIX=local
if [[ "$MODE" == --notarize ]]; then SUFFIX=notarized; fi
NAME="CodexProviderBar-$VERSION-$BUILD-$SUFFIX"
FINAL="$OUT/$NAME.dmg"
if [[ -e "$FINAL" ]]; then echo "发布文件已存在：$FINAL" >&2; exit 1; fi
STAGE="$(mktemp -d /tmp/codexbar-release.XXXXXX)"
MOUNT="$STAGE/mount"
MOUNTED=0
cleanup() {
  if [[ "$MOUNTED" == 1 ]]; then
    if ! hdiutil detach "$MOUNT" >/dev/null; then
      echo "无法卸载测试磁盘镜像：$MOUNT" >&2
      return
    fi
  fi
  rm -rf "$STAGE"
}
trap cleanup EXIT
CODEXBAR_BUILD_DIR="$STAGE/build" CODEXBAR_NO_REVEAL=1 bash Build.command
PAYLOAD="$STAGE/payload"
mkdir -p "$PAYLOAD" "$MOUNT"
APP="$PAYLOAD/CodexProviderBar.app"
ditto --norsrc "$STAGE/build/CodexProviderBar.app" "$APP"
if [[ "$MODE" == --notarize ]]; then
  codesign --force --options runtime --timestamp --sign "$CODEXBAR_DEVELOPER_ID" "$APP"
fi
codesign --verify --strict "$APP"
ln -s /Applications "$PAYLOAD/Applications"
DMG="$STAGE/$NAME.dmg"
hdiutil create -srcfolder "$PAYLOAD" -volname "CodexProviderBar $VERSION" -format UDZO -fs HFS+ "$DMG"
hdiutil verify "$DMG"
if [[ "$MODE" == --notarize ]]; then
  codesign --timestamp --sign "$CODEXBAR_DEVELOPER_ID" --identifier local.coty.providerbar.dmg "$DMG"
  codesign --verify --strict "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile "$CODEXBAR_NOTARY_PROFILE" --wait --output-format json > "$STAGE/notary.json"
  if [[ "$(plutil -extract status raw -o - "$STAGE/notary.json")" != Accepted ]]; then
    echo "公证未通过，请使用 notarytool 查询提交记录。" >&2
    exit 1
  fi
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature "$DMG"
fi
hdiutil attach -readonly -nobrowse -mountpoint "$MOUNT" "$DMG" >/dev/null
MOUNTED=1
codesign --verify --strict "$MOUNT/CodexProviderBar.app"
lipo -info "$MOUNT/CodexProviderBar.app/Contents/MacOS/CodexProviderBar"
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]]
if [[ "$MODE" == --notarize ]]; then spctl --assess --type execute "$MOUNT/CodexProviderBar.app"; fi
hdiutil detach "$MOUNT" >/dev/null
MOUNTED=0
mv -n "$DMG" "$FINAL"
if [[ -e "$DMG" ]]; then echo "发布文件已存在：$FINAL" >&2; exit 1; fi
hdiutil verify "$FINAL"
if [[ "$MODE" == --notarize ]]; then
  codesign --verify --strict "$FINAL"
  xcrun stapler validate "$FINAL"
fi
shasum -a 256 "$FINAL"
echo "打包完成：$FINAL"

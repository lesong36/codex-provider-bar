#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d /tmp/codexbar-gui.XXXXXX)"
APP="$OUT/CodexProviderBar-QA.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$OUT/fixture/codex" "$OUT/fixture/support"
cp -X Resources/Info.plist "$APP/Contents/"
cp -X Resources/AppIcon.icns Resources/StatusIcon.png "$APP/Contents/Resources/"
cp -RX Resources/en.lproj Resources/zh-Hans.lproj "$APP/Contents/Resources/"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.coty.providerbar.qa' -c 'Set :CFBundleName CodexProviderBar-QA' -c 'Set :CFBundleDisplayName CodexProviderBar-QA' "$APP/Contents/Info.plist"
ID=local.coty.providerbar.qa
for arg in "$@"; do
  case "$arg" in
    --language-en) ID="$ID.en"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestLanguage string en' "$APP/Contents/Info.plist" ;;
    --language-zh) ID="$ID.zh"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestLanguage string zh-Hans' "$APP/Contents/Info.plist" ;;
    --language-system) ID="$ID.system"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestLanguage string system' "$APP/Contents/Info.plist" ;;
    --language-switch) ID="$ID.language-switch"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestLanguageSwitch bool true' "$APP/Contents/Info.plist" ;;
    --dark) ID="$ID.dark"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestDarkAppearance bool true' "$APP/Contents/Info.plist" ;;
    --directory) ID="$ID.directory"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestDirectory bool true' "$APP/Contents/Info.plist" ;;
    --menu-switch) ID="$ID.menu"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestMenuSwitch bool true' "$APP/Contents/Info.plist" ;;
    --retina) ID="$ID.retina"; /usr/libexec/PlistBuddy -c 'Add :CodexBarTestRetina bool true' "$APP/Contents/Info.plist" ;;
    *) echo "Unknown option: $arg"; exit 2 ;;
  esac
done
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $ID" "$APP/Contents/Info.plist"
cat > "$OUT/fixture/codex/config.toml" <<'TOML'
model_provider = "openai"
model = "fixture-official"
[desktop]
example = true
TOML
mkdir -p "$OUT/fixture/alternate"
printf 'model_provider = "openai"\nmodel = "alternate-fixture-model"\n' > "$OUT/fixture/alternate/config.toml"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -warnings-as-errors -D CODEXBAR_GUI_TEST -parse-as-library Sources/*.swift Tests/GUIHarness.swift -o "$APP/Contents/MacOS/CodexProviderBar"
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "$APP"

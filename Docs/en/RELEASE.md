# Native release guide

[简体中文](../RELEASE.md)

## Versioning

Use `Resources/Info.plist` as the source of the app version and build number. Keep `CFBundleShortVersionString` at `3.0` for this preview series, increment `CFBundleVersion` for each published build, update both changelogs, and tag the exact source commit as `v3.0.0-alpha.N`. Publish the DMG and its SHA-256 manifest together; do not reuse a published tag or build number.

## Local test DMG

```bash
bash Release.command --local
```

The script builds the Universal app in a temporary directory, runs native core and network tests, packages the app and an Applications link into a compressed read-only DMG, and verifies the disk image, app signature, and binary architecture. Output is written to `build/`. Use `CODEXBAR_RELEASE_DIR` to select another output directory. An existing artifact with the same name prevents overwriting. This mode uses ad-hoc signing for internal verification.

The current public preview is [3.0 Alpha 6 (Build 307)](https://github.com/lesong36/codex-provider-bar/releases/tag/v3.0.0-alpha.6). Its package, `CodexProviderBar-3.0-307-local.dmg`, has passed integrity, mounting, app signature, and universal architecture checks. The minimum deployment target is macOS 13. The arm64 and Rosetta x86_64 core programs have been tested on Apple Silicon.

## Installation troubleshooting

Preview builds use ad-hoc signing and have yet to be notarized by Apple. Download packages from [GitHub Releases](https://github.com/lesong36/codex-provider-bar/releases) and verify their integrity.

### The DMG fails to open or verify

Download both the DMG and its SHA-256 checksum file from the same release. Assuming both are in Downloads, run the following in Terminal for Build 307:

```bash
cd ~/Downloads
shasum -a 256 -c CodexProviderBar-3.0-307-SHA256SUMS.txt
hdiutil verify CodexProviderBar-3.0-307-local.dmg
```

Use the corresponding filenames for other builds. If either check fails, download the package again. Once verification succeeds, open the DMG, drag CodexProviderBar into Applications, and eject the image. If you cannot replace an older version, quit it from the menu bar and check available disk space and write permissions.

### The developer cannot be verified or Apple cannot check for malicious software

After confirming the download source and file integrity, try opening CodexProviderBar from Applications. Go to System Settings → Privacy & Security, locate the Security section, click Open Anyway, and follow the prompts. The button is usually available for about an hour after an opening attempt. Managed Macs may restrict this option.

This creates a per-app security exception. Keep system security protections enabled. See [Apple's guidance for safely opening Mac apps](https://support.apple.com/en-us/102445).

### The app is damaged or cannot be opened

Download the package again, verify its SHA-256 checksum, and check the installed app's signature integrity in Terminal:

```bash
codesign --verify --strict --verbose=2 /Applications/CodexProviderBar.app
```

If the signature check fails, or macOS explicitly reports malware or warns that the app will damage your computer, discontinue the launch attempt. If a fresh, verified download still fails to launch, build locally from source with `bash Build.command` or report the alert, macOS version, and app version in GitHub Issues.

### No window appears after launch

CodexProviderBar is a menu bar app. Check the menu bar at the top of your screen. If necessary, quit any running older copy and reopen it. The app requires macOS 13 or later and supports both Apple Silicon and Intel.

## Developer ID distribution

Official packages require a valid Developer ID Application signing identity and an existing `notarytool` credential profile. Confirm the release name, version, and authorization before running:

```bash
CODEXBAR_DEVELOPER_ID='Developer ID Application: YOUR NAME (TEAMID)' \
CODEXBAR_NOTARY_PROFILE='your-notary-profile' \
bash Release.command --notarize
```

The script enables Hardened Runtime and secure timestamps for the newly built application, verifies the signature, creates and signs a DMG, and submits it to Apple's notarization service. Once accepted, stapling, verification, and Gatekeeper assessment must succeed before it creates the final `notarized` artifact. This release path has not yet been tested because the required signing identity is unavailable. Developers configure notarization credentials on their systems, and the project does not store them.

Apple documentation: [Packaging Mac software for distribution](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution), [Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

## Remaining work before a formal release

- The CodexProviderBar application name is established, with compatibility for existing configurations.
- The project uses the MIT license. Confirm formal release information and version before publication.
- Verify actual Codex desktop client restart and configuration switching, a physical Intel Mac, and earlier macOS versions.
- Complete Developer ID signing, notarization, clean-machine installation with Gatekeeper enabled, and upgrade and rollback checks.
- Public distribution follows the confirmed formal release and distribution arrangements.

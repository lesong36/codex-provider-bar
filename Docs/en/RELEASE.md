# Native release guide

[简体中文](../RELEASE.md)

## Local test DMG

```bash
bash Release.command --local
```

The script builds the Universal app in a temporary directory, runs native core and network tests, packages the app and an Applications link into a compressed read-only DMG, and verifies the disk image, app signature, and binary architecture. Output is written to `build/`. Use `CODEXBAR_RELEASE_DIR` to select another output directory. An existing artifact with the same name prevents overwriting. This mode uses ad-hoc signing for internal verification.

The current preview package, `CodexProviderBar-3.0-305-local.dmg`, has passed integrity and disk image mounting checks. The minimum deployment target is macOS 13. The arm64 and Rosetta x86_64 core programs have been tested on Apple Silicon.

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

# Maintainer release guide

The per-user installer targets macOS 26+ on Apple silicon. One choice installs both components for the current user. Installer runs no custom scripts. It leaves keyboard activation to the user.

| Component | Destination | Version source |
| --- | --- | --- |
| Zerkalo | `~/Applications/Zerkalo.app` | `app/Info.plist` |
| Zerkalo Keyboard | `~/Library/Input Methods/Zerkalo.app` | `keyboard/Info.plist` |

The product filename follows the app’s short version. Increment the app’s short version and build number for every published package. Also increment both keyboard fields when shipping keyboard changes. Keep component identifiers and paths stable. Each component checks versions and bundle identifiers before replacement.

The internal bundle and receipt identifiers retain their original names for compatibility. Practice, Results and History are part of Zerkalo. The package includes no personal words, preferences or practice reports.

## Mac App Store compatibility

The current system keyboard needs direct distribution. [App Review Guideline 2.4.5](https://developer.apple.com/app-store/review/guidelines/#hardware-compatibility) requires a sandboxed, self-contained Mac app. [Keyboard Setup](../app/KeyboardSetup.swift) copies a separate executable from `Contents/Helpers` into `~/Library/Input Methods` and registers it. The macOS 26.5 SDK documents the two allowed input method directories in `TextInputSources.h` under `TISRegisterInputSource`. Neither is inside the app. The first-party installer and single-app export both depend on this installation step.

For a Store edition limited to typing within Zerkalo, omit the helper, setup and registration code, system keyboard controls and app-specific rules. Enable [App Sandbox](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox), test container storage and user-selected exports, and describe the in-app limitation in the listing. Keep the two editions' data and signing requirements separate.

## Direct preview

Version 0.27.0 (app build 36, keyboard build 57) is a direct download. Red Ducks Studio signed the app and nested keyboard with Developer ID. Both have stapled Apple notarization tickets and passed Gatekeeper assessment after extraction.

The public file is [Zerkalo-0.27.0-arm64-notarized.zip](https://zerkalo.ai/downloads/Zerkalo-0.27.0-arm64-notarized.zip). SHA-256 is `347de6d0419bbfa94cc0c60528dafaa35ef8b29c57336958d835a4dca27c288a`. The ZIP contains only Zerkalo.app. Both signatures, the version and the keyboard install test passed before deployment. The downloaded file matched the original archive.

The Worker serves both 0.26.0 and 0.27.0 from the staging folder `build/cloud-0.27.0/notarized/downloads/`. For site-only updates, retain the existing assets with `keep_assets: true` in the Workers API metadata or upload the same asset manifest alongside the new code. Never upload the build directory or Xcode export folder. Verify the live ZIP against the checksum and verify both app signatures after deployment. Give any replacement build a new versioned URL.

The current source tag is `v0.27.0`. The previous `v0.26.0` tag preserves the layout used to build the earlier preview. At that tag the decoder and data live in `build/` and the app script is `build-lab.sh`. On the main branch these moved to `engine/` and `build-app.sh`. Formatting changes affect byte comparisons. To check the notarized ZIP, run the following in a clone with tags and give the downloaded file’s actual path.

```sh
python3 tools/check-preview.py "$HOME/Downloads/Zerkalo-0.27.0-arm64-notarized.zip"
```

This verifies the archive checksum and compares the two copies of the packaged JavaScript, vocabulary, credits and (from 0.27.0) context model against the tag. It does not execute the app or establish bit-for-bit reproducibility of the compiled Swift executables.

## Single-app local export

Red Ducks Studio also has a cloud-managed Developer ID Application identity in Xcode. For the local bundled build, run the following commands from a clean build directory with the team account available in Xcode.

```sh
./build.sh
./build-app.sh
./release/cloud.sh prepare
./release/cloud.sh export
swiftc -module-cache-path build/cache app/KeyboardInstall.swift tests/Install.swift -o build/test-install
build/test-install "build/cloud-$(plutil -extract CFBundleShortVersionString raw app/Info.plist)/export/Zerkalo.app/Contents/Helpers/Zerkalo.app"
```

The local export signs both apps. It does not submit the app for notarization or publish anything. The install test stages a copy in a temporary directory. Zerkalo only installs the bundled keyboard after the user chooses to do so. The keyboard checks the Red Ducks Developer ID signature before installation. For a notarized release, keep the export private pending notarization, ticket validation, Gatekeeper assessment and clean-account testing.

## Local preview

Use an Apple silicon Mac running macOS 26 with Xcode 26 selected, Python 3 and a logged-in desktop session. From the repo root run `./package.sh preview`. The build writes an unsigned package named `Zerkalo-<version>-arm64-UNSIGNED-PREVIEW.pkg` and its SHA-256 file to `build/packages/`. The apps inside are ad hoc signed. Never share this package as a public download.

Preview uses a fresh staging directory. It runs decoder and icon checks, asks Installer for its target domain and selected components, then expands the package and checks the two payloads against a file list. It checks their metadata, signing, dependencies and deployment target, then runs the extracted keyboard’s synthetic test. It does not install, enable or switch keyboards. Run `./test-native.sh` and `./build-app.sh --test` for the additional window tests.

## Signed release

1. In Keychain Access, confirm the same team has valid **Developer ID Application** and **Developer ID Installer** identities with private keys. If missing, the Account Holder can follow [Apple’s certificate instructions](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/). The script stops on missing or ambiguous matches.
2. Configure a local notarytool profile for the same team. Use `xcrun notarytool store-credentials Zerkalo` interactively on the build Mac. Keep credentials in Keychain. See [Apple’s notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
3. Review and commit the version changes and source. Use a clean checkout. Run the command below only when ready to submit the build to Apple. Replace the sample team ID with the certificate team ID.

```sh
TEAM_ID=ABCDEFGHIJ NOTARY_PROFILE=Zerkalo ./package.sh release
```

Release builds the committed app sources, runs the native, settings and practice suites, signs the apps with hardened runtime and secure timestamps, signs the installer and verifies its contents. It submits the package to Apple, checks for acceptance, staples and validates the ticket, and runs Gatekeeper assessment. Only a successful run moves the release into `build/packages/`. No command publishes to the website. If Apple rejects the submission, use the returned ID with `xcrun notarytool log SUBMISSION_ID --keychain-profile Zerkalo`. Correct the problem before rebuilding.

## Before publishing a notarized package

- Verify the intended package with `shasum -a 256 -c <filename>.sha256` from its output directory. Check the exact version, especially if an earlier build remains there.
- Download the signed candidate through a browser on a clean Mac or test account. Confirm Installer names the expected developer and offers only the current user. Follow [setup](../docs/typing.md#install-and-update) without security overrides.
- Check the first launch, skip setup and visit Dictionary and App rules. Open Keyboard Setup again, register if offered and add Zerkalo. Check TextEdit, including `hillo` followed by Space, switching back to normal typing and opening Zerkalo from the input menu.
- Install over a previous version with the keyboard inactive and Zerkalo quit. Log out and back in. Confirm a single input source, intact settings and personal words. Follow the removal instructions and verify your normal keyboard remains usable.
- Publish only the approved, tested, stapled package and its matching checksum.

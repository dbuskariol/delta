# Releasing Delta

Delta ships outside the Mac App Store as a universal (`arm64` + `x86_64`), hardened, Developer ID-signed and notarized macOS 26 app. Build, signing, notarization, DMG packaging, Sparkle 2 appcast generation, and GitHub Release publication are handled by the shared [`dbuskariol/macos-release-kit`](https://github.com/dbuskariol/macos-release-kit) reusable workflows.

## Invariants

A release must satisfy all of the following:

- A clean worktree, coherent semantic version (`MARKETING_VERSION`) and positive build number (`CURRENT_PROJECT_VERSION`) in `project.yml`, and `Documentation/RELEASE_NOTES.md` updated for that version.
- Bundle ID `com.delta.backup`, minimum macOS 26.0, and `arm64` plus `x86_64` slices in the app, helper tools, bundled backup tools, and Sparkle framework.
- Timestamped Developer ID Application signatures from team `BJCVJ5G7MJ`, Hardened Runtime, strict nested signature validity, and no debug/runtime-exception entitlements.
- A provisioned `DeltaTimeMachineFS` extension carrying the `com.apple.developer.fskit.fsmodule` capability, App Sandbox, and macOS App Group `BJCVJ5G7MJ.deltatm` shared with the app and storage service.
- A no-tracking/no-collection privacy manifest (`Resources/PrivacyInfo.xcprivacy`).
- Sparkle 2 EdDSA-signed update ZIP and `appcast.xml`, with verification before extraction.
- Separate Apple notarization submissions for the app archive and signed DMG, followed by stapling and Gatekeeper acceptance.
- Matching ZIP/DMG executables, archived dSYMs, `SHA256SUMS`, and `release.json` manifest bound to the exact Git commit and tag.

The Developer ID private key, Sparkle private key, notarization credentials, dSYMs, `.xcarchive`, and Apple notarization logs stay private. Only the DMG, Sparkle ZIP, `appcast.xml`, release notes, `SHA256SUMS`, and `release.json` are published as GitHub Release assets.

## Local Verification

Before tagging a release, run the standardized local gate:

```sh
make verify
```

This runs XcodeGen (if installed), the Debug `DeltaCoreTests` suite, `git diff --check`, and an unsigned universal (`arm64` + `x86_64`) Release build.

To refresh the bundled universal `restic` and `rclone` binaries locally:

```sh
make bootstrap-tools
```

## Cutting a Release

1. Update `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` (across `Delta`, `DeltaTimeMachineFS`, and `DeltaTimeMachineHelper`) and regenerate `Delta.xcodeproj` with `make generate`.
2. Update `Documentation/RELEASE_NOTES.md` for the new version.
3. Run `make verify` and commit the changes on `main`.
4. Create and push the version tag:
   ```sh
   git tag -a v0.4.1 -m "Delta 0.4.1"
   git push origin v0.4.1
   ```
5. GitHub Actions (`.github/workflows/release.yml` calling `dbuskariol/macos-release-kit/.github/workflows/release-macos.yml@main`) automatically:
   - Imports the Developer ID certificate into an ephemeral keychain
   - Builds and signs the universal Release `Delta.app` with Hardened Runtime and secure timestamps
   - Notarizes and staples `Delta.app` via `notarytool`
   - Packages the Sparkle 2 update `.zip` and generates a signed `appcast.xml`
   - Builds, signs, notarizes, staples, and mount-verifies the `.dmg`
   - Generates `SHA256SUMS` and `release.json`
   - Uploads private dSYMs and notarization logs as workflow artifacts
   - Publishes the GitHub Release and destroys all temporary credentials

## Required GitHub Secrets

The protected `release` environment must contain:

| Secret | Purpose |
| :--- | :--- |
| `DEVELOPER_ID_P12_BASE64` | Base64-encoded Developer ID Application `.p12` |
| `DEVELOPER_ID_P12_PASSWORD` | Password for the `.p12` |
| `APPLE_DEVELOPMENT_TEAM` | 10-character Apple Team ID (`BJCVJ5G7MJ`) |
| `APP_STORE_CONNECT_KEY_P8_BASE64` | Base64-encoded App Store Connect API `.p8` key |
| `APP_STORE_CONNECT_KEY_ID` | App Store Connect API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | App Store Connect API Issuer ID |
| `SPARKLE_PRIVATE_KEY_BASE64` | Base64-encoded Sparkle 2 EdDSA private key |

## Installed-App Acceptance

For identity-sensitive acceptance (Keychain, Login Items, Full Disk Access, Time Machine system support), install a signed build into `/Applications`:

```sh
Scripts/install-app.sh /path/to/Delta.app
Scripts/run-local-acceptance-probe.sh /Applications/Delta.app
Scripts/run-installed-time-machine-system-support-acceptance.sh /Applications/Delta.app
```

One marketing-version/build-number pair identifies one immutable signed app. `Scripts/install-app.sh` refuses to replace an installed Delta app with different signed bytes carrying the same `CFBundleShortVersionString` and `CFBundleVersion`; advance `CURRENT_PROJECT_VERSION` before building a replacement.

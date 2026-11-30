# macOS Release

`flutter build macos --release` creates a local test build at
`build/macos/Build/Products/Release/Kaiwe.app`. In this repository that build is
ad-hoc signed unless a release identity is supplied. Do not publish the ad-hoc
artifact from CI as a public release.

## External Distribution Gate

Before sharing Kaiwe outside the development team:

1. Join the Apple Developer Program and install a `Developer ID Application`
   certificate for the release team.
2. Run `flutter pub get`, then `flutter build macos --config-only --release`.
3. Open `macos/Runner.xcworkspace` in Xcode, select the release team and
   Developer ID signing, and create an Archive.
4. In Xcode Organizer, choose `Distribute App` and the Developer ID workflow.
   Let Xcode sign, upload for notarization, and export the notarized app.
5. Package the exported app as a ZIP, DMG, or installer package without
   modifying the signed bundle.

Xcode is the preferred release path because it signs nested Flutter frameworks
in the correct order and applies a secure timestamp. For a custom pipeline, use
`xcrun notarytool`; `altool` is no longer accepted by Apple's notary service.

Apple references:

- [Creating distribution-signed code for macOS](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/)
- [Notarizing macOS software before distribution](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## Release Verification

CI validates the shape of its local ad-hoc test build with:

```sh
./tool/verify_macos_release.sh --allow-adhoc
```

That flag is intentionally not valid evidence for distribution. Run the
default mode against the exported Developer ID build:

Run these checks against the exported app, not the ad-hoc CI artifact:

```sh
APP="/path/to/Kaiwe.app"

./tool/verify_macos_release.sh "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dv --verbose=4 "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=4 "$APP"
```

The release is ready only when:

- `codesign` reports a valid `Developer ID Application` signature and a Team ID.
- Hardened Runtime is enabled and release entitlements are preserved.
- The final entitlements do not contain `com.apple.security.get-task-allow`.
- `stapler` validates the notarization ticket.
- Gatekeeper accepts the app on a clean Mac user account.
- Opening a `.learn` file launches Kaiwe and imports the package.
- A fresh install shows on-device model status and can toggle cloud fallback.
- The native product-spine test passes, and a configured build can generate a
  course, answer a tutor question, and check a free-response answer.

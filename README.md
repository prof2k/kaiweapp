# Kaiwe

Kaiwe is an offline-first learning app for classrooms with unreliable internet.
Teachers turn text notes, photos, and audio into structured courses in Studio.
They can review and edit the result, then export a portable `.learn` bundle.
Students open the bundle in Playground for lessons, practice, and tutoring.
Saved courses and answer-key checks work offline.

## Install the macOS build

Download **Kaiwe-macOS.zip** from the [latest release](https://github.com/prof2k/kaiweapp/releases/latest). It needs a Mac with Apple silicon (M1 or later). On-device AI needs macOS 26 or later with Apple Intelligence turned on in System Settings.

The app isn't notarized by Apple, so macOS blocks it the first time ("Kaiwe can't be opened" or "Apple could not verify…"). To open it:

1. Unzip the download and drag **Kaiwe.app** into **Applications**.
2. Double-click Kaiwe. When macOS blocks it, click **Done** (or **OK**).
3. Open **System Settings → Privacy & Security**, scroll down to the message about Kaiwe, and click **Open Anyway**. Enter your password if asked.
4. Open Kaiwe again and click **Open Anyway** in the dialog.

You only need to do this once. If **Open Anyway** doesn't appear, run this in Terminal instead, then open Kaiwe normally:

```sh
xattr -dr com.apple.quarantine /Applications/Kaiwe.app
```

To try cloud features such as generating a course, turn on **Settings → AI → Allow cloud fallback**.

## Firebase AI Logic hybrid inference

Fyre, Kaiwe’s learning assistant, uses Apple Intelligence on macOS and iOS and Firebase AI Logic’s
on-device Gemini Nano integration in supported desktop Chrome. It uses Gemini
through Firebase AI Logic whenever a request runs in the cloud.

- Short tutor questions, typed answer feedback, and focused text edits try the
  on-device model first. When cloud fallback is allowed, the app uses Gemini if
  the system model is unavailable, fails, or returns an invalid structured result.
- Course planning and generation, photo and audio inputs, longer inputs, and
  broader structured edits require the cloud.
- **Settings → AI** shows on-device model availability. **Allow cloud fallback**
  is off by default. Turn it on to enable cloud-only tasks and allow fallback.
- The **On-device** and **Cloud** badges show where each AI result ran.

On iOS and macOS 27 or later, eligible cloud text completions use Firebase
AI Logic’s Gemini adapter in Apple’s Foundation Models framework. Structured,
multimodal, and streamed cloud requests use the Firebase AI Logic Flutter SDK.

## Run on macOS

Use Flutter and Xcode 27 with Flutter’s Swift Package Manager integration.
Enable Apple Intelligence in System Settings to use the on-device model on a
supported Mac running macOS 26 or later.

For cloud inference, enable Firebase AI Logic with the Vertex AI Gemini API
backend (called Agent Platform in the SDKs). Use the Firebase Blaze plan with an
active Cloud Billing account and enable `aiplatform.googleapis.com` on the
Firebase project. Register the Apple app with bundle ID `com.kaiwe.app` and store
its Firebase configuration in the gitignored `app/firebase-macos.local.json`.

| Dart define | Value |
| --- | --- |
| `KAIWE_FIREBASE_PROJECT_ID` | Firebase project ID |
| `KAIWE_FIREBASE_APP_ID` | Registered Apple app ID |
| `KAIWE_FIREBASE_API_KEY` | Firebase app API key |
| `KAIWE_FIREBASE_SENDER_ID` | Firebase messaging sender ID |
| `KAIWE_FIREBASE_AI_LOCATION` | Optional backend location for Apple and web builds. Defaults to `global`, which is required for the default `gemini-3.5-flash-lite` model. |
| `KAIWE_FIREBASE_APP_CHECK_DEBUG` | Set to `true` only for local development with a privately registered App Check debug token |
| `KAIWE_FIREBASE_APP_CHECK_DEBUG_TOKEN` | Registered App Check debug token for local development |

```sh
cd app
flutter pub get
flutter run -d macos --dart-define-from-file=firebase-macos.local.json
flutter build macos --dart-define-from-file=firebase-macos.local.json
```

For local App Check debugging, the app uses the token from the ignored
configuration first and then checks the `FIRAAppCheckDebugToken` process
environment variable. On macOS, the debug provider uses limited-use App Check
tokens for cloud inference so ad-hoc builds can run without Keychain Sharing.

The Apple configuration also works for iOS when the corresponding Apple app is
registered. Set up App Attest for distribution builds. The standard local macOS
build is ad-hoc signed. See [macOS release setup](app/macos/RELEASE.md).

## Run in Chrome

Register the web app in the same Firebase project. Put its project ID, app ID,
and Firebase app API key in `app/firebase-web.local.json` under the same first
three Dart define names from the table above. The file is gitignored.

```sh
cd app
flutter pub get
flutter run -d chrome --dart-define-from-file=firebase-web.local.json
flutter build web --dart-define-from-file=firebase-web.local.json
```

For local debug builds on loopback, enable
`KAIWE_FIREBASE_APP_CHECK_DEBUG` and privately register the browser’s App Check
debug token. For hosted builds, supply the registered reCAPTCHA Enterprise
site key in `KAIWE_FIREBASE_APP_CHECK_SITE_KEY`. Keep local Firebase
configuration files and debug tokens out of Git.

Follow the [Firebase Chrome setup guide](https://firebase.google.com/docs/ai-logic/hybrid/web/get-started)
for browser and model prerequisites. Ask Fyre a short question to start
preparing the model if it is downloadable.

## Development checks

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/teacher_authoring_test.dart -d macos
flutter test integration_test/product_spine_test.dart -d macos
```

The Flutter app lives in `app/`. The `lib/ai/` directory contains the inference
clients and services. The `lib/domain/` directory contains the `.learn` models,
validation, codecs, and patch logic. Teacher and student flows live in
`lib/studio/` and `lib/playground/`. See [BUILD_WEEK.md](BUILD_WEEK.md) for the
earlier Codex build history.

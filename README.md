# Kaiwe

Kaiwe is an offline-first learning studio for classrooms with unreliable internet. A teacher turns lesson notes into a portable `.learn` course package, reviews and edits the generated lesson, exports it, and students open the same package in Playground for structured practice and tutoring.

## What Works

- Studio creates and edits real structured course packages.
- `.learn` export/import uses a deterministic zip bundle with `manifest.json`, `course.json`, and local assets.
- Review Notes sends teacher source material through the configured inference route and validates the generated lesson structure before saving.
- OpenRouter uses GPT-5.6, retries transient failures, and generates lesson submodules with bounded parallel requests.
- Ask Gemma applies structured edits through typed mutation actions instead of rewriting arbitrary app state.
- Playground renders imported/generated `.learn` courses, supports exact local choice checking, and routes text, audio, and photo answers through the configured tutor route.
- Provider credentials can be entered and cleared in Settings and are never included in exported `.learn` packages.
- Unsupported inference paths are shown as setup-required instead of returning fake success.

## GPT-5.6 And Model Usage

Kaiwe uses `openai/gpt-5.6-sol` through OpenRouter for teacher planning,
course generation, repair, and structured editing. Playground tutoring and
free-response assessment use `openai/gpt-5.6-luna`. Requests carry an explicit
purpose so the router can select the intended Studio or Playground model rather
than silently switching providers.

The same inference boundary also supports optional Gemma routes for local-first
experiments:

- Long-context lesson planning from teacher notes.
- Structured JSON generation for `.learn` course data.
- Tool/action style edit responses for deterministic course mutations.
- Multimodal request plumbing for teacher text, image, and audio source material where the selected inference route supports those inputs.

Save an OpenRouter key in Kaiwe Settings for the GPT-5.6 path, or provide
`OPENROUTER_API_KEY` as a build-time environment override. Cerebras Gemma 4 is
available as a second cloud provider. Local LiteRT-LM text completion and course
generation are verified on Apple silicon macOS with a downloaded Gemma 4
`.litertlm` package. Full offline stress testing and Android/iOS hardware
verification are still required before making a broad cross-device offline
claim.

## Project Structure

- `app/` - Flutter app.
- `app/lib/domain/` - `.learn` course/package models, validation, codecs, and patch logic.
- `app/lib/ai/` - AI prompts, inference routing, generation, and edit services.
- `app/lib/studio/` - Teacher course creation and editing workflow.
- `app/lib/playground/` - Student course playback and practice workflow.
- `product-notes/` - Product direction, current state, and roadmap notes.
- `Dev assets/screenshots/` - Design screenshots used during implementation.

## Run Locally

Prerequisites:

- Flutter with the Dart SDK version supported by `app/pubspec.yaml`.
- macOS, Android, or another Flutter-supported target.
- Optional: `OPENROUTER_API_KEY` for the cloud GPT-5.6 route.

```sh
cd app
flutter pub get
flutter run -d macos
```

After launch, enable non-local models in Settings, save the OpenRouter key, and
select OpenRouter GPT-5.6. For ephemeral development runs,
`--dart-define=OPENROUTER_API_KEY=your_key` is also supported. Without a
configured inference backend, AI-dependent features show setup-required errors;
`.learn` packaging, import/export, editor state, bundled courses, and local
choice checking continue to work.

## Firebase AI Logic for Chrome

To run the Firebase web build, register Kaiwe as a web app in Firebase and
enable Firebase AI Logic with the Gemini Developer API. Use the registered app's
web configuration to create `app/firebase-web.local.json`. Git ignores this file.

```json
{
  "KAIWE_FIREBASE_PROJECT_ID": "your-project-id",
  "KAIWE_FIREBASE_APP_ID": "your-web-app-id",
  "KAIWE_FIREBASE_API_KEY": "your-firebase-web-api-key",
  "KAIWE_FIREBASE_APP_CHECK_DEBUG": true
}
```

From `app/`, run `flutter run -d chrome --dart-define-from-file=firebase-web.local.json`.
Use the token printed by the browser SDK to register this browser under **App
Check → Apps → Manage debug tokens**. Keep the debug token private. For a hosted
release, register the domain with reCAPTCHA Enterprise and supply its public site
key as `KAIWE_FIREBASE_APP_CHECK_SITE_KEY`. The debug provider only runs on
loopback in development builds.

In Kaiwe's Models settings, turn on **Allow cloud inference** to try the cloud
path. Open a course in Playground and submit a typed answer to see where the
assessment ran. Studio generation and requests with attachments use cloud
inference when allowed. When cloud inference is off, only the Chrome on-device
text path is available. Follow the [Firebase Chrome setup guide](https://firebase.google.com/docs/ai-logic/hybrid/web/get-started)
to prepare the local model before testing with the network disconnected.

## Firebase AI Logic for iOS and macOS

Both native Apple builds use the same inference policy. Kaiwe tries Apple
Intelligence for supported text requests on iOS and macOS 26 or later, then
tries downloaded Gemma. Firebase AI Logic is available as a fallback when the
user opts in. On iOS and macOS 27 or later, eligible cloud text requests use
Firebase’s Gemini adapter through the same Apple Foundation Models API.

Build the Apple targets with Xcode 27 and Flutter's Swift Package Manager
integration. For a cloud-enabled build, register the Apple
bundle `com.kaiwe.app` and save its Firebase app ID, project ID, API key, and
messaging sender ID in the ignored `app/firebase-macos.local.json` as
`KAIWE_FIREBASE_APP_ID`, `KAIWE_FIREBASE_PROJECT_ID`, `KAIWE_FIREBASE_API_KEY`,
and `KAIWE_FIREBASE_SENDER_ID`. Pass `--dart-define-from-file=firebase-macos.local.json`
to the Flutter build or run command. Local development builds can opt into the
App Check debug provider with `KAIWE_FIREBASE_APP_CHECK_DEBUG=true`. Register
the device’s debug token privately in Firebase. Distribution builds use App Attest.

## Verification

Useful checks:

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/teacher_authoring_test.dart -d macos
flutter test integration_test/product_spine_test.dart -d macos
flutter build apk --debug
flutter build macos
```

The real OpenRouter smoke test is intentionally opt-in because it calls a paid external API:

```sh
flutter test integration_test/live_openrouter_smoke_test.dart -d macos \
  --dart-define=KAIWE_RUN_LIVE_OPENROUTER=true
```

It uses the OpenRouter key already saved by the app. Never commit a key or put one in test source.

The longer teacher-authoring gate exercises the on-screen plan review, parallel
module cards, completed package persistence, and inference-free restoration:

```sh
flutter test \
  integration_test/live_openrouter_teacher_authoring_persistence_test.dart \
  -d macos \
  --dart-define=KAIWE_RUN_LIVE_OPENROUTER_TEACHER_AUTHORING=true
```

The real local Gemma smoke is also opt-in because it loads a multi-gigabyte model:

```sh
flutter test integration_test/live_local_gemma_smoke_test.dart -d macos \
  --dart-define=KAIWE_RUN_LIVE_LOCAL_GEMMA=true \
  --dart-define=KAIWE_LOCAL_MODEL_PATH=/absolute/path/to/model.litertlm
```

The macOS build produced by the normal Flutter command is suitable for local testing but is ad-hoc signed. See [app/macos/RELEASE.md](app/macos/RELEASE.md) for the Developer ID and notarization release gate.

The repository intentionally keeps test doubles inside tests only. Runtime code should not fabricate AI responses or pretend that unavailable model routes are working.

## OpenAI Build Week

OpenAI Build Week work begins after baseline commit `672ad2f`. That commit
materializes the exact Codex checkpoint captured before the July 13 completion
run began. See [BUILD_WEEK.md](BUILD_WEEK.md) for the timestamps, session ID,
commit breakdown, and comparison commands.

### How Codex Contributed

Kaiwe existed before the submission period. The Build Week baseline is fixed at
`672ad2f`; only work after that boundary is presented as hackathon work. In the
main Codex session, GPT-5.6 and Codex helped turn the prototype into a tested
product spine: typed course-package validation, resilient generation and repair,
purpose-aware model routing, deterministic AI edit actions, native `.learn`
delivery, student practice, accessibility coverage, CI, and release gates.

Codex accelerated repository-wide implementation and repetitive test creation.
The human decisions remained the product wedge (portable `.learn` files rather
than a full LMS), the separation between Studio and Playground models, the rule
that runtime code must never fabricate AI success, and the decision to keep
offline claims limited to behavior verified on real hardware. See
[BUILD_WEEK.md](BUILD_WEEK.md) for the dated evidence and exact diff boundary.

## Submission And Judge Guide

- [Devpost submission copy](submission/DEVPOST_SUBMISSION.md)
- [Under-three-minute demo script](submission/DEMO_SCRIPT.md)
- [Judge testing instructions](submission/JUDGE_TESTING.md)
- [Final submission checklist](submission/FINAL_CHECKLIST.md)

## Product Direction

Kaiwe's thesis is that AI education should not require a constant cloud
connection. The core artifact is the `.learn` file: a portable, inspectable
lesson bundle a teacher can generate, review, share, and a student can open
offline. GPT-5.6 or an optional Gemma route can create and edit the curriculum;
Kaiwe makes the result deterministic, auditable, and usable in low-connectivity
classrooms.

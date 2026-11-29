# Kaiwe Product Plan


## Current Product Stage

Kaiwe is a real MVP/prototype with a meaningful product spine. It is not a finished classroom platform yet.

Current rough maturity:

- Current cloud-backed MVP: about 90-95%.
- Small beta pilot: about 65-70%.
- Full local-first multimodal platform: about 30-40%.
- Institutional learning platform: early stage, because that requires a separate platform layer.

Use these estimates as planning guidance, not marketing language.

## Working Rules

- Runtime code should not fabricate successful inference, media capture, tutoring, import/export, generation, or model setup.
- Test doubles belong in tests only.
- Generated model output should be parsed, normalized, validated, and saved only when structurally valid.
- Missing inference should produce a clear setup-required state.
- Partially wired features should be labeled as partial or setup-required.
- Architecture hooks should not be described as finished product features until they are verified end to end.

## Product Spine

The main loop to make reliable:

1. A teacher creates or opens a structured course in Studio.
2. The teacher adds lesson material.
3. A configured AI route turns that material into a structured lesson plan and submodules.
4. The teacher reviews and edits the course, including targeted AI-assisted edits.
5. Kaiwe exports a deterministic `.learn` bundle.
6. A student imports or opens the same `.learn` bundle in Playground.
7. The student completes a learning path with local quiz checking and inference-backed feedback only when a real route is configured.

Work outside this path should be prioritized after this loop is dependable.

## Implemented Foundations

Current foundations:

- Flutter app with Studio and Playground surfaces.
- User profile/onboarding flow with teacher/pupil role selection and avatars.
- Shared visual system, course cards, hero headers, icons, and bundled fonts.
- `.learn` package models, manifest/course JSON codecs, zip bundle encode/decode, validation, and id normalization.
- Persistent package repository backed by SharedPreferences.
- Bundled sample course assets loaded as real `.learn` packages.
- Course creation, editing, deletion, source persistence, and draft progress persistence.
- Review Notes generation through `CourseGenerationService`.
- Structured submodule generation and Markdown/block parsing.
- Structured AI edit path through a controller, tool/action registry, edit actions, and deterministic mutation applier.
- OpenRouter inference route when `OPENROUTER_API_KEY` is configured.
- Secure saved OpenRouter credentials, bounded retries/timeouts, and parallel submodule generation.
- LiteRT-LM model download/selection/mounting architecture for `.litertlm` packages.
- Cactus and Ollama setup-required routes.
- Playground import and structured lesson rendering.
- Local multiple-choice checking.
- Text answer evaluation through real inference when configured.
- Exact local single/multiple-choice evaluation with explicit multi-select submission.
- `.learn` export/import and printable PDF export.
- Debug logging for generation/edit requests.
- Test coverage across domain, data, AI, app setup, export, samples, widget flows, and native teacher/student product spines.

## Partial Or Risky Areas

- A real OpenRouter text generation/edit/package/playback path is verified, but stress testing is still needed for varied teacher notes, image source attachments, audio source attachments, and structured edit mutations.
- LiteRT-LM plan and submodule generation are verified on Apple silicon macOS with a downloaded local model package and a GPU context of up to 12,288 tokens. Repeated local editing/tutoring and Android/iOS execution remain unverified.
- OpenRouter proves the cloud inference workflow. It does not prove offline inference by itself.
- Cactus and Ollama are route abstractions with setup-required clients, not working local inference implementations.
- Student text evaluation works only when inference is configured.
- Student audio/photo capture and tutor-routing plumbing is implemented, but production-device capture and live photo evaluation remain unverified.
- Teacher image/audio source attachment plumbing exists, but route-level multimodal behavior must be tested with the selected backend.
- PDF export is real, but it is supporting value, not the core product spine.
- WebView/D3/GSAP generated interactive modules are roadmap.
- Hotspot hosting, peer-to-peer model sharing, classroom sync, and institutional features are roadmap.

## Definition Of Done

A feature is done when:

- The action completes through real implementation.
- The app saves or mutates real typed state.
- Export/import preserves the expected course data.
- Validation catches malformed or incomplete output.
- Inference-dependent behavior uses a configured route.
- Missing dependencies produce clear setup guidance.
- Tests cover the important success and failure paths.

If these are not true, the feature is partial.

## Next Priorities

Highest leverage work:

1. Stress test Review Notes with several real teacher-note inputs and fix prompt/schema failures.
2. Stress test AI-assisted edits on generated courses and improve target selection/error handling.
3. Developer ID sign, notarize, and clean-machine test the macOS release.
4. Stress test local LiteRT-LM course generation on macOS and verify the same downloaded-model flow on Android/iOS hardware before making cross-device local-inference claims.
5. Release-gate audio/photo student answers with production-device capture and live evaluation tests.
6. Broaden the core-action accessibility and keyboard pass, then run low-end-device performance profiling.

## Beta Work

For a credible small pilot:

- Reliable generated-course quality across subjects.
- Better setup diagnostics for inference routes.
- Clear teacher-facing recovery from malformed model output.
- Stress-tested course versioning and rollback.
- Production validation for student progress export/share.
- Broader accessibility coverage beyond the completed core-action pass.
- Android-device build and local-model verification.

## Platform Work

For a larger classroom or institutional product:

- Accounts and roles.
- Classrooms, rosters, permissions, and guardians.
- Sync and conflict handling.
- Assignment distribution and collection.
- Grading, analytics, and reporting.
- Admin controls and institution setup.
- Integrations and deployment operations.
- Security, privacy, audit, and support processes.

## Product Feel

Kaiwe should feel like a practical classroom tool. The design should stay warm, local-first, and approachable, but product reliability matters more than visual expansion right now.

The near-term product goal is simple:

> A teacher can create a learning file that gives students structured practice, and the file remains portable, inspectable, and usable without depending on a full cloud platform.

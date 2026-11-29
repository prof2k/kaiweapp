# Kaiwe Product Brief

## Product Summary

Kaiwe is an offline-first learning studio for low-connectivity classrooms. A teacher can turn lesson material into a portable `.learn` course file, inspect and edit that course, export it, and let students open the same course in Playground for structured practice.

The product should be treated as a real learning tool under active development, with planning notes focused on reliability, scope, and roadmap.

## Problem

Many classrooms have to work around unreliable internet, limited individual support, and static curriculum materials. Teachers may have notes, textbook excerpts, or lesson plans, but turning that material into interactive practice for every student is hard.

Kaiwe focuses on a concrete workflow: make useful course files from teacher material, keep those files inspectable, and let students use them without depending on a full cloud learning platform.

## Product Direction

The core idea is a portable curriculum artifact.

A configured AI route can help generate and edit course content, but Kaiwe should keep the final product as typed, validated state. Model output should be parsed into course structures, normalized, validated, and saved only when it is usable. The course file should remain understandable outside a chat session.

## The `.learn` Format

`.learn` is the product spine.

Current implemented shape:

- Zip archive.
- Root `manifest.json`.
- Root `course.json`.
- Optional local assets under `assets/`.
- Deterministic encode/decode through Dart domain models.
- Export/import validation for required files, entrypoint, asset paths, declared asset bytes, ids, and renderable lesson content.

The format currently carries course metadata, lessons, blocks, quiz data, mastery rules, tutor goals, source-material references, icon metadata, and local assets.

Longer term, `.learn` can become a portable curriculum format that supports tutoring, mastery, media, and richer interactive modules.

## Teacher Surface: Studio

Current implemented direction:

- Teacher onboarding and profile selection.
- Studio dashboard with user courses and bundled sample courses.
- Course creation that creates a real structured draft shell.
- Draft editor organized around Add Content, Review Notes, Objectives, Submodules, Settings, and Publish.
- Source intake for typed notes and selected image sources; source assets are persisted into the package.
- Audio source plumbing exists in the source model and attachment path, but route support must be verified per inference backend.
- Review Notes calls the configured inference route to generate a lesson-plan structure and submodule content.
- Teacher review/edit happens against structured course state, not arbitrary loose text.
- AI-assisted editing uses structured edit actions/tool-style responses and applies changes through deterministic mutation code.
- Export supports `.learn` and printable PDF.

Studio should behave like a course authoring tool. Inference can assist the workflow, but the course model remains the source of truth.

## Student Surface: Playground

Current implemented direction:

- Playground lists available packages from the repository.
- Students can import `.learn` files.
- Student course playback renders structured lessons.
- Multiple-choice practice can be checked locally.
- Text answers require a configured inference route for evaluation.
- Audio/photo student answer controls use production capture adapters and configured tutor inference; production-device capture and live photo evaluation remain unverified.
- Lesson progress, unlocked lessons, understood state, and correctness are tracked locally.

The current student surface supports a real learning loop, but it is not yet a complete multimodal tutoring experience.

## AI And Inference

Current implemented routes and behavior:

- OpenRouter route is real when `OPENROUTER_API_KEY` is configured.
- LiteRT-LM local package wiring exists for selected `.litertlm` files, including model selection and runtime initialization code. A downloaded local model package has completed real plan and submodule generation on Apple silicon macOS with a GPU context of up to 12,288 tokens.
- Cactus and Ollama clients currently report setup-required/unavailable states.
- Inference routing is abstracted behind `InferenceClient` implementations.
- Missing inference produces explicit setup errors.
- Course generation and editing require structured model output and validation.

Important caveat: the macOS local smoke proves model loading and text completion, not yet repeated local course generation, editing, tutoring quality, multimodal input, or Android/iOS execution. OpenRouter remains the broadly verified generated-course route.

## Current Product Quality

What is strong:

- Real domain models instead of UI-only state.
- Deterministic `.learn` bundle encoding/decoding.
- Validation before export/import and before accepting generated output.
- Separation between Studio, Playground, data, domain, and AI layers.
- Setup-required behavior where routes are not complete.
- Test coverage across codecs, bundles, repositories, generation, editing, model setup, export, samples, and key widget flows.

What still needs product work:

- Real-model stress testing across varied teacher notes.
- Local LiteRT-LM needs broader course-generation stress testing and Android/iOS verification; macOS model loading and text completion are verified.
- Student text tutoring depends on configured inference.
- Student audio/photo capture and evaluation need production-device and live photo release gates.
- Hotspot hosting, peer-to-peer model sharing, WebView/D3/GSAP generated modules, classroom sync, grading, analytics, and admin controls are roadmap.

## Positioning

The strongest framing is:

> Kaiwe is a portable, AI-native curriculum system for low-connectivity classrooms.

Do not position the current app as a full learning management system. The current wedge is narrower and stronger: one teacher can turn material into a portable course file, inspect it, share it, and let students learn from it without relying on a cloud LMS.

## Long-Term Direction

The broader Kaiwe direction remains:

- More reliable generated-course quality across subjects and grades.
- Fully local tutoring on student devices.
- Teacher-hosted classroom inference.
- Peer-to-peer model distribution.
- Student voice/photo answer capture and evaluation.
- Rich generated interactive modules.
- Multilingual tutoring.
- Classroom management, assignment distribution, grading, analytics, and versioning.

Near term, the priority is to make the teacher-notes -> generated course -> structured edit -> `.learn` export/import -> student practice loop reliable enough to use repeatedly.

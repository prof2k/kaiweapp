# OpenAI Build Week Provenance

Kaiwe predates OpenAI Build Week. The official submission period opened on
July 13, 2026 at 9:00 AM Pacific Time (11:00 AM Central Time), according to the
[official rules](https://openai.devpost.com/rules).

## Correct Git Boundary

OpenAI Build Week work begins **after commit
`672ad2f2cda2851645b089a4c6941e5f0fa497ff` (`672ad2f`)**.

That commit materializes the exact Codex turn-diff tree
`5e97a63c812a62e35ef6ca558cdb770830f7e5f9`, captured on July 13 at
2:58:40 PM Central Time. The commit was created later during provenance
correction, and its message says so explicitly; its tree, rather than its commit
date, is the timestamped pre-implementation evidence.

No repository patch was applied between that checkpoint and the implementation
goal beginning at 3:05:10 PM Central Time. The preceding project turn was on
July 9, so the checkpoint includes the earlier July work as part of the
pre-existing baseline.

## Timestamped Build Week Evidence

- Codex Session ID: `019f4537-62a9-7031-bcf4-2cc669923b94`
- Model: `gpt-5.6-sol`
- Pre-implementation checkpoint: July 13, 2:58:40 PM Central
- Full-scale implementation goal: July 13, 3:05:10 PM Central
- End-of-run checkpoint: July 13, 11:19:50 PM Central
- End-of-run tree: `0ab33af01affba9d4f9fb5265aae03cf41cee37c`

The earlier local marker `d7973ba` pointed at that end-of-run tree. It was
therefore the completed Build Week snapshot, not the baseline, and was removed
from the corrected `main` history.

## Build Week Commits

- `2dda06a` — harden inference and course generation
- `481d9c8` — complete the Studio-to-Playground product spine
- `3cb3ccb` — add native delivery and release gates
- the following documentation commit — record provenance and product notes

The raw implementation delta between the two Codex checkpoints contains 137
changed files, 18,104 insertions, and 1,166 deletions. It includes the app,
tests, native delivery, CI, and release tooling completed during the July 13
run.

To inspect Build Week work:

```sh
git diff 672ad2f..HEAD
git log --oneline 672ad2f..HEAD
```

To inspect only the exact July 13 checkpoint-to-checkpoint delta:

```sh
git diff 5e97a63c812a62e35ef6ca558cdb770830f7e5f9 \
  0ab33af01affba9d4f9fb5265aae03cf41cee37c
```

The Devpost submission should identify the session above through Codex
`/feedback` and describe the existing project separately from these Build Week
extensions.

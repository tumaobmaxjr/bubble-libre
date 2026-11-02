# ADR-0007: A labelled photo corpus gates accuracy

**Status:** Accepted · **Date:** 2026-11-03

## Context

"Accurate on real-world photos" cannot be checked with clean synthetic images alone.

## Decision

- The repo keeps a **corpus**: photos of real, hand-filled BubbleLibre sheets taken on several
  phones under varied conditions (shadow, angle, blur, low light, cheap printing), each with a
  label file holding the true marks.
- Synthetic sheets (rendered, filled and distorted in code) supplement the corpus for unit tests
  but never replace it.
- CI runs the engine over the corpus and reports: bubble accuracy, sheet read rate, flag rate,
  and **silent error rate**. A rise in silent errors fails the build.
- Corpus photos must not contain real student data. Sheets are filled by volunteers with
  made-up names and IDs.

## Consequences

- Every algorithm change is measured, not guessed.
- The corpus needs ongoing contributions, which also gives non-programmers a way to help.

# ADR-0002: Python reference engine first, C++ engine for mobile

**Status:** Accepted · **Date:** 2026-11-03

## Context

The scanning algorithm is the riskiest part of the project and will change a lot early on.
It needs fast iteration, easy visual debugging, and an accuracy harness that runs in CI.
On the phone it must run offline, natively, on both Android and iOS (see ADR-0003).

## Decision

1. The engine is first written in **Python with OpenCV** (`engine/`). It is the
   **reference engine**: it defines correct behaviour, generates sheets, and runs the
   accuracy harness against the corpus (ADR-0007).
2. Once the algorithm is stable (end of milestone M2), it is ported to **C++ with OpenCV**,
   built as a static library for Android (NDK) and iOS, and called from the app via FFI.
3. The C++ engine must produce the same readings as the reference engine on the whole
   corpus. That parity check runs in CI.

## Consequences

- Fast iteration now. The cost is a later port, kept cheap because the pipeline uses only
  OpenCV primitives available in both languages.
- Shipping Python inside the mobile app (Chaquopy, Kivy, BeeWare) was considered and rejected:
  poor iOS support, large binaries, and an awkward camera integration.
- Two implementations must be kept in step. The parity test makes drift visible.

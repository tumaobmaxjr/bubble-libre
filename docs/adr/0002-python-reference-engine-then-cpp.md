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

## Note (2026-11-03): the app's Dart ports

Template parsing, automatic layout, the printable PDF and grading are ported to **Dart** in the
app (`app/lib/sheet/`, `app/lib/data/grade.dart`), each held to parity with the reference
engine by fixtures it writes (`engine/tools/export_app_fixtures.py`,
`engine/tools/export_grade_fixtures.py`). The scanner itself is not ported yet: the app reaches
it through an `Engine` interface filled by a stub, and the scanner port (C++ through FFI, or Dart
on an OpenCV binding, per the v1 app spec) is the next plan.

## Note (2026-11-03): the phone scanner is a Dart port on opencv_dart

The scanner is ported to **Dart on `opencv_dart`** (dartcv4, OpenCV compiled by native-assets
hooks with only `imgcodecs`, `imgproc`, `calib3d`, `aruco`), not to C++ through FFI. Reasons:
one language for the whole app; ArUco and `findHomography` on Android and iOS from one binding;
and the same OpenCV runs on the Linux test host, so the parity check against the reference
engine runs under `flutter test` in CI. Point 3 above still holds: the Dart port must match the
reference engine, and behaviour changes go into Python first.
The engine pins the OpenCV the phone runs (`opencv-python-headless==4.13.0.92`, opencv_dart 2.2.2
reports 4.13.0) so parity holds: OpenCV 5.0 finds different ArUco markers on the same real frame.

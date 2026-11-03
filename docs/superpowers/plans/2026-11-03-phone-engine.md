# Phone Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the app's `StubEngine` with a real on-phone scanner that reads sheets like
`engine/bubblelibre/scan.py`, and capture photos automatically when a sheet is steady and sharp.

**Architecture:** A Dart port of `scan.py` on `opencv_dart` (ADR-0002 allows a Dart port if it passes
the parity check). Pure read logic (thresholds, read rules, retake rules) is ported first and held to
the Python engine with exported fixtures; the image pipeline (markers, alignment, darkness, shifts,
fill scores) is then held to Python on real and synthetic photos. Scanning runs in a background
isolate. Auto-capture is a small pure "gate" fed by marker detection on camera preview frames.

**Tech Stack:** Flutter 3.47.9, `opencv_dart` 2.2.2 (dartcv4, OpenCV built by native-assets hooks),
`camera` 0.12 image stream, Python reference engine for fixtures.

**Spec:** `docs/superpowers/specs/2026-11-03-bubblelibre-v1-app-design.md` (sections "Decided how",
"Left to the builder", "Order of work and quality bars"), ADR-0001, ADR-0002, ADR-0005.

## Global Constraints

- Parity (spec): "A phone response may differ from the reference engine's only by being flagged where
  the reference was not; a different unflagged response, or a missing flag, fails the check."
- Additionally (this plan): the phone may refuse a photo the reference reads (a retake is safe) in at
  most 1 of 10 parity photos; it must refuse every photo the reference refuses.
- `ScanFailure.message` texts are the reference engine's `ScanError` texts, word for word.
- All four corner markers are required (ADR-0001, 2026-11-03); misaligned pages are refused
  (`FAR_SHIFT_MM = 2.0`, `MAX_FAR_FRACTION = 0.1`, ADR-0005).
- Constants are copied from `scan.py`, never re-tuned in Dart: `PX_PER_MM = 8.0`,
  `DETECT_MAX_SIDE = 2400`, `SEARCH_MM = 3.0`, `MAX_FLAGGED_FRACTION = 0.4`, `MIN_RETAKE_FLAGS = 5`,
  `LOW_CONTRAST = 0.4`, `MAX_BOOST = 2.5`. A behaviour change goes into Python first (ADR-0002).
- Offline: no `INTERNET` permission, nothing sent anywhere (ADR-0006). Full photos are never kept:
  only the name crop and flag crops (ADR-0006, `capture.dart` `readAndDelete`).
- `opencv_dart` build modules, in `app/pubspec.yaml` `hooks.user_defines.dartcv4.include_modules`:
  exactly `imgcodecs`, `imgproc`, `calib3d`, `aruco` (ArUco and `findHomography` are off by default).
- UI copy follows the app plan's rules: sentence case, no all-caps, no `·`, no arrows.

## Review Focus

1. A full-resolution phone photo (4000×3000, EXIF-rotated) must read like a small one: Task 3 tests a
   4000×3000 upside-down photo against its label.
2. A sheet of a *different* quiz under the camera must be refused, not read against this quiz's
   template: Task 3 tests "no known template found".
3. Auto-capture must not capture the same sheet twice while the teacher reaches for the next one:
   Task 4 tests that the gate re-arms only after a frame without 4 markers.
4. Two sheets in one photo must be refused like the reference: Task 3's parity set includes a
   stacked-sheets photo.
5. The UI must stay responsive while a 12 MP photo is scanned: Task 5 runs the engine through
   `Isolate.run` and tests that `PhoneEngine.scan` returns a `Future` completed off the UI isolate.

---

### Task 1: opencv_dart in the app, proven on a real frame

**Files:**
- Modify: `app/pubspec.yaml` (dependency `opencv_dart: ^2.2.2`, `hooks.user_defines` block above)
- Modify: `.github/workflows/app.yml` (install `cmake`; cache `app/.dart_tool/hooks_runner/shared`
  keyed on `app/pubspec.lock`, so OpenCV compiles once, not on every run)
- Modify: `docs/adr/0002-python-reference-engine-then-cpp.md` (dated note: the phone engine is a Dart
  port on opencv_dart; reasons: one language, ArUco on Android, iOS and Linux test hosts)
- Create: `app/test/fixtures/photos/` (see Task 3) and `app/test/engine/opencv_smoke_test.dart`

- [ ] **Step 1: Write the test.** `opencv_smoke_test.dart`: decode
  `test/fixtures/photos/real-s02-lamp-f010.jpg` with `cv.imdecode(bytes, cv.IMREAD_GRAYSCALE)`,
  detect `DICT_5X5_1000` markers with `cornerRefinementMethod = 1` (subpixel). Expect ids
  `{4, 254, 502, 752}` and every corner within 0.5 px of the reference:
  `4: [[56.24,187.12],[91.6,184.34],[91.33,220.6],[55.4,223.63]]`,
  `254: [[653.17,137.48],[696.16,133.9],[697.41,174.27],[654.35,177.64]]`,
  `502: [[670.13,1099.16],[714.99,1101.79],[715.47,1146.53],[670.77,1144.02]]`,
  `752: [[46.0,1064.7],[82.7,1067.26],[82.27,1107.55],[45.2,1105.27]]`
  (Python, `detect_markers`, on that fixture file; it is already committed).
  Real frames for later tasks: `/home/max/orca/projects/bubble-libre/corpus/frames/` (900 frames,
  not in git; labels are `corpus/sNN.json`).
- [ ] **Step 2: Run it:** `cd app && flutter test test/engine/opencv_smoke_test.dart`. The first run
  compiles OpenCV (~20–30 min; needs `cmake` on `PATH`). Expected: FAIL before the dependency is
  added, PASS after.
- [ ] **Step 3: Check the Android build still works:** `flutter build apk --debug` succeeds and
  `aapt dump permissions` on the APK shows no `android.permission.INTERNET`.
- [ ] **Step 4: Commit** (`feat(app): opencv_dart with aruco and calib3d, proven on a real frame`).

### Task 2: Read logic, held to Python with exported fixtures

**Files:**
- Create: `engine/tools/export_read_fixtures.py` → `app/test/fixtures/read.json`
- Create: `app/lib/engine/phone/read.dart`
- Test: `app/test/engine/read_parity_test.dart`

**Interfaces:**
- Produces (all in `read.dart`, ports of the same-named `scan.py` functions):
  - `class Thresholds { final double empty, filled, ghost, low, high; }`
  - `Thresholds sheetThresholds(List<double> allScores)`
  - `(Object? value, List<Flag> flags) readQuestion(Question q, List<List<double>> scores, Thresholds th)`
  - `bool needsRetake(List<Flag> flags, int nQuestions)`
  - `bool misaligned(Map<String, (double, double)> shifts)`
  - `Map<String, List<List<double>>> compensateContrast(Map<String, List<List<double>>> scores, Map<String, double> contrast)`
  - `Flag` is the existing class in `lib/engine/engine.dart`.

- [ ] **Step 1: Export fixtures.** The tool builds, with `numpy.random.default_rng(0)`: 300
  `read_question` cases over every read rule of `templates/sample-quiz.json` (scores drawn so that
  about a third land near each threshold), 50 `sheet_thresholds` cases, 30 `needs_retake`, 30
  `misaligned`, 30 `compensate_contrast`; each case stores inputs and the Python output.
- [ ] **Step 2: Write `read_parity_test.dart`:** for every case, the Dart output equals the Python
  output (doubles within `1e-9`; flags compared as `(question, reason, cells, suggestion)`).
- [ ] **Step 3: Run it** — FAIL (no `read.dart`).
- [ ] **Step 4: Port the functions** line by line from `scan.py`, constants from Global Constraints.
- [ ] **Step 5: Run it** — PASS. **Step 6: Commit.**

### Task 3: Image pipeline and `PhoneEngine`, held to Python on photos

**Files:**
- Create: `engine/tools/export_photo_fixtures.py` → `app/test/fixtures/photos/*.jpg` + `*.json`
- Create: `app/lib/engine/phone/pipeline.dart`, `app/lib/engine/phone/phone_engine.dart`
- Test: `app/test/engine/photo_parity_test.dart`

**Interfaces:**
- Consumes: Task 2's `read.dart`; `Template` (`markerIds()`, `markerSquaresMm()`, `questions[].centers`,
  `nameBox`) from `lib/sheet/template.dart`.
- Produces:
  - `pipeline.dart`: `List<(int id, List<Offset> corners)> detectMarkers(cv.Mat gray)`,
    `Template identifyTemplate(List<(int, List<Offset>)> markers, Map<int, Template> templates)`,
    `cv.Mat align(cv.Mat gray, Template t, List<(int, List<Offset>)> markers)`,
    `cv.Mat darknessMap(cv.Mat aligned, double bubbleDiameterMm)`,
    `Map<String, (double, double)> localShifts(cv.Mat dark, Template t)`,
    `Map<String, List<List<double>>> fillScores(cv.Mat dark, Template t, Map<String, (double, double)> shifts)`,
    `Map<String, double> outlineContrast(cv.Mat dark, Template t, Map<String, (double, double)> shifts)`;
    each a port of the same-named `scan.py` function; failures throw `ScanFailure` with the Python text.
  - `phone_engine.dart`: `class PhoneEngine implements Engine` with
    `ScanOutcome scanSync(Uint8List jpeg, Template t)` (the whole `scan.py` `scan()` plus the name crop
    and flag crops as PNG, cropped exactly like `export_app_fixtures.py` `crop_name`/`flag_crop`) and
    `Future<ScanOutcome> scan(Uint8List jpeg, Template t) => Isolate.run(() => scanSync(jpeg, t))`.

- [ ] **Step 1: Export photo fixtures** (≤ 6 MB total). The tool takes the real-frame directory as an
  argument (frames are not in git; make them with `bubblelibre frames corpus/*.mp4 <dir>`) and writes,
  for each photo, `<name>.jpg` and `<name>.json` = Python `ScanResult.to_dict()` or
  `{"error": "<ScanError text>"}`, plus `"label"` (the corpus or synthetic label):
  - 24 real frames: from each of the 15 videos one frame the reference reads, plus 9 it refuses
    (3 corner-out-of-view, 3 misaligned, 3 for any other reason; fill up from the first two kinds if
    there are fewer), all re-encoded at JPEG quality 85;
  - 10 synthetic `--realism hard` photos (sample quiz and 50 A–D, seed 2000), one of them a
    4000×3000 upside-down photo (`rotate180=True`) and one a stacked-sheets photo (the
    `test_markers.py` two-template paste);
  - `real-s02-lamp-f010.jpg`, used by Task 1.
- [ ] **Step 2: Write `photo_parity_test.dart`:** for each fixture photo, run `PhoneEngine.scanSync`
  against the template in the fixture; assert the parity rule from Global Constraints (reference
  refuses → phone throws `ScanFailure` with the same text; reference reads → phone reads, or refuses
  in at most 1 of 10 photos overall; every reference-flagged question is phone-flagged; every
  unflagged phone response equals the reference response). Add: scanning a 50 A–D photo with only the
  sample-quiz template throws `ScanFailure` starting with "no known template found".
- [ ] **Step 3: Run it** — FAIL. **Step 4: Port the pipeline** from `scan.py` (OpenCV calls map 1:1:
  `resize INTER_AREA`, `ArucoDetector`, `findHomography(RANSAC, 4.0)`, `warpPerspective INTER_LINEAR
  borderValue 255`, `morphologyEx MORPH_CLOSE` + `GaussianBlur`, `filter2D CV_32F`). Dispose every `Mat`.
- [ ] **Step 5: Run it** — PASS. If a parity case fails, debug it (systematic-debugging); never widen
  the parity rule or change a constant in Dart only.
- [ ] **Step 6: Commit.**

### Task 4: Auto-capture gate

**Files:**
- Create: `app/lib/engine/phone/capture_gate.dart`
- Create: `engine/tools/export_gate_fixtures.py` → `app/test/fixtures/gate/<video>/fNNN.jpg` (frames
  downscaled to 360×640 grayscale, like a preview frame) + `outcomes.json` (reference result on the
  full frame: `read_ok` | `refused` | `silent_error`)
- Test: `app/test/engine/capture_gate_test.dart`

**Interfaces:**
- Produces: `class FrameInfo { final List<(int, List<Offset>)> markers; final double sharpness; final Size size; }`,
  `FrameInfo analyzeFrame(cv.Mat gray)` (markers via Task 3's `detectMarkers`; sharpness = variance of
  `cv.laplacian(gray, cv.MAT_CV_64F)`), and `class CaptureGate { bool feed(FrameInfo f); String? hint; }`.
- Rules (calibrated on the 2026-11-03 corpus; ADR-0005 note): fire when 4 markers are found in 3
  consecutive frames, no marker corner moved more than 1% of the frame's long side between them, and
  sharpness ≥ 150 in all three. After firing, re-arm only after a frame with fewer than 4 markers.
  `hint`: "Show all four corner squares" (fewer than 4), "Hold still" (moving or blurred), else null.

- [ ] **Step 1: Export gate fixtures** from 3 videos (`s01-…-window`, `s03-…-lamp`, `s04-…-shadow`),
  every frame at 0.5 s.
- [ ] **Step 2: Write tests:** replaying each video's frames, the gate fires at least once per video
  and never on a frame whose outcome is `refused` or `silent_error`; feeding the same steady frame
  10 times fires once; steady, then a 2-marker frame, then steady fires twice.
- [ ] **Step 3: Run** — FAIL. **Step 4: Implement.** **Step 5: Run** — PASS. **Step 6: Commit.**

### Task 5: Camera auto-capture and the real engine in the app

**Files:**
- Modify: `app/lib/engine/capture.dart` (`CaptureSource.capture()` now waits for the gate;
  new `Future<Uint8List> takeNow()` for the shutter; `Stream<String?> get hints`)
- Create: `app/lib/engine/phone/camera_frames.dart`: `cv.Mat grayFromCameraImage(CameraImage img)`
  (Android YUV420: plane 0 respecting `bytesPerRow`; iOS BGRA8888: convert)
- Modify: `app/lib/widgets/camera_pane.dart` (show the gate hint), `app/lib/screens/scan_screen.dart`
  (after each scan, capture the next sheet automatically), `app/lib/screens/key_screen.dart`
  (auto-capture once), `app/lib/app_state.dart` (`engineProvider` → `PhoneEngine()`; remove both
  `shortcut:` comments this resolves)
- Test: `app/test/engine/camera_frames_test.dart`, `app/test/screens/scan_screen_test.dart`,
  `app/integration_test/flow_test.dart`

- [ ] **Step 1: Tests:** `grayFromCameraImage` on a synthetic YUV420 image with `bytesPerRow`
  larger than width returns the Y plane without padding; scan screen with a `FakeCaptureSource`
  whose `capture()` yields two fixture photos in turn adds both students to the list without a tap;
  the hint text appears in the camera pane; the flow test uses `PhoneEngine` on fixture photos
  instead of `StubEngine`; `PhoneEngine.scan` completes for the 4000×3000 fixture while a
  `Timer.periodic(16 ms)` on the test isolate keeps ticking.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement**: `CameraCaptureSource` starts the image stream,
  analyzes at most one frame at a time (drop frames while busy), and on `feed` → true stops the
  stream, takes the picture through `readAndDelete`, and restarts the stream. **Step 4: Run** — PASS
  (`flutter test`, `flutter test integration_test/flow_test.dart`, `flutter analyze`).
- [ ] **Step 5: Build** `flutter build apk --debug` and record its size in the PR.
- [ ] **Step 6: Commit.**

## Not in this plan

- Device testing (camera stream formats, speed on a budget phone): needs a phone; listed in the PR as
  unverified.
- Engine changes. If parity or the gate exposes a reading problem, fix it in Python first (ADR-0002).

# Camera Live Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** A sharper camera, corner squares that follow the sheet, and a guide that matches the picture.
**Architecture:** The gate already analyses 2 frames a second; `CaptureSource` exposes those readings, one pure
function maps frame pixels to the cover-fitted preview, and `CameraPane` paints from it.
**Spec:** `docs/superpowers/specs/2026-12-07-camera-live-design.md` (the owner's answers win); boards beside it.

## Global Constraints
- No new dependency or permission, no INTERNET, English copy only, existing words unchanged. No APK build.
- Silent error, parity difference or gate regression: stop and report; never tune thresholds.

## Review Focus
- One missed read between two good ones must not blink a square (expiry is 1.2 s: 1 s plus frame cadence).
- Two of the same corner in view: no squares filled.
- Frames from a source the screen already replaced must not paint.
- Leaving the camera screen gives rotation back.
- Squares never paint over a card or the hint.

### Task 1: size eval (engine validation step 2)
- [ ] Create `engine/tools/size_eval.py`: `photo_of(t, seed, k, width)` = `fill(hard=True)` + `photograph` in a
  `width` x `width*16/9` photo with the sheet `width/1.08` wide; sets half (seeds 1, 2), 50q (1), 20q (2), 750 each,
  no files written. Test `engine/tests/test_size_eval.py`: photo shape is (3840, 2160, 3) at width 2160, and
  `run(width=1080, n=2)` reports 0 silent errors. Commit.
- [ ] Run widths 720 (today), 1080, 2160. Any silent error: stop.

### Task 2: 3840x2160 parity fixture (step 5)
- [ ] `four_k(sheets)` in `engine/tools/export_photo_fixtures.py`, called by `main()`; write only that fixture.
- [ ] `flutter test test/engine/{photo_parity,read_parity,capture_gate}_test.dart` pass. Commit.

### Task 3: camera source
- [ ] `CaptureSource` gains `Stream<FrameInfo> get seen`, `int get frameTurns`, `Size get previewSize` (portrait).
  `GatedCapture.seen` emits each analysed, non-stale frame. `FakeCaptureSource(seen:, previewSize:)`, turns 0.
- [ ] `ResolutionPreset.ultraHigh`; `preview()` = ClipRect > FittedBox(cover) > SizedBox(previewSize) > CameraPreview.
- [ ] Test in `camera_frames_test.dart`: `seen` emits the analysed frame; `open` is covered by the Realme run. Commit.

### Task 4: mapping
- [ ] `app/lib/widgets/frame_to_view.dart`: `Offset frameToView(Offset p, Size frame, int turns, Size previewAspect, Size view)`
  (rotate clockwise by turns, centre-crop to previewAspect, cover into view). Tests: turns 0 and 1; 9:16 into a tall
  and a wide box; a 4:3 frame with a 16:9 preview. Commit.

### Task 5: squares, targets, portrait
- [ ] `CameraPane.guide` becomes `Template?`; scan and key screens pass the template. Hollow targets keyed
  `target-0..3`, side `markerSizeMm`, inset `markerMarginMm`, scaled by guide width / `widthMm`.
- [ ] `app/lib/widgets/found_corners.dart`: `FoundPainter(quads)` (view coords): outline #5EE39A 3 px when 4, each quad
  grown 4 px, fill #178F55, white 2 px edge, white 2.6 px tick. Pane keeps corner -> quad (frame coords), 1.2 s
  expiry, glide 0.4 s (zero under `disableAnimationsOf`), layer under the top row and card, `ExcludeSemantics`.
- [ ] `CameraPane` holds portrait while mounted (`SystemChrome.setPreferredOrientations`), releases on dispose.
- [ ] Tests `app/test/screens/found_corners_test.dart`: 2 read = 2 painted, 2 targets; duplicate = none; expiry;
  reduced motion jumps, otherwise mid-glide; target size from template; portrait set and released. Commit.
- [ ] Regenerate only changed goldens; `flutter analyze`, `flutter test`, `pytest`. Commit.

---

## Change (2026-12-07): the highest resolution

Overrides the `ultraHigh` and 3840x2160 lines above.

- [x] `atBestPreset(open)` in `capture.dart`: `max`, then `veryHigh`; no retry on a refused permission.
- [x] `frameToView` for a 4:3 preview: upright, preview and frame share their height.
- [x] `size_eval.py --four-three`; parity fixture at 4096x3072.
- [x] Size eval, 0 silent errors at every size. Read % / flag %: 720p 87.1/11.7, 1080p 87.5/12.3, 4096x3072 84.2/15.5,
      4000x3000 83.2/15.6, 8160x6120 (200 photos) 79.5/16.2. Large photos read worse than today's.
- [x] Dart time and memory per photo on the computer, up to 8160x6120.


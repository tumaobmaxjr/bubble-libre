# Camera live: a sharper camera, corner squares that follow the sheet, a guide that matches the picture

**Date:** 2026-12-07 · **Status:** design, for the owner · **Branch:** `camera-live` (on `tester-2026-12-07`)

The owner used the tester build on the Realme (RMX3393) and said:

1. "Why is the camera the app uses ugly? It should be the very best."
2. "The squares in the corners should track the markers, as if reading them, so the user knows the code was read."
3. "The camera square in the corners doesn't match the camera."

Boards, in `2026-12-07-camera-live/` (the camera is dark in both themes, so no dark twins, as `ScanHint.dc.html`),
made by `2026-12-07-camera-live/scripts/gen_boards.py`:

- `CameraLive.dc.html`: before, why it misses, after with 0, 2 and 4 corners read (one sheet per page).
- `CameraLiveHalf.dc.html`: half sheet with 2 and 4 read; scan anywhere with 3 read.
- `CameraLiveStuck.dc.html`: the stuck state, how the squares move, screen reader.

## A. What is wrong today, with evidence

**One preset for everything, and it is 720p.** `capture.dart` opens
`CameraController(back, ResolutionPreset.high, ...)`. In camera_android_camerax 0.7.6+1
(`android_camera_camerax.dart:417-488`) the same `ResolutionSelector` goes to all three CameraX use cases, Preview,
ImageCapture (the photo) and ImageAnalysis (the stream). Per preset (`:1633-1690`):

| Preset | Bound size, aspect | Notes |
|---|---|---|
| `high` (today) | 1280×720, 16:9 | preview, stream and photo all about 720p |
| `veryHigh` | 1920×1080, 16:9 | |
| `ultraHigh` | 3840×2160, 16:9 | |
| `max` | highest available, no aspect (CameraX default 4:3) | prefers resolution over frame rate |

Each preset falls back to the closest lower size, then higher. The plugin cannot set one size for the photo and another for
the stream: there is one selector. CameraX still limits the sizes, though. With Preview, ImageAnalysis (YUV) and
ImageCapture (JPEG) bound together, the camera's guaranteed stream combinations allow the photo at full size but hold
Preview and the YUV stream to the "preview" size (at most the display size and 1080p). So `ultraHigh` should give a 4K
photo with a stream of at most 1080p. **That is the expected behaviour, and it must be measured on the Realme** (step 5 of
the plan below).

Why it looks ugly:

- **Soft.** A 1280×720 picture is scaled up 1.5 times to fill the Realme's 1080-pixel-wide screen.
- **Stretched.** `CameraPreview` (camera 0.12.2, `camera_preview.dart`) is an `AspectRatio`. In the pane's
  `Stack(fit: StackFit.expand)` (`camera_pane.dart`, the `source.preview()` child) it gets tight constraints, so the
  9:16 picture is pulled to the box's shape. The box is the screen minus the 152 dp bar (minus the system bars when the
  app is not edge-to-edge, as on Android 12-14).
  On a 360×800 dp screen with 3-button navigation the box is 360×576 (0.625), so the picture is **11% wider than it
  really is**. With gesture navigation it is about 1-4%. The squares on the sheet look like rectangles.
- **Photos are below the engine's own scale.** The engine straightens the sheet at 8 px/mm (`scan.py` `PX_PER_MM`).
  An A4 sheet across 80% of a 720-pixel-wide portrait photo is about 2.7 px/mm, so the engine scales it up 3 times.
  At 1080p it is about 4.1 px/mm, and at 4K about 8.2 px/mm.

**The guide is not tied to the camera at all.** `_Guide` is laid out in its own box: 16 dp from the sides, 72 dp from the
top and above the tallest hint (`_CameraLayout`). Its four squares are always 16 px, 8 px inside the outline, whatever
the sheet's size. A real corner square is 12 mm, 8 mm in from the edge (`layout.py` `MARKER_SIZE` / `MARKER_MARGIN`).
On an A4 guide 272 px wide that is 15.5 px, 10.4 px in. On a half-sheet guide 334 px wide it is 19 px, 12.7 px in.
Nothing draws what the analysis found. `analyzePreview` returns `FrameInfo.markers` (id and corners, in the
640-long-side frame), and only the gate reads them.

**Frames are not upright.** On Android, the CameraX `ImageProxy` buffer is in sensor orientation (landscape, usually
90° from the portrait screen). `grayFromCameraImage` does not rotate it, so marker corners are in landscape frame
pixels. The app does not lock orientation (no `screenOrientation`, no `setPreferredOrientations`).

**Analysis cost today.** The plugin copies every stream frame, all planes, to Dart at the camera's frame rate
(`_configureImageAnalysis`, `:1398-1474`). `GatedCapture` then drops all but two a second. `Isolate.run` copies the kept
frame once more. `analyzePreview` reduces it to a 640 long side before anything else, so the gate's own work hardly
depends on the camera's size.

**Lens.** `open()` takes the first camera facing back. On CameraX that is normally the main wide camera (id 0), and
vendors usually hide the macro and ultra-wide lenses. Focus is CameraX's default continuous autofocus. The app never
calls `setFocusMode` or `setFocusPoint`.

## B. Camera quality: the recommendation

1. **`ResolutionPreset.ultraHigh`**, one line in `CameraCaptureSource.open()`. The photo is about 4K, at the engine's
   8 px/mm. Preview and stream stay 16:9, so all three are the same shape, which the square mapping needs. CameraX
   should hold the stream at 1080p or less (see A). If it does not, or the screen judders, use **`veryHigh`**: 1080p for
   all three, still 1.5 times sharper than today.
   Not `max`: on the Realme's 50 MP sensor it means a 12.5 MP or larger photo, about 37 MB to decode in colour, and a
   preview that may drop frames, for detail the engine throws away (marker search runs at 2400 px, `detectMaxSide`).
2. **Show the picture without stretching it** ("cover", section C). This and the sharper preview are what the owner will
   see.
3. **Focus:** keep continuous autofocus, and add no tap-to-focus (open question 2).
4. **Lens:** keep the first back camera. Log `availableCameras()` on the Realme once, to confirm it is the main 50 MP one.
5. **Cost on a mid-range phone.**
   - The stream at 1080p is about 3 MB a frame copied to Dart (about 90 MB/s at 30 fps). That is about twice today's,
     and it happens whatever the gate does.
   - The two analysed frames a second are about 2 ms more each for the copy and the reduction to 640.
   - The photo is a 4K JPEG of about 2-4 MB. Decoding it takes about 25 MB in colour plus 8 MB in grey, once per photo.
     Straightening is the same as today: the output size is fixed by the template.
   - Measure all of these in profile mode on the Realme before merging.

### Engine validation (0 silent errors stays the rule)

The real corpus (ADR-0007, 900 frames) is **720p video**: no real photo at the new size has ever been read. Synthetic
sheets are rendered at 300 dpi, so large photos are covered only synthetically.

1. `engine/.venv/bin/pytest`, unchanged (sanity).
2. Synthetic hard evals (`bubblelibre synth --realism hard` + `eval`): the 3,000-photo half-sheet and format-1 sets, with
   the photos resized so the sheet spans what a 4K and a 1080p photo give (about 2,000 and 1,000 px wide). This needs a
   resize option in synth or eval. Must be 0 silent errors.
3. **New real photos:** the 5-sheet photo kit shot as stills on the Realme with the new build, about 60-100 photos (window,
   lamp, shadow, tilt), then labelled and evaluated. Must be 0 silent errors; report the read rate next to 720p's 51.8%.
4. Gate: record preview videos at the new stream size, run `tools/export_gate_fixtures.py` (it still reduces to
   360×640), then `capture_gate_test.dart`. A sharper source raises the Laplacian, so check `minSharpness` 150 still holds
   back blurry frames, and that s04-shadow still never fires.
5. Dart parity: one 3840×2160 photo fixture through `export_photo_fixtures.py`, then `photo_parity_test.dart` and
   `read_parity_test.dart`.
6. On the Realme, log the preview size, the `CameraImage` width and height, and the photo's size. Profile the UI with the
   stream running, and time a scan before and after.

**What blocks the change:** any silent error in 2, 3 or 5; a parity difference; a stream above 1080p that makes the UI
judder (then use `veryHigh` and run 2-5 again); or a scan clearly slower than today.

## C. Corner squares that follow the sheet (and item 3)

**What the teacher sees** (boards):

- **Not read:** the guide as today, but its four corner squares are **hollow** white squares (today: filled), placed and
  sized from the sheet's own corner squares (12 mm, 8 mm in), so a sheet that fills the guide lands on them.
- **Read:** a **filled square with a white edge and a white tick**, snapped onto the real marker (its four corners, so it
  tilts with the sheet), and that corner's hollow target goes. Hollow versus filled with a tick is the sign; the green
  (`#178F55`, tick 4.6:1) only adds to it.
- **All four read:** a green outline joins the four markers' outer corners. The guide stays.
- **Two of the same marker** (an uncut page or two sheets): no squares are filled. The hint already says "Cut the sheet in
  half first" or "Show one sheet at a time".
- **Words do not change:** the hint line, the stuck hint "Too dark or blurry. Tap the button to take it.", "Got it",
  "Ready", the Saved card and its flight (it still starts from the guide's outline).
- **Motion:** a square moves to each new reading in 0.4 s. With reduced motion (`MediaQuery.disableAnimationsOf`) it
  jumps. A corner not read again for 1 s goes back to hollow, which hides the gate's 4-3-4 flicker. The squares are
  `ExcludeSemantics`, as the guide is today: the hint pill stays the only thing read out.
- **Every guide:** one per page and quarter sheet (A4 shape), half sheet (wide guide), and scan anywhere (the brackets stay,
  with no targets, and read corners still get filled squares).

**How (smallest change):**

1. `GatedCapture` adds each `FrameInfo` it analyses to a broadcast stream. `CaptureSource` gains
   `Stream<FrameInfo> get seen` and `int get frameTurns`: the quarter turns from frame to upright screen,
   `sensorOrientation ~/ 90` for the back camera in portrait. `FakeCaptureSource` gets a settable stream for tests.
2. One pure function, unit-tested, `Offset frameToView(Offset p, Size frame, int turns, Size previewAspect, Size view)`:
   - rotate the point by `turns`;
   - centre-crop the frame to the preview's aspect (they are both centre crops of the sensor, and are equal when both are
     16:9);
   - scale with "cover" into the view: `k = max(view.w/fw, view.h/fh)`, then centre.
3. Item 3: `preview()` becomes `ClipRect(FittedBox(fit: BoxFit.cover, child: SizedBox(portrait previewSize,
   child: CameraPreview(c))))`. The picture keeps its shape; on a tall phone a sliver of the sides is cropped (about 5%,
   open question 6). The preview and the squares then use the same cover maths, so they line up by construction.
4. In the pane, one `CustomPaint` over the whole camera `Stack`, in the preview's coordinates (not inside the guide's
   `SafeArea` layout). It paints the found squares and, with all four, the outline. A marker's corner is `id ~/ markerBlock`
   (0 TL, 1 TR, 2 BR, 3 BL), so the guide is told which corners are read and hides those hollow targets.
5. `CameraPane.guide` becomes the `Template?` (it is `t.widthMm / t.heightMm` today, from `scan_screen.dart` and
   `key_screen.dart`), so the targets use `markerMarginMm`, `markerSizeMm` and `widthMm`. `null` is still scan anywhere.
6. Tests: `frameToView` (turns 0 and 1, 16:9 into a tall and a wide box, a 4:3 frame into 16:9); a pane widget test with a
   fake `seen` stream: 2 corners give 2 filled and 2 hollow, a duplicate id gives none filled, reduced motion gives no
   animation; goldens for the camera pane's states regenerated.

No new dependency, no new permission, offline, English only. The app copy does not change.

**What changes for users** (CLAUDE.md "Website"): the camera screen looks different, so after it ships, open an issue in
`bubblelibre-website` naming the scan-screen goldens.

## Open questions for the owner

1. **Lock the scan screens to portrait?** That is the simplest. Otherwise the squares must also follow the phone's
   rotation.
2. **Tap to focus?** Recommended: no for now. The camera focuses by itself; the stuck hint already offers the button.
3. **Green for "read"**, with a tick and fill as the main sign: OK?
4. **The squares follow about half a second behind** while the phone moves, because the camera is read twice a second.
   When the phone is still they sit exactly on the markers. OK, or read four times a second for the squares only (more
   battery)?
5. **New test photos:** about 60-100 photos of the filled kit sheets, taken with the new build on the Realme, are needed
   before the sharper camera can ship (0 silent errors rule). Can you take them?
6. **Cover crop:** to stop the stretch, a thin strip at the picture's left and right edges is not shown (the photo still
   has it). OK?

## Owner's answers (2026-12-07)

1. **Portrait:** the scan screens always stay upright.
2. **Speed:** the squares follow the sheet twice a second (about 0.5 s behind while moving).
3. **Test photos:** computer tests only. No new real photos from the owner's phone (validation step 3 is dropped). The
   owner will judge by eye that the camera looks its best. The resolution is not shown in the app.
4. **Preview:** fill the screen (cover), cutting a thin strip off the sides on screen only; the photo is not cut.
5. **Tap-to-focus:** none (the recommendation stands). **Read sign:** filled square with a white tick, green as an extra.

Validation then is steps 1, 2 and 5, plus step 4 with the existing gate fixtures, and step 6 done by the coordinator on
the Realme over adb (sizes logged, a profile run, a scan timed).

**Decision, changed later on 2026-12-07** ("use whatever the phone can do, the highest, only that"): the preset is
`ResolutionPreset.max`, with `veryHigh` only if `max` does not open. This replaces the `ultraHigh` recommendation in B.
The Realme RMX3393 (measured, `dumpsys media.camera`) then takes 4096×3072 (4:3); it exposes no 50 MP mode. The
preview is no longer 16:9. Step 2 runs at 4:3 sizes (4096×3072, 4000×3000, 8160×6120 for other phones) and step 5 uses
a 4096×3072 photo. Still to measure on the Realme (step 6): the frame stream's size. With three use cases CameraX should
hold it to the preview size (about 1440×1080). The plugin has one selector for all three, so a larger stream cannot be
fixed from the app; the fallback would be `veryHigh`.

# Camera off: implementation plan

> **For agentic workers:** one Sonnet builder, as a supervised Orca worker, and an Opus review. Steps use `- [ ]`.
> Work test first (superpowers `test-driven-development`): write the failing test, see it fail, then make it pass.

**Goal:** no camera screen is ever black or silent.
- A denied, missing or failing camera shows one plain line and at most one button, inside `CameraPane`.
- Allow camera, Open settings and Try again do what they say.
- When the teacher comes back from settings with the camera allowed, the camera starts on the same screen.

**Architecture:**
- No schema change, no new package, no new permission, no INTERNET.
- Two methods on the existing `bubblelibre/app` channel in `MainActivity.kt`.
- `capture.dart`:
  - `enum CameraOff` and `cameraOff(error)`;
  - `CaptureSource.broken`;
  - `FakeCaptureSource.fail()`.
- `CameraPane`:
  - the camera-off state;
  - a required `onRetry`;
  - an `AppLifecycleListener`.
- `ScanScreen` and the key camera (`key_screen.dart`) each get an `_open()` that `onRetry` calls.

**Spec:** `docs/superpowers/specs/2026-12-06-camera-denied-design.md`. Its boards are `CameraDenied` and
`CameraDeniedDark` in `docs/superpowers/specs/2026-12-06-camera-denied/`. The § numbers below refer to the spec. Copy
§3 exactly.

**Run:** from `app/`, run `~/development/flutter/bin/flutter test <path>`. Always export these first:
`PATH=$HOME/Android/Sdk/cmake/3.22.1/bin:$PATH JAVA_HOME=~/development/jdk-21 CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2`.
Branch: `camera-denied`.

## Global Constraints

- **Offline.** `AndroidManifest.xml` is unchanged. `offline_test.dart` passes unchanged.
- **0 silent errors.** Every `catch` either shows a line or is the documented "no state shown" case (§2.6). The
  engine's or plugin's own text never reaches the screen.
- **English, plain words.** Targets are 48 dp. Every button has a TalkBack label, which is its text.
- **Camera colours only** inside the pane. It must look the same in both themes.

## Task 1: the channel, `cameraOff`, and `broken`

**Files:**
- `app/android/app/src/main/kotlin/org/bubblelibre/bubblelibre/MainActivity.kt`
- `app/lib/engine/capture.dart`
- `app/test/engine/camera_off_test.dart` (new)

- [ ] **Test first, `cameraOff`.** `cameraOff(Object error)` returns a `Future<CameraOff>`. Write one test per row of
  §2.2:
  - `CameraException('CameraAccessDenied')`, with the mock channel answering `"ask"`: `ask`.
  - The same, answering `"settings"`: `settings`.
  - The same, answering `"allowed"`: `settings`.
  - The same, with the channel throwing `PlatformException`: `settings`.
  - The same, with no handler (`MissingPluginException`): `settings`.
  - `CameraAccessDeniedWithoutPrompt`: `settings`, and the channel is not called.
  - `CameraAccessRestricted`: `settings`, and the channel is not called.
  - `CameraException('noCamera')`: `noCamera`.
  - `CameraPermissionsRequestOngoing`, `cameraNotFound`, `StateError('x')` and `Exception()`: `failed` each.

  Mock the channel with `TestDefaultBinaryMessengerBinding…setMockMethodCallHandler`, as `feedback_test.dart` does.
- [ ] **Test first, `broken`.**
  - A `FakeCaptureSource` whose `fail()` is called completes `broken` with an error. Without `fail()`, it never
    completes (`pump` and check).
  - For `CameraCaptureSource`: construct it (`@visibleForTesting`) around a controller whose value can be set. Setting
    `CameraValue.uninitialized(…).copyWith(errorDescription: 'x')` completes `broken` with an error. If the camera
    package makes the constructor impossible to fake, use a `ValueNotifier<CameraValue>`. Keep the listener logic in one
    small static that takes the notifier, and test that.
- [ ] Implement in `capture.dart`:
  - `enum CameraOff { ask, settings, noCamera, failed }`.
  - `cameraOff`.
  - `Future<String?> cameraPermission()`, which returns null on any failure, and
    `Future<void> openAppSettings()`, which throws on failure. Both use `const MethodChannel('bubblelibre/app')`.
  - `Future<void> get broken` on `CaptureSource`, `CameraCaptureSource` and `FakeCaptureSource`, with
    `FakeCaptureSource.fail()`.
  - In `CameraCaptureSource`, the controller listener completes a `Completer<void>` once, with
    `CameraException('cameraError', value.errorDescription)`. It is removed in `dispose`.
- [ ] Implement `MainActivity.kt`. In the `bubblelibre/app` handler, use a `when (call.method)` with `"version"`
  (unchanged), `"cameraPermission"` and `"openSettings"` (exactly §2.7), and `else -> result.notImplemented()`. The
  imports are `android.Manifest`, `android.content.Intent`, `android.content.ActivityNotFoundException`,
  `android.content.pm.PackageManager`, `android.net.Uri` and `android.provider.Settings`.
- [ ] Run `flutter test test/engine/` and `flutter build apk --debug`. The build is the Kotlin compile check. Both must
  be green.
- [ ] Commit: `feat(app): camera permission and app settings on the app channel; CaptureSource.broken (camera-denied Task 1)`.

## Task 2: the camera-off state in `CameraPane`, retry, and resume

**Files:**
- `app/lib/widgets/camera_pane.dart`
- `app/lib/screens/scan_screen.dart`
- `app/lib/screens/key_screen.dart`
- `app/test/screens/camera_off_test.dart` (new)
- `app/test/screens/scan_failure_test.dart`
- `app/test/screens/key_before_print_test.dart`
- the goldens

- [ ] **Test first** (`camera_off_test.dart`), all on `ScanScreen(quizId, classListId)` seeded like `scan_failure_test`.
  The capture provider is a counter closure. It throws `CameraException(code, 'x')` while a `codes` list has items,
  then returns a `FakeCaptureSource`.
  - Each kind shows its §3 line and button:
    - `ask`: Allow camera.
    - `settings`: Open settings.
    - `failed`: Try again.
    - `noCamera`: no `FilledButton`/`TextButton` in the pane.
  - In every kind: `find.byKey(Key('sheet-guide'))` finds nothing, "Hold the phone over the sheet" finds nothing, and
    the "Scan sheet" semantics node is not enabled.
  - **Allow camera:** tapping it calls the provider a 2nd time. With a good source the next time, the hint "Hold the
    phone over the sheet" shows and the guide is back.
  - **Open settings:** tapping it sends `openSettings` to the mock channel. With the channel throwing, the line becomes
    the "Couldn't open settings…" copy.
  - **Resume:** in `settings` with the channel answering `"allowed"`,
    `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed)` reopens (count + 1). With `"ask"` or
    `"settings"`, it does not.
  - **Resume in `failed`:** it reopens. In `noCamera` it does not.
  - **`fail()` on an open fake:** the `failed` state shows, and the torch and shutter are disabled.
  - **The old loop stops:** after Try again, the first fake's `retakes` list stops growing.
  - **TalkBack:** the state's semantics node has `isLiveRegion`, and `expectGuidelines(tester)` passes.
  - **The key camera:** `ask` shows on the key camera (open it as `key_before_print_test` does, through
    "Scan a key sheet"), and `_cardTitle` finds nothing. Allow camera reopens.
- [ ] Update the two existing tests to the `failed` line: `scan_failure_test` "a camera that will not open…" and
  `key_before_print_test` "a camera that does not open…". Keep their "no exception text" checks.
- [ ] Implement `CameraPane` (§2.1, §2.5, §2.6):
  - Add a `required VoidCallback onRetry` parameter.
  - State: `CameraOff? _off`, `bool _settingsFailed`, and an `AppLifecycleListener` created in `initState` and
    disposed in `dispose`.
  - `_watch(future)` runs `future.then((s) => s.broken).catchError(...)`. In the error handler, map the error with
    `cameraOff(e)`. Apply it only if the pane is still mounted and still showing the same `widget.source`.
    Call `_watch` from `initState` and from `didUpdateWidget` when `source` changes. On a change, also reset `_off`,
    `_settingsFailed` and `_torch`.
  - While `_off != null`, the stack shows only the dark fill, the top row and a `_CameraOffState` centred in the
    camera box, inside a `SingleChildScrollView`. The torch's `onPressed` and the shutter's `onTap` are null. The
    shutter is drawn at `white38` and its `Semantics` gets `enabled: false`.
  - Remove the old `snap.hasError` pill line. The FutureBuilder now only gives the preview.
- [ ] **Scan screen.**
  - Move the `_source ??=` line into `void _open()`:

    ```dart
    _source?.then((s) => s.dispose(), onError: (_) {});
    final f = _source = ref.read(captureProvider)();
    f.then(...autoScan..., onError: (_) {});
    f.then(_tellGate, onError: (_) {});
    ```

    In `autoScan`, use `active: () => mounted && identical(f, _source)`.
  - `build` calls `_open()` once, when `_source == null` and the class is known, as `_source ??=` does today. Keep
    the class picker path working.
  - Pass `onRetry: () => setState(_open)`.
- [ ] **Key camera.** `late final _source` becomes `late Future<CaptureSource> _source`, with the same `_open()`
  (dispose the old source, open, multiUpIds, `autoScan` with `identical`). `_explain = false` stays on the error path.
  Pass `onRetry`.
- [ ] **Goldens** (390 × 672, `pumpScreen`):
  - `camera_off_ask` and `camera_off_ask_dark`;
  - `camera_off_settings`, `camera_off_failed` and `camera_off_none`;
  - `key_camera_off`;
  - `camera_off_settings_big_text` (textScale 2: the button must be fully in view).

  Compare each with the board frames. Same layout, line and button. The board's glyph is a sketch; use
  `BoardIcons`' closest, or add `cameraOff` to `board_icons.dart` in its stroke style. Every existing golden must
  still pass unchanged, because no current golden shows a camera error.
- [ ] Run the whole suite. Then commit:
  `feat(app): a camera that is off says why and offers one way out; resumes from settings (camera-denied Task 2)`.

## Manual check on the Realme

Do this after both tasks, on a debug or release build.

- [ ] **Fresh install, then Scan.** The dialog shows. Tap "Don't allow". The `ask` state shows, with no guide and the
  shutter dimmed.
- [ ] **Tap Allow camera.** The dialog shows again. Tap "Don't allow". The state changes to `settings`, because
  Android 11+ won't ask a third time.
- [ ] **Tap Open settings.** BubbleLibre's App info opens. Go to Permissions → Camera → Allow. Press Back. The camera
  starts on the Scan screen. The counter and the visit's saved sheets are unchanged.
- [ ] **Deny again from App info, then return.** Android kills the process, and the app starts at Home. Open Scan: the
  dialog shows (row 3 of the spec's table).
- [ ] **Dismiss the dialog with Back.** Note which state shows (expected: `settings`). Both buttons must lead to a
  working camera.
- [ ] **Open the camera in another app** (e.g. a video call), switch to BubbleLibre and open Scan. Expected: the
  `failed` state, not a black screen. Close the other app and come back: the camera starts by itself. Also try
  Try again.
- [ ] **ColorOS's privacy toggle.** Pull down the quick settings and turn Camera access off, if the Realme has it.
  Open Scan, and record what shows. It must be one of the four states, never black.
- [ ] **The key camera.** New quiz → Answer key → Scan a key sheet → Create and print, with the camera denied. The
  `ask` state shows with no key card. Back returns to the key screen.
- [ ] **TalkBack on.** The line is read when the state appears. Each button reads its label, and the shutter reads
  "Scan sheet, disabled".
- [ ] **Display size and font size at largest.** The button is reachable.

## After merge

Per CLAUDE.md, open an issue in `tumaobmaxjr/bubblelibre-website` for `sync-with-app`. The camera permission now has
an in-app "Allow camera / Open settings" path. The goldens touched are the new `camera_off_*` and `key_camera_off`,
and no existing golden changed. The coordinator does this; the worker does not post.

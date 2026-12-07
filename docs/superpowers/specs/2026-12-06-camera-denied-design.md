# Camera off: design

The question: what does a teacher see when Android won't give BubbleLibre the camera? That covers "Don't allow" on
the permission dialog, "Don't ask again", or the camera turned off later in system settings. The screens are Scan, the
key camera, and anything else that shows a `CameraPane`. And what should they see instead? The hard rule: 0 silent
errors.

Boards: `2026-12-06-camera-denied/CameraDenied.dc.html` and `CameraDeniedDark.dc.html` (390 × 5852 each). The
dark twin shows the same frames on the dark board. The camera is drawn in camera colours, so it looks the same in both
themes, as in `ScanGuide`.

## 1. What happens today (evidence)

The camera opens in `CameraCaptureSource.open()` (`app/lib/engine/capture.dart`). It calls `availableCameras()`, then
`controller.initialize()`. On Android the camera plugin is `camera_android_camerax` 0.7.6+1, and `initialize()` asks
for the permission first (`android_camera_camerax.dart:381`, `CameraPermissionsManager.java`).

| What the teacher does | What the plugin does | What the teacher sees today |
|---|---|---|
| "Don't allow" on the first dialog | `CameraException('CameraAccessDenied')` from `initialize()` | `CameraPane`'s `FutureBuilder` has an error. The hint pill says: "The camera didn't open. Check that this app may use the camera in your phone's settings, then try again." There is no button. The only way to "try again" is to leave the screen and open it again. The sheet guide still draws over the black, and the shutter still looks white (`busy` is false) but does nothing. |
| "Don't ask again", or a 2nd "Don't allow" on Android 11+ | Android answers no **without showing its dialog**. Same code, `CameraAccessDenied`. The plugin can't tell the two apart (`CameraPermissionsManager.java:114`). | The same pill. Leaving and coming back never shows a dialog again, so "then try again" never works. The teacher has to find App info → Permissions by themselves. |
| Camera turned off later in system settings | Android kills the app's process when a permission is revoked. | The app starts again from Home. The next Scan shows the dialog again, so this is the first row. |
| Another app holds the camera; too many cameras open; Do Not Disturb; device policy; camera fault | `initialize()` **succeeds**. CameraX binds and sends `CameraInitializedEvent` whatever state the camera is in (`android_camera_camerax.dart:490-520`). The fault arrives later as a `CameraErrorEvent` (`:1552-1590`) and lands in `controller.value.errorDescription` (`camera_controller.dart:359`). | **Silent.** `CameraCaptureSource` never reads `errorDescription`. The screen is black, with the guide and "Hold the phone over the sheet". The shutter is live: tapping it fails in `takePicture` and shows "Could not read this photo. Retake it with the whole sheet in view." That blames the photo. **This breaks the hard rule.** |
| No camera at all | `open()` throws `CameraException('noCamera')` | The same generic pill. |

`CameraAccessDeniedWithoutPrompt` and `CameraAccessRestricted` come only from `camera_avfoundation` (iOS). On Android
the only permission code is `CameraAccessDenied` (plus `CameraPermissionsRequestOngoing` when a request is already
open). So the app has to ask Android itself whether a prompt is still possible. That is
`shouldShowRequestPermissionRationale`, through the existing `bubblelibre/app` channel.

There is also a smaller gap. The error pill only shows when the pane has no `card` and no `banner`. Today both screens
happen to clear those on an error: the key screen sets `_explain = false`, and the shutter is disabled, so no banner
appears. Nothing guarantees it, though.

## 2. Decisions

1. **One "camera off" state, inside `CameraPane`.** Both screens get it for free.
   - The guide, the hint, the banner and any card are hidden.
   - The torch and shutter are dimmed and do nothing. The shutter is drawn at `white38` and its `Semantics` has
     `enabled: false`, so TalkBack reads "Scan sheet, disabled".
   - The top row (X, back, counter) stays, so the teacher can always leave.
   - Centred in the camera box: a 64 dp camera-off glyph (decorative, excluded from semantics), one line, and at most
     one button.
   - The button is the light pill of the "ready" hint: `Palette.light.paper` background, `Palette.light.ink` text,
     48 high, radius 24.
   - The text is white, 17, w700. All of it is camera colours, so it looks the same in both themes.
   - The block scrolls at big text.
2. **Four kinds,** `enum CameraOff { ask, settings, noCamera, failed }` in `capture.dart`. They come from the error by
   `cameraOff(error)`:

   | Error | Native `cameraPermission` | Kind |
   |---|---|---|
   | `CameraException('CameraAccessDenied')` | `"ask"` | `ask` |
   | `CameraException('CameraAccessDenied')` | `"settings"`, `"allowed"`¹, or the channel fails | `settings` |
   | `CameraAccessDeniedWithoutPrompt`, `CameraAccessRestricted` (iOS) | not asked | `settings` |
   | `CameraException('noCamera')` (ours) | not asked | `noCamera` |
   | anything else: other `CameraException`s, a camera error after opening, any other throwable | not asked | `failed` |

   ¹ "allowed" right after a denial is a race. Open settings is still right: the teacher comes back and the resume
   check opens the camera.
3. **Faults after opening are errors too.** `CaptureSource` gains `Future<void> get broken`. It completes with an error
   the first time the camera reports one:
   - `CameraCaptureSource`: a listener on the controller, the first time `value.hasError` is true.
   - `FakeCaptureSource`: never, unless a test calls `fail()`.

   The pane watches `source.then((s) => s.broken)`. That single chain catches both a failed open and a later fault.
4. **The buttons.**
   - **Allow camera** (`ask`) calls `onRetry`. Opening the camera again asks Android again.
   - **Open settings** (`settings`) calls the channel's `openSettings`. If that throws (a `PlatformException`, or a
     `MissingPluginException` on iOS or in tests), the line changes in place to the "Couldn't open settings" copy. It
     is never a silent tap.
   - **Try again** (`failed`) calls `onRetry`.
   - **No camera** has no button.
5. **Retry is the screen's job.** `CameraPane` gets a new required `VoidCallback onRetry`. Each screen moves its
   camera opening into `_open()`. `_open()` disposes the old source, sets a new `_source` future, and wires `autoScan`
   (and `_tellGate` on Scan) to it.
   - `autoScan`'s `active` becomes `mounted && identical(future, _source)`. Then the old loop stops on the old source.
   - `ScanScreen._source ??=` in `build` becomes `_open()` in `initState`, or at the class pick.
   - On the key screen, `late final _source` becomes a plain field.
   - When `widget.source` changes, the pane resets: no kind, torch off, and it watches the new future.
6. **Coming back to the app.** The pane holds an `AppLifecycleListener(onResume: …)`:
   - `ask` or `settings`: ask the channel's `cameraPermission`. Retry only if it says `"allowed"`.
   - `failed`: retry (the teacher may have closed the other app).
   - `noCamera`, or no state shown: nothing.

   This cannot loop. The permission dialog itself pauses and resumes the activity, but a retry clears the kind first,
   so that resume finds no state and does nothing. Retrying `failed` shows no system UI, so it causes no resume.
7. **The native side: two methods on the existing `bubblelibre/app` channel** in `MainActivity.kt`. No new package,
   no new permission, no INTERNET.
   - `cameraPermission` returns one of three strings:
     - `"allowed"` when the activity's own `checkSelfPermission(Manifest.permission.CAMERA)` is granted;
     - else `"ask"` when `shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)`;
     - else `"settings"`.
     Both are API 23. `flutter.minSdkVersion` is 24, so no version guard is needed.
   - `openSettings` starts
     `Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))`. It returns
     null. On `ActivityNotFoundException` it calls `result.error("openSettings", …)`.
8. **iOS is out of scope.** The app ships on Android. On iOS the channel is missing:
   - `CameraAccessDenied` maps to `settings`, and Open settings shows the fallback line.
   - The two iOS-only codes map to `settings` too.

   Nothing on iOS is silent. It just does less.

## 3. Copy

| State | Line | Button |
|---|---|---|
| `ask` | BubbleLibre needs the camera to scan sheets. | Allow camera |
| `settings` | BubbleLibre needs the camera to scan sheets. In Settings, tap Permissions, then Camera, and allow it. | Open settings |
| `settings`, after Open settings failed | Couldn't open settings. Open your phone's Settings, then Apps, then BubbleLibre, then Permissions. | Open settings |
| `failed` | The camera didn't start. If another app is using it, close that app, then tap Try again. | Try again |
| `noCamera` | BubbleLibre can't find a camera on this phone, so it can't scan sheets. | none |

These replace the old pill line "The camera didn't open. Check that this app may use the camera…", which is removed.
The line and the button form one `Semantics(container: true, liveRegion: true)`, so TalkBack reads the line when the
state appears. Each button's label is its text.

## 4. Edge cases

- **Dialog dismissed** (back, or a tap outside). Android 11+ reports a denial, but the rationale is still false, so
  the kind is `settings`. Open settings still works. Allow camera would also have worked, but the app can't tell these
  cases apart. This is acceptable.
- **A double tap on Allow camera.** The first tap clears the state, so the button is gone before a second tap lands.
  `CameraPermissionsRequestOngoing` would map to `failed` (Try again). Only one camera screen is ever open
  (`ScanScreen.open`).
- **Revoked in settings while the app is open.** Android kills the process, so there is no in-app state to handle.
  The next open asks with the dialog.
- **"Only this time" permission** (Android 11+). Android revokes it after a while in the background, which also kills
  the process. Same as above.
- **The camera fails mid-stack on Scan.** The `failed` state appears. Sheets already saved stay saved, and an open card
  is hidden, not answered. After Try again, the flow's card shows again, because `_flow` is untouched.
- **The key screen.** The "Scan the key sheet" card is hidden by the pane while the camera is off, so the screen's own
  `_explain = false` on error stays only as a fallback. Back returns to the key screen (Type in answers).
- **The torch was on when the camera broke.** The pane resets `_torch` with the source. The dispose rule ("the light
  must not outlive the screen") still holds.
- **Big text (2.0).** The state block scrolls inside the camera box. The button is never clipped (golden at
  `textScale 2`).
- **Out of scope.** Today the app does not stop the camera on pause and start it again on resume. CameraX binds to the
  lifecycle itself. That is unchanged here.

## 5. Tests (TDD, the builder writes them first)

`FakeCaptureSource` gains `fail()`, which completes `broken` with an error. Tests use a provider that throws
`CameraException(code, 'x')` for each code. A mock `bubblelibre/app` channel answers `cameraPermission` and records
`openSettings`.

- **Unit, `cameraOff`:** every row of the table in §2.2, including a channel that throws `MissingPluginException` and
  a `StateError`.
- **Unit, `CameraCaptureSource.broken`:** a controller value with `errorDescription` set completes `broken` with an
  error. A `CameraController` subclass or fake value notifier is enough.
- **Widget, Scan (`camera_off_test.dart`):**
  - Each kind shows its exact line and button, with no `sheet-guide` and no hint.
  - The shutter is disabled (semantics `isEnabled: false`).
  - **Allow camera:** the provider is called again. With a good fake the next time, "Hold the phone over the sheet"
    shows.
  - **Open settings:** the channel receives `openSettings`.
  - **When `openSettings` throws,** the "Couldn't open settings" line shows.
  - **Resume:** a resume (`tester.binding.handleAppLifecycleStateChanged`) with `"allowed"` reopens the camera. With
    `"ask"` it does not, and the provider count is unchanged.
  - **Resume in `failed`:** it reopens.
  - **A broken source:** `fail()` after opening shows `failed`, and the shutter turns off.
  - **The old loop stops:** after a retry, the old fake's `capture` is not called again.
  - **Semantics:** the state is a live region, and `expectGuidelines` passes (48 dp targets, contrast, labels).
- **Widget, key camera:** `ask` shows on the key camera with no "Scan the key sheet" card. Allow camera reopens.
- **Existing tests to update:**
  - `scan_failure_test.dart`: "a camera that will not open…" (a `StateError`) now expects the `failed` line, and
    still no exception text.
  - `key_before_print_test.dart`: "a camera that does not open…" (an `Exception`) now expects the `failed` line.
- **Goldens:**
  - `camera_off_ask` and `camera_off_ask_dark`, to show the theme makes no difference.
  - `camera_off_settings`, `camera_off_failed` and `camera_off_none` (Scan, 390 × 672).
  - `key_camera_off` (the key camera, `ask`).
  - `camera_off_settings_big_text` (`textScale` 2).

## 6. Owner's questions

1. **iOS:** is "Open settings shows the fallback line" acceptable on iOS for now, or should `AppDelegate` get the same
   two channel methods? The default is Android only.
2. **Coming back to the app:** should it also retry on its own after `failed` (the default here), or only when the
   teacher taps Try again?

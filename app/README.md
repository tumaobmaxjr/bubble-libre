# BubbleLibre app

The Flutter app: make a quiz with its pass mark and classes, print it, set the answer key, scan
the stack, check what the engine was unsure about, see the results and item analysis, save them
as CSV and print or share each student's report card. Offline by construction (ADR-0006): no
`INTERNET` permission, no network packages, fonts bundled.

The design is the canvas copied into `docs/superpowers/specs/2026-11-04-app-design-v2/`.

Scanning sits behind the `Engine` interface (`lib/engine/`). The app uses `PhoneEngine`
(`lib/engine/phone/`, on opencv_dart). `StubEngine` is for tests only: it returns scan outputs
recorded from the Python reference engine.

## Results CSV in a spreadsheet

The CSV keeps student IDs as text (`004217`), but Excel opens a CSV by double-click and shows
`004217` as `4217`. To keep the zeros, open it through **Data > From Text/CSV** and set the
student_id column to **Text**, or import it in Google Sheets with "Convert text to numbers, dates
and formulas" turned off.

## Run

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
flutter pub get
flutter run              # on a connected Android or iOS phone
```

## Test

```sh
flutter analyze
flutter test                                               # unit, widget and golden tests, and test/flow_test.dart: the whole flow
```

The flow test runs as a widget test with the real `PhoneEngine` reading fixture photos, and fakes
for the printer, camera, file picker and share menu; it is part of the normal run. The first test run in a fresh checkout compiles OpenCV, which takes about 25 minutes and
needs CMake on `PATH` (`$HOME/Android/Sdk/cmake/3.22.1/bin`). Widget tests also check
`textContrastGuideline` and `androidTapTargetGuideline`.

`integration_test/teacher_flow_test.dart` walks a teacher's first day on a phone (`test/teacher_flow.dart`,
also run by `flutter test`), on an in-memory database. Run it alone, and always with `--no-uninstall`:

```sh
flutter test integration_test/teacher_flow_test.dart -d <id from `flutter devices`> --no-uninstall
```

It installs the debug build, which is its own app (`.debug` application ID). Without the flag, and with no
debug APK in `build/` yet, flutter uninstalls the release app and its data when the test ends.

Goldens live in `test/goldens/` and `test/screens/goldens/`. After a deliberate visual change,
regenerate them with `flutter test --update-goldens`, then look at every changed PNG against
the approved look before committing.

## Fixtures

Template, layout, PDF and grading are Dart ports of the reference engine, held to parity by
fixtures the engine writes. Never edit expected values by hand; regenerate them:

```sh
cd ../engine
.venv/bin/python tools/export_app_fixtures.py    # templates, layouts, scans, ArUco bits, text widths
.venv/bin/python tools/export_grade_fixtures.py  # grading cases
.venv/bin/python tools/export_read_fixtures.py   # the phone engine's read logic
.venv/bin/python tools/export_flow_fixtures.py   # the flow test's quiz and photos
```

`assets/sheets/` holds copies of `engine/sheets/`, not bundled into the app; a test fails if they
drift apart. The photo and capture-gate fixtures (`export_photo_fixtures.py`,
`export_gate_fixtures.py`) also need a folder of real video frames.

## Layout

- `lib/screens/`: one file per screen; `home_shell.dart` holds the bottom tabs (Quizzes, Classes,
  Settings). `lib/widgets/`: Bubble, Highlight, RuledList, charts, SwipeActions, SheetPreview,
  CameraPane, the shared quiz form, the option and delete sheets, and the page frame.
- `lib/data/`: SQLite storage (drift), grading, class-list CSV import, results CSV export,
  `quiz_data.dart` (what the screens show about quizzes and sheets), `stats.dart` (class and item
  statistics) and `report.dart` (report cards).
- `lib/engine/`: the `Engine` interface, the phone engine and the capture gate.
- `lib/sheet/`: template, automatic layout, the printable sheet PDF and the report card PDF.
- `lib/app_state.dart`: Riverpod providers for everything a test swaps for a fake.

# BubbleLibre app

The Flutter app: make a quiz, print it, set the answer key, load a class list, scan the stack,
check what the engine was unsure about, see the results and save them as CSV. Offline by
construction (ADR-0006): no `INTERNET` permission, no network packages, fonts bundled.

Scanning sits behind the `Engine` interface (`lib/engine/`). Until the phone engine exists,
`StubEngine` fills it: in the app every scan is refused with a message, in tests it returns
scan outputs recorded from the Python reference engine.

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
flutter test                                               # unit, widget and golden tests
flutter test -d flutter-tester integration_test/flow_test.dart   # the whole flow, headless
```

The flow test runs as a widget test with fakes (printer, camera, engine, file picker, share
menu); `-d flutter-tester` keeps it off a real device. Widget tests also check
`textContrastGuideline` and `androidTapTargetGuideline`.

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
```

The ready-made sheets in `assets/sheets/` are copies of `engine/sheets/`; a test fails if they
drift apart.

## Layout

- `lib/screens/`: one file per screen. `lib/widgets/`: Bubble, Highlight, RuledList, Tally,
  SheetPreview, CameraPane and the page frame.
- `lib/data/`: SQLite storage (drift), grading, class-list CSV import, results CSV export, and
  `quiz_data.dart` (what the screens show about quizzes and sheets).
- `lib/sheet/`: template, automatic layout and the printable PDF.
- `lib/app_state.dart`: Riverpod providers for everything a test swaps for a fake.

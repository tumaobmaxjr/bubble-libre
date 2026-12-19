# BubbleLibre

Check bubble-sheet quizzes with your phone's camera. Free, no ads, offline.

**[Website](https://bubblelibre.vercel.app)** · **[How to use it](https://bubblelibre.vercel.app/guide)** · **[Download](#download)** · **[Contact](https://bubblelibre.vercel.app/contact)**

BubbleLibre is an Android app for teachers. Make a quiz, print its answer sheets on ordinary paper, set the answer key, and
scan the stack. It scores each sheet and asks you about the marks it is unsure of.

![Four steps: print the answer sheets, scan the stack with the phone's camera, check the marks the app is unsure of, and see the results](docs/images/how-it-goes.webp)

## What it does

- Makes and prints its own answer sheets: up to 100 questions on a page, or two sheets per page to save paper
- Reads sheets with the camera as you hold the phone over them, or from photos you already have
- Scores true or false, multiple choice, and select all that apply, with points you choose
- Shows results, item analysis, and a report for each student, and exports to Excel
- Works with no signal. Backups go where you choose.

## Download

**[Get the latest version](https://github.com/tumaobmaxjr/bubble-libre/releases/latest)**. It needs Android 7.0 or newer.

1. On your phone, open the link above. Under **Assets**, tap the file that ends in **`arm64-v8a.apk`**. Most phones use it.
2. Open the downloaded file. If Android asks, allow your browser or file manager to install apps.
3. Tap **Install**.

- If your phone says the app can't be installed, try the file that ends in `armeabi-v7a.apk`. It is for older phones.
- The `.aab` file is for Google Play and can't be opened on a phone.
- Download only from this page. The app can't check for updates by itself because it has no internet access.

**To update:** back up first (Settings → Back up everything). Then install the new APK over the old one. Don't uninstall
the old one, because that deletes your quizzes and scores.

## Privacy

The app has no internet permission, no account, and no ads. Quizzes, names, and scores stay on the phone unless you export,
share, or back them up yourself. It asks for the camera, to scan sheets.

## How it works

A wrong score that nobody notices is worse than a question to the teacher. So the scanner's main rule is to **flag what it is
unsure of, never guess**.

1. **Find the sheet.** Four ArUco markers at the corners locate the page and say which quiz it belongs to.
2. **Straighten it.** A homography maps the photo to the printed layout, then a local fit corrects for curled paper.
3. **Even out the light.** The app measures each bubble against the paper around it, so shadows and yellow lamps matter less.
4. **Read the marks.** Each sheet sets its own thresholds, because a light pencil and a dark pen look very different.
5. **Flag or refuse.** Faint, erased, and double marks go to the teacher. A photo that is too blurred or cut off is refused.

The scanner was written first in Python with OpenCV, as the [reference engine](engine/README.md). The app runs a Dart port of
it, and tests check that both read the same photos the same way. The reasons are in
[ADR-0002](docs/adr/0002-python-reference-engine-then-cpp.md) and
[ADR-0005](docs/adr/0005-per-sheet-adaptive-classification.md).

## How it is tested

- **Over 2,200 app tests and 460 engine tests** pass in CI before each release, including screenshot tests of the screens.
- **3,080 frames of real paper**, filmed with a phone under a lamp, by a window, and in shadow. Three of the sheets were shaded by
  hand, and the rest were printed already filled in, so the right answers are known. In the full run recorded on
  2026-12-06, no wrong reading went unflagged. The engine read 52% of the full-page frames and 66% of the half-page frames. It
  refused the rest, because every frame of a moving video counts, blurred ones too. The app waits for a good frame.
- **Synthetic photos** with glare, curl, lens distortion, and faint marks find the rare cases.

The method and numbers are in [ADR-0007](docs/adr/0007-labelled-photo-corpus.md) and
[ADR-0009](docs/adr/0009-multi-up-sheets.md).

## For developers

| Folder | What it holds |
|---|---|
| [`app/`](app/README.md) | The Flutter app |
| [`engine/`](engine/README.md) | The Python reference engine, which the app's scanner is held to |
| [`docs/`](docs/) | Decisions, designs, and how versions are released |
| [`CHANGELOG.md`](CHANGELOG.md) | What changed in each version |

To run the app, install Flutter 3.47.9, CMake, and the Android SDK. Then:

```sh
cd app
flutter pub get
flutter test
flutter run
```

The first build takes a while because it compiles OpenCV.

## License

BubbleLibre is open source under the [GNU General Public License v3.0](LICENSE). Copyright (C) 2026 Max
([@tumaobmaxjr](https://github.com/tumaobmaxjr)).

You may use, study, change, and share it. If you give others an app made from this code, you must give them its source code
under the same license. It comes with no warranty.

The license covers the code. It does not cover these:

- **The BubbleLibre name and logo.** An app made from this code needs its own name and icon.
- **The MariBank donation card** (`app/assets/support/`). Remove it from your version.

Parts made by others keep their own licenses. These include the Atkinson Hyperlegible Next font
([OFL](app/assets/fonts/OFL.txt)) and the packages listed in `app/pubspec.yaml` and `engine/pyproject.toml`.

# BubbleLibre

Check bubble-sheet quizzes with your phone's camera. Free, no ads, offline.

BubbleLibre is an Android app for teachers. Make a quiz, print its answer sheets on ordinary paper, set the answer key, and
scan the stack. It scores each sheet and shows you the marks it was unsure about.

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

## For developers

| Folder | What it holds |
|---|---|
| [`app/`](app/README.md) | The Flutter app |
| [`engine/`](engine/README.md) | The Python reference engine, which the app's scanner is held to |
| [`docs/`](docs/) | Decisions, designs, and how versions are released |
| [`CHANGELOG.md`](CHANGELOG.md) | What changed in each version |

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

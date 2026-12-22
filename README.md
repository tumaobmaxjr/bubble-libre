<div align="center">

<img src="app/assets/brand/mark.svg" width="96" alt="">

# BubbleLibre

**Check bubble-sheet quizzes with your phone's camera.**<br>
Free, no ads, offline. Made for teachers.

[![Latest version](https://img.shields.io/github/v/release/tumaobmaxjr/bubble-libre?label=version&labelColor=1B1E21&color=FFE14D)](https://github.com/tumaobmaxjr/bubble-libre/releases/latest)
[![Android 7.0 or newer](https://img.shields.io/badge/Android-7.0%2B-FFE14D?labelColor=1B1E21&logo=android&logoColor=white)](#download)
[![Downloads](https://img.shields.io/github/downloads/tumaobmaxjr/bubble-libre/total?label=downloads&labelColor=1B1E21&color=FFE14D)](https://github.com/tumaobmaxjr/bubble-libre/releases)
[![Built with Flutter](https://img.shields.io/badge/built_with-Flutter-FFE14D?labelColor=1B1E21&logo=flutter&logoColor=white)](#for-developers)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-FFE14D?labelColor=1B1E21)](LICENSE)

[![Download for Android](https://img.shields.io/badge/Download_for_Android-FFE14D?style=for-the-badge&logo=android&logoColor=1B1E21)](#download)
[![Support BubbleLibre](https://img.shields.io/badge/%E2%99%A1_Support_BubbleLibre-1B1E21?style=for-the-badge)](https://bubblelibre.vercel.app/support)

[Website](https://bubblelibre.vercel.app) · [How to use it](https://bubblelibre.vercel.app/guide) · [How it works](#how-it-works) · [Support](#support) · [Contact](https://bubblelibre.vercel.app/contact)

</div>

![Four steps: print the answer sheets, scan the stack and see each score, check the marks the app is unsure of, and see which question most students missed](docs/images/how-it-goes.webp)

## What it does

<table>
<tr>
<td width="50%" valign="top"><strong>Prints its own sheets</strong><br>Up to 100 questions on a page, or two sheets per page to save paper. Sets A to D for different test papers.</td>
<td width="50%" valign="top"><strong>Scans with the camera</strong><br>Hold the phone over each sheet, or use photos you already have.</td>
</tr>
<tr>
<td width="50%" valign="top"><strong>Asks when unsure</strong><br>Faint, erased, and double marks come to you, instead of a guess.</td>
<td width="50%" valign="top"><strong>Scores your way</strong><br>True or false, multiple choice, and select all that apply, with points you choose.</td>
</tr>
<tr>
<td width="50%" valign="top"><strong>Shows the results</strong><br>Item analysis, a report for each student, and export to Excel.</td>
<td width="50%" valign="top"><strong>Works with no signal</strong><br>Everything runs on the phone. Backups go where you choose.</td>
</tr>
</table>

## Download

**[Get the latest version](https://github.com/tumaobmaxjr/bubble-libre/releases/latest)**. It needs Android 7.0 or newer.

1. On your phone, open the link above. Under **Assets**, tap the file that ends in **`arm64-v8a.apk`**. Most phones use it.
2. Open the downloaded file. If Android asks, allow your browser or file manager to install apps.
3. Tap **Install**.

> [!IMPORTANT]
> **Updating?** Back up first (Settings → Back up everything). Then install the new APK over the old one. Don't uninstall the
> old one, because that deletes your quizzes and scores.

<details>
<summary><strong>The app won't install, or you're not sure which file to get</strong></summary>

- If your phone says the app can't be installed, try the file that ends in `armeabi-v7a.apk`. It is for older phones.
- Skip the `.aab` file. It can't be opened on a phone.
- Download only from this page. The app can't check for updates by itself because it has no internet access.

</details>

## Support

BubbleLibre is free and has no ads. If it saves you time, you can **[buy the developer a coffee](https://bubblelibre.vercel.app/support)**. The page has the
official QR code, for GCash, Maya, or any bank app in the Philippines.

It also helps to [report a problem](https://github.com/tumaobmaxjr/bubble-libre/issues) or to tell another teacher about the app.

## Privacy

The app has **no internet permission, no account, and no ads**. Quizzes, names, and scores stay on the phone unless you export,
share, or back them up yourself. It asks for the camera, to scan sheets.

## How it works

> A wrong score that nobody notices is worse than a question to the teacher. So the scanner's main rule is to **flag what it is
> unsure of, never guess**.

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

<table>
<tr>
<td width="25%" align="center" valign="top"><h3>2,400+</h3>app tests, with screenshot tests of the screens</td>
<td width="25%" align="center" valign="top"><h3>500+</h3>tests of the scanning engine</td>
<td width="25%" align="center" valign="top"><h3>3,080</h3>video frames of real paper, in lamp light, window light, and shadow</td>
<td width="25%" align="center" valign="top"><h3>0</h3>wrong readings left unflagged in those frames</td>
</tr>
</table>

The app and engine tests pass in CI before each release. Synthetic photos with glare, curl, lens distortion, and faint marks
find the rare cases.

<details>
<summary><strong>What the numbers mean</strong></summary>

- The frame results are from the full run recorded on 2026-12-06.
- Three of the filmed sheets were shaded by hand. The rest were printed already filled in, so the right answers are known.
- The engine read 52% of the full-page frames and 66% of the half-page frames. It refused the rest, because every frame of a
  moving video counts, blurred ones too. The app waits for a good frame.
- The method and numbers are in [ADR-0007](docs/adr/0007-labelled-photo-corpus.md) and
  [ADR-0009](docs/adr/0009-multi-up-sheets.md).

</details>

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

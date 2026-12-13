# Beta label Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** a build whose versionName contains `-beta` says Beta on the home screen, on its icon and inside the app.

**Architecture:** Gradle picks the label and icon from `flutter.versionName`; the app reads the installed version
(`appVersionProvider`, falling back to `pubspecVersion`) and shows a `BetaPill`.

**Tech Stack:** Flutter, Riverpod, Gradle Kotlin DSL, Chromium headless for icons.

**Spec:** `docs/superpowers/specs/2026-12-10-beta-label-design.md`

## Global Constraints

- Beta means the versionName contains `-beta`. Nothing else turns it on.
- Pill: yellow `#FFE14D`, ink text "BETA", semantics "Beta test build".
- Settings line, verbatim: "Test build: things may change. Keep the paper sheets until the scores are in your gradebook."
- Launcher name: "BubbleLibre Beta"; debug stays "BubbleLibre debug".

## Review Focus

- A stable version (`1.2.0 (5)`) shows no pill and no line: widget test in Task 1.
- The version arriving late (provider loading) must not flash a pill on a stable build: the fallback is pubspec, which is what was built.
- Large text: the pill must not push "Quizzes" off a 320 dp screen: the title stays Flexible with ellipsis (Task 1 golden at big text is covered by the existing big-text goldens).

---

### Task 1: The app shows BETA

**Files:** Modify `app/lib/app_version.dart`, `app/lib/widgets/page.dart`, `app/lib/screens/quizzes_screen.dart`,
`app/lib/screens/settings_screen.dart`; Create `app/lib/widgets/beta_pill.dart`; Test `app/test/widgets/beta_pill_test.dart`.

**Produces:** `bool isBetaVersion(String shown)`; `class BetaPill extends ConsumerWidget`; `TitledPage(titleBadge: Widget?)`; `const betaNote`.

- [ ] Test: `isBetaVersion('1.0.0-beta.1 (495)')` true, `isBetaVersion('1.0.0 (500)')` false; BetaPill finds 'BETA' with the version channel answering a beta and nothing for '1.2.0 (5)'; Settings shows `betaNote` only for a beta.
- [ ] Run, see it fail; implement; run, see it pass.
- [ ] Regenerate the Home and Settings goldens and look at them.
- [ ] Commit.

### Task 2: Home screen name and icon

**Files:** Modify `app/android/app/build.gradle.kts`, `app/android/app/src/main/AndroidManifest.xml`,
`app/android/app/src/main/res/values/strings.xml`, `app/assets/brand/render_icons.py`; Create the `ic_launcher_beta*` mipmaps.

- [ ] `render_icons.py` also renders `ic_launcher_beta` (tile and adaptive foreground) with the pill at the lower right inside the 66 dp safe zone.
- [ ] Gradle: `resValue("string", "app_name", ...)` and `manifestPlaceholders["appIcon"]` from `flutter.versionName.contains("-beta")`; the manifest uses `${appIcon}`; strings.xml loses app_name (debug keeps its override).
- [ ] Build the release APK (`app/tool/release.sh`), check with `aapt dump badging` that label is "BubbleLibre Beta" and icon is ic_launcher_beta; install on the Realme and look.
- [ ] Commit; merge into dev; publish the as-built board.

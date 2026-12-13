# A beta build looks like a beta

Owner, 2026-12-10. Board: canvas `SBeta.dc.html`, option B chosen.

## Why

Testers install beta builds next to their real work. They must never mistake a test build for the finished app, on
the home screen or inside it.

## What

Only when the build's versionName contains `-beta` (set by `app/tool/release.sh` from pubspec):

- **Home screen name:** "BubbleLibre Beta". The debug build keeps its own name.
- **Icon:** the same mark with a yellow BETA pill at the lower right, inside the adaptive icon's safe zone so a round
  mask does not cut it. Rendered by `assets/brand/render_icons.py` as `ic_launcher_beta`.
- **In the app:** a yellow BETA pill beside the Quizzes title, and in Settings, About: the pill beside BubbleLibre
  and the line "Test build: things may change. Keep the paper sheets until the scores are in your gradebook."

A stable build cannot show any of it: Gradle and the app both decide from the versionName, not from a flag someone
must remember.

## Approaches

- **Chosen: decide from the versionName.** Gradle sets the label and icon; the app reads the installed version.
- Not chosen: a separate beta flavor. It needs its own build command and could ship with a stable version number.
- Not chosen: a separate beta app id. Testers' data would not move to the stable app.

## Non-goals

The website's "Beta, for testers" button (its own issue).

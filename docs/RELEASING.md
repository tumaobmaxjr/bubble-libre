# Releasing

## Branches

- `main` is production: what is on Google Play.
- `dev` is testing: tester APKs come from it.
- Work happens on a feature branch, which opens a PR into `dev`. A release is a PR from `dev` into `main`.

## Versions

- `version:` in `app/pubspec.yaml` holds the version people see, such as `1.1.0`. Tester builds use `1.1.0-beta.1`,
  `1.1.0-beta.2`, and so on.
- The versionCode is the commit count, set by `app/tool/release.sh`, so every build has a higher code than the last.
  Do not type it in pubspec: the part after `+` is ignored by the script.
- Settings shows the version from the build.

## The upload key (once)

Play signs the app for phones with its own key (Play App Signing). We sign what we upload with our **upload key**.

1. Make it, outside the repo:

   ```sh
   mkdir -p ~/bubblelibre-keys
   ~/development/jdk-21/bin/keytool -genkeypair -v -keystore ~/bubblelibre-keys/upload.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Write `app/android/key.properties`. It is gitignored, so it never leaves this computer:

   ```properties
   storeFile=/home/max/bubblelibre-keys/upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

3. **Back it up.** Copy `upload.jks` and its password to two places that are not this computer, such as a flash
   drive and a password manager. If the upload key is lost, Play can reset it, but only after you ask support, and
   that takes days. Never put it in git, chat, or email.

Without `key.properties`, release builds fall back to the debug key. That is fine for testing, and Play refuses it.

## Steps

1. On `dev`, update `version:` in `app/pubspec.yaml` and move the `Unreleased` part of `CHANGELOG.md` under the new
   version and today's date.
2. Open a PR from `dev` into `main`. Merge it once CI passes and the build has been tried on a real phone.
3. Tag it: `git tag v1.1.0 main && git push origin v1.1.0`.
4. Build: `app/tool/release.sh` (needs flutter on PATH). It writes to `~/bubblelibre-releases/`:
   - `bubblelibre-<version>.aab` for Google Play;
   - `bubblelibre-<version>-arm64-v8a.apk` for most phones, and `-armeabi-v7a.apk` for old ones, for testers.
5. Upload the AAB in Play Console (the closed test track first).
6. Attach the APKs and the AAB to a GitHub release in this private repo. Testers don't download them: the owner sends
   the APK to each tester (owner, 2026-12-10). The public site offers only Google Play.
7. Open an issue in `tumaobmaxjr/bubblelibre-website` for "What's new", with the CHANGELOG part.

## How a version moves

```
dev                                             main
1.0.0-beta.2 ──► Play closed test (testers; updates reach them by themselves)
1.0.0-beta.3 ──► (a fix: a new beta to the same testers)
     │  passes "Ready for stable"?
     ▼
PR dev → main ─────────────────────────────────► 1.0.0 (no "-beta") ──► Play production (everyone)
```

- A beta build says Beta on its icon and name, so production gets its own build: the same code with the plain
  version (1.0.0). `main` always equals what is in production.
- Google's 12 testers × 14 days is needed once, before the first production release. After that, each version still
  gets a beta first, sized to the change: a small fix 0–2 days, a new feature about a week, anything touching how
  sheets are read or saved 1–2 weeks with the full eval gate passing.
- Claude judges "ready for stable" against the list below and says so with the evidence; the owner gives the go for
  the merge, the tag and the Play upload.

## Ready for stable (1.0.0)

A beta becomes the stable 1.0.0 only when every box is ticked. It is tracked in the GitHub milestone "1.0.0". Any
issue labelled `blocker` stops it.

1. **Google Play:** 12 testers opted in to the closed test for 14 days in a row.
2. **Reads sheets right:**
   - 0 silent errors on the full eval gate (the corpus of real photos).
   - Real classroom use: 5 teachers × 2 quizzes each, with no wrong score that went unnoticed. A sheet that can't be
     read goes to "To check", never to a wrong score.
3. **No lost data:**
   - Updating from the newest beta to the stable build installs over it and keeps the data.
   - Backup and restore are tried on 2 or more phones, including a move to a new phone.
   - No tester lost data during the 14 days.
4. **No crashes, on many phones:**
   - No crash reported in the last 7 days. The app has no crash reporting (it is offline), so this comes from testers'
     reports through the website's contact form.
   - Tried on 3 or more phone models, one of them cheap or old.
5. **No open `blocker` issue.** A tester report of a wrong score or lost data gets the `blocker` label.

When all pass:
1. A PR from `dev` into `main`, approved by the owner.
2. Version `1.0.0` with no `-beta`. The BETA mark leaves the icon, the name and Settings.
3. The AAB goes to Play production; the APKs become a GitHub release (not a pre-release) and the website's Download.

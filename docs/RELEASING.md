# Releasing

## Branches

- `main` is production: what is on Google Play.
- `dev` is testing: tester APKs come from it.
- Work happens on a feature branch, which opens a PR into `dev`. A release is a PR from `dev` into `main`.
- A fix for production that cannot wait for the next beta: a `hotfix/…` branch off `main`, a PR back into `main`, the
  patch number up (`1.0.0` to `1.0.1`), tagged `v1.0.1`. Then merge `main` into `dev` so the fix is not lost.

## Versions

- `version:` in `app/pubspec.yaml` holds the version people see, such as `1.1.0`. Tester builds use `1.1.0-beta.1`,
  `1.1.0-beta.2`, and so on.
- The versionCode comes from the version, by `app/tool/version_code.sh`:
  `MAJOR*1000000 + MINOR*10000 + PATCH*100 + (N for -beta.N, 99 for stable)`.

  | version | versionCode |
  |---|---|
  | 1.0.0-beta.5 | 1000005 |
  | 1.0.0 | 1000099 |
  | 1.0.1 (hotfix) | 1000199 |
  | 1.1.0-beta.1 | 1010001 |

  A stable build is above its betas, a hotfix is above them too, and the same version gives the same code on any
  branch. Betas go from 1 to 98; minor and patch up to 99. The APKs carry the same code as the AAB (no +1000 per phone
  type), so a Play update installs over an APK the owner sent. Do not type a code in pubspec: the part after `+` is
  ignored. Builds before 1.0.0-beta.5 used the commit count (up to 2554), all below the new codes.
- A test build for the owner's phone uses the same code:
  `flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number=$(tool/version_code.sh) --android-project-arg force-version-code-ignoring-abi=true`.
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
6. Attach the APKs and the AAB to a GitHub release in this private repo (a pre-release for a beta). Until the Play
   closed test exists, the owner sends the APK to each tester; after that, testers join through Play (a Google Group,
   then the opt-in link). No APK goes on the website, which offers only Google Play (owner, 2026-12-10).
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
3. The AAB goes to Play production; the APKs and the AAB are kept in a GitHub release (not a pre-release) in this
   private repo. The website's Download is the Google Play link only.

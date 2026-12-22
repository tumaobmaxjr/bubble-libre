# Releasing

The app is given out as APKs on [GitHub Releases](https://github.com/tumaobmaxjr/bubble-libre/releases). Google Play is being
set up (owner, 2026-12-22): see [play-store.md](play-store.md).

## Branches

- `main` is the latest release. Every release is built from a tag on `main`.
- `dev` is where work happens. The owner's `-beta.N` builds come from it.
- Work happens on a feature branch, merged into `dev`. A release is a merge from `dev` into `main`.
- A fix for a released version that cannot wait for the next beta: a `hotfix/…` branch off `main`, a PR back into `main`, the
  patch number up (`1.0.0` to `1.0.1`), tagged `v1.0.1`. Then merge `main` into `dev` so the fix is not lost.

## Versions

- `version:` in `app/pubspec.yaml` holds the version people see, such as `1.1.0`.
- **Two kinds of build (owner, 2026-12-13):**

  | Build | For whom | How it gets there |
  |---|---|---|
  | `1.1.0-beta.N`, from `dev` | the owner, and people the owner wants to show work in progress | an APK the owner sends |
  | `1.1.0`, `1.1.1`…, from `main` | everyone | the APKs on GitHub Releases, and the same version on Google Play |

  A `-beta` build says Beta on its icon and name, and is never released on GitHub. A bug found in a release is fixed on
  `dev` and goes out as the next patch (`1.1.0` to `1.1.1`).
- The versionCode comes from the version, by `app/tool/version_code.sh`:
  `MAJOR*1000000 + MINOR*10000 + PATCH*100 + (N for -beta.N, 99 for stable)`.

  | version | versionCode |
  |---|---|
  | 1.0.0-beta.5 | 1000005 |
  | 1.0.0 | 1000099 |
  | 1.0.1 (hotfix) | 1000199 |
  | 1.1.0-beta.1 | 1010001 |

  A stable build is above its betas, a hotfix is above them too, and the same version gives the same code on any
  branch. Betas go from 1 to 98; minor and patch up to 99. The APKs and the Play bundle carry the same code (no +1000 per phone type). Do not type a code in pubspec: the part after `+` is
  ignored. Builds before 1.0.0-beta.5 used the commit count (up to 2554), all below the new codes.
- A test build for the owner's phone uses the same code:
  `flutter build apk --release --split-per-abi --target-platform android-arm64 --build-number=$(tool/version_code.sh) --android-project-arg force-version-code-ignoring-abi=true`.
- Settings shows the version from the build.

## The upload key (once)

Every released APK is signed with this key. Android installs an update only when it is signed with the same key as the app
already on the phone. Google Play signs with this same key too, so an APK can be updated from Play. Do not rename or replace it.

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
   drive and a password manager. If the key is lost, nobody can reset it: teachers would have to
   uninstall the app, which deletes their data, to get a newer version. Never put it in git, chat, or email.

Without `key.properties`, release builds fall back to the debug key. That is fine for testing, but never
release one: it can't update the app teachers have. `app/tool/release.sh` stops if the file is missing.

## Steps

**A `-beta.N` build** (owner and acquaintances): on `dev`, set `version:` to the next `-beta.N`, build with
`app/tool/release.sh`, and install it on the owner's phone or give the APK. No tag, no GitHub release, no website
issue.

**A release**:

1. On `dev`, set `version:` in `app/pubspec.yaml` to the plain version and move the changes in `CHANGELOG.md` under it
   with today's date.
2. Merge `dev` into `main` with the owner's go, once CI passes and the build has been tried on a real phone.
3. Tag it: `git tag v1.1.0 main && git push origin v1.1.0`.
4. Build from the tag: `app/tool/release.sh` (needs flutter on PATH). It writes to `~/bubblelibre-releases/`:
   `bubblelibre-<version>-arm64-v8a.apk` and `-armeabi-v7a.apk` for GitHub, and `bubblelibre-<version>.aab` for Google Play.
5. Attach both APKs, not the `.aab`, which a phone can't open, to a GitHub release (not a pre-release) in this repo, which is public. Teachers download the
   APK there, and the website has a guide that links to it (owner, 2026-12-19). No APK is stored on the website itself.
6. The owner uploads the `.aab` in Play Console: to the closed test until Google gives production access, then to production.
7. Open an issue in `tumaobmaxjr/bubblelibre-website` for "What's new", with the CHANGELOG part and the goldens touched:
   the website describes the app on `main`, nothing newer (owner, 2026-12-13).

## How a version moves

```
dev                          main                      GitHub Releases
1.1.0-beta.1, beta.2…  ──► (owner's phone, acquaintances)
     │  ready?
     ▼
merge dev → main ──────────► tag v1.1.0 ──► APKs ──► everyone
                                               │  a bug? fix on dev → v1.1.1
```

- How long a version is tried before its release depends on the change: a small fix 0–2 days, a new feature about a week,
  anything touching how sheets are read or saved 1–2 weeks with the full eval gate passing.
- Claude judges "ready to release" against the list below and says so with the evidence; the owner gives the go for the
  merge, the tag, and the GitHub release.

## Ready to release

Any issue labelled `blocker` stops a release. The list was written for 1.0.0. Google's 12-tester rule is for
Google Play only (see `play-store.md`), not for GitHub Releases.

1. **Reads sheets right:**
   - 0 silent errors on the full eval gate (the corpus of real photos).
   - Real classroom use: 5 teachers × 2 quizzes each, with no wrong score that went unnoticed. A sheet that can't be
     read goes to "To check", never to a wrong score.
2. **No lost data:**
   - Updating from the version teachers have to the new one installs over it and keeps the data.
   - Backup and restore are tried on 2 or more phones, including a move to a new phone.
   - No tester lost data.
3. **No crashes, on many phones:**
   - No crash reported in the last 7 days. The app has no crash reporting (it is offline), so this comes from testers'
     reports through the website's contact form.
   - Tried on 3 or more phone models, one of them cheap or old.
4. **No open `blocker` issue.** A tester report of a wrong score or lost data gets the `blocker` label.

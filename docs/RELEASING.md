# Releasing

## Branches

- `main` is exactly what is on Google Play, in a test track or in production. Every Play build is made from a tag on
  `main`.
- `dev` is where work happens. The owner's `-beta.N` builds come from it.
- Work happens on a feature branch, merged into `dev`. A Play version is a merge from `dev` into `main`.
- A fix for production that cannot wait for the next beta: a `hotfix/…` branch off `main`, a PR back into `main`, the
  patch number up (`1.0.0` to `1.0.1`), tagged `v1.0.1`. Then merge `main` into `dev` so the fix is not lost.

## Versions

- `version:` in `app/pubspec.yaml` holds the version people see, such as `1.1.0`.
- **Two kinds of build (owner, 2026-12-13), the usual Google Play way:**

  | Build | For whom | How it gets there |
  |---|---|---|
  | `1.1.0-beta.N`, from `dev` | the owner, and people the owner wants to show work in progress | an APK the owner sends; once Play is open, the Play **internal test** track |
  | `1.1.0`, `1.1.0`→`1.1.1`…, from `main` | the closed-test testers, then everyone | the Play **closed test**; once it passes, the **same build is promoted** to production |

  A `-beta` build says Beta on its icon and name, and never goes to the closed test or production. A Play build has a
  plain version, so the build testers tried is the build everyone gets: nothing is built again for production. A bug
  found in the closed test is fixed on `dev` and goes out as the next patch (`1.1.0` to `1.1.1`).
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

**A `-beta.N` build** (owner and acquaintances): on `dev`, set `version:` to the next `-beta.N`, build with
`app/tool/release.sh`, and install it on the owner's phone or give the APK. No tag, no GitHub release, no website
issue: it is not on Play.

**A Play version** (closed test, then production):

1. On `dev`, set `version:` in `app/pubspec.yaml` to the plain version and move the changes in `CHANGELOG.md` under it
   with today's date.
2. Merge `dev` into `main` with the owner's go, once CI passes and the build has been tried on a real phone.
3. Tag it: `git tag v1.1.0 main && git push origin v1.1.0`.
4. Build from the tag: `app/tool/release.sh` (needs flutter on PATH). It writes to `~/bubblelibre-releases/`:
   - `bubblelibre-<version>.aab` for Google Play;
   - `bubblelibre-<version>-arm64-v8a.apk` and `-armeabi-v7a.apk`, for teachers to download.
5. The owner uploads the AAB in Play Console to the **closed test** track.
6. Attach the APKs and the AAB to a GitHub release (not a pre-release) in this repo, which is public. Teachers download the
   APK there, and the website has a guide that links to it (owner, 2026-12-19). No APK is stored on the website itself.
7. Open an issue in `tumaobmaxjr/bubblelibre-website` for "What's new", with the CHANGELOG part and the goldens touched:
   the website describes the app on `main`, nothing newer (owner, 2026-12-13).
8. When the closed test passes, the owner **promotes that same build** to production in Play Console.

## How a version moves

```
dev                          main                      Google Play
1.0.0-beta.6, beta.7…  ──► (owner's phone, acquaintances, Play internal test)
     │  ready for testers?
     ▼
merge dev → main ──────────► v1.0.0 ──► AAB ──► closed test (12+ testers)
                                                    │  a bug? fix on dev → v1.0.1 → closed test again
                                                    │  passes "Ready for production"?
                                                    ▼
                                         promote the same build ──► production (everyone)
```

- Google's 12 testers × 14 days is needed once, before the first production release. After that, each version still
  spends time in the closed test, sized to the change: a small fix 0–2 days, a new feature about a week, anything
  touching how sheets are read or saved 1–2 weeks with the full eval gate passing.
- Claude judges "ready for production" against the list below and says so with the evidence; the owner gives the go
  for the merge, the tag, the Play upload and the promotion.

## Ready for production (1.0.0)

A closed-test build is promoted to production only when every box is ticked. It is tracked in the GitHub milestone "1.0.0". Any
issue labelled `blocker` stops it.

1. **Google Play:** 12 testers opted in to the closed test for 14 days in a row.
2. **Reads sheets right:**
   - 0 silent errors on the full eval gate (the corpus of real photos).
   - Real classroom use: 5 teachers × 2 quizzes each, with no wrong score that went unnoticed. A sheet that can't be
     read goes to "To check", never to a wrong score.
3. **No lost data:**
   - Updating from the newest `-beta` to the Play build installs over it and keeps the data.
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
   public repo, where teachers can download the APK until and after the app is on Google Play.

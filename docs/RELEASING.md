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
6. Attach the APKs to a GitHub release in the public releases repo, never in this private repo.
7. Open an issue in `tumaobmaxjr/bubblelibre-website` for "What's new", with the CHANGELOG part.

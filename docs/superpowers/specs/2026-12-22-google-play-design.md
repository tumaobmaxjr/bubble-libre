# BubbleLibre on Google Play

Status: **approved by the owner on 2026-12-22**, the public legal name included. Spec and plan. The owner halted Google Play on 2026-12-20 and took it up again on
2026-12-22, with a new developer account that is verified. Nothing was ever uploaded.

## What we want

Teachers can install BubbleLibre from Google Play and get updates by themselves. The APKs on GitHub Releases stay.

## Decisions

1. **The version is 1.2.0** (superseded 2026-12-22: 1.2.1, see `2026-12-22-five-letters-in-a-row-design.md`), built from its tag. The bundle for Play and the APKs on GitHub come from the same code and carry
   the same version.
2. **The same key signs both.** On the first upload the owner picks "use a key from a Java keystore" for app signing. A teacher
   who has the APK then updates from Play with nothing lost. With Google's own key they would have to uninstall, which deletes
   their quizzes. This choice is made once.
3. **The Support screen stays as it is**, QR included, in one build for everyone. Google lets a tip be paid outside Play when all of
   it goes to the maker and nothing is unlocked for it, and that is so here. If Google refuses it all the same, the QR leaves the
   Play version in the next patch.
4. **The Philippines first**, for the closed test and the first release. Other countries later: the EU asks for a trader
   declaration, which can make a phone number and address public.
5. **Testers join a Google Group by themselves.** We collect no emails, and members can't see each other. At least 12 must stay
   opted in for 14 days in a row; we look for 15 or more.
6. **No new permission, no account, no internet.** The Data safety form says nothing is collected.

**Set aside:** Google making the key (point 2). A separate Play version with no QR from the start: two versions to test and keep. Google
Play only, with no APKs: some teachers already have the APK.

## What becomes public

For a personal account Google shows the owner's **legal name**, country and developer email. The app and the website say only
"Max". The owner checks this in Play Console before the first upload.

## The plan

Claude, on branch `play-store`, after the owner's OK:

1. `app/tool/release.sh` builds the Play bundle again beside the two APKs. Check: the bundle has version 1.2.0 (1020099), the same
   signature, and no internet permission.
2. `docs/play-store.md`: take out "Halted"; add 1.2.0 to the listing (sets, key sheet, item analysis to print); take out "number and
   ranking questions", which a teacher can't make in the app. Check each line against the app, and the length limits.
3. Pictures: the 512 icon, the 1024 x 500 banner and 6 phone screenshots at 1080 x 1920, with sample names only. The owner sees
   them before they are used.
4. `docs/RELEASING.md`: the steps for Play beside those for GitHub. The bundle goes to Play only, not to GitHub.
5. Tests for the release script's output, one review, then the owner's OK to merge and push.
6. After the opt-in link exists: a prompt for the website's session, for the testers page and the Play link.

The owner, in Play Console:

1. Create the app: BubbleLibre, English, App, Free.
2. Fill in the listing and forms from `docs/play-store.md`.
3. Upload the key with Google's tool. The password is typed only by the owner and is never sent to Claude.
4. Make the Google Group and the closed test, upload the bundle, and send testers the group and opt-in links.
5. After 14 days with 12 or more testers, apply for production.

## Done when

The closed test is live and a tester can install from Play; an APK install updates from Play with its data kept (tried on the
owner's phone after a backup). Production is a later step, with its own go.

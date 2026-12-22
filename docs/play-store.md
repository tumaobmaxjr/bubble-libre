# Google Play: what to fill in

Taken up again by the owner on 2026-12-22, with a new, verified developer account. The decisions and the plan are in
[the spec](superpowers/specs/2026-12-22-google-play-design.md). Nothing was uploaded before that.

Ready to copy into Play Console. Words follow `bubblelibre-website/docs/app-facts.md`:
no claim the app does not keep. "Open source" is fine since 2026-12-19 (GPL-3.0, ADR-0008).

## Steps in Play Console, in order

1. **Create app.** Name `BubbleLibre`, default language English (United States), App, Free. Accept the declarations.
2. **App signing (one-time, cannot be changed later).** On the first release, under "App signing", choose
   **"Use a key from Java keystore"** and follow its PEPK steps with `upload.jks`. The password is typed
   by the owner only. Then Play and the APKs on GitHub carry the same signature, and a Play update installs over an APK with
   the data kept. If that choice is not there, stop: do not go on with a key made by Google.
3. **Store listing** (below), **App content** (below), **Store settings**: category Education, contact email (the owner's,
   typed by the owner).
4. **Testing → Closed testing → Create track.** Testers: a Google Group (for example `bubblelibre-testers`) that testers
   join themselves, so no emails are collected by us; members can't see each other. Country: the Philippines.
5. **Upload** `bubblelibre-<version>.aab` from `~/bubblelibre-releases/` (a plain version, never a beta). Release notes: below.
6. Send testers the group link and the **opt-in link**; the website's session gets both for its testers page.
7. The 14 days start when 12 testers have opted in, and they must stay in; look for 15 or more. Then apply for production (Dashboard → "Apply for production").

## Store listing

**App name** (30 max): `BubbleLibre`

**Short description** (80 max, 67 used; Google allows no "free" or other price words here or on the banner):

> Check bubble-sheet quizzes with your phone's camera. Works offline.

**Full description** (4000 max):

> BubbleLibre checks bubble-sheet quizzes with your phone's camera. Print the sheets, give the quiz, then point the camera at
> each sheet. The score shows and is saved, and the scanner waits for the next one.
>
> Made for teachers
> • Make a quiz with multiple choice, true or false, and select all that apply. You choose the points.
> • Print answer sheets on A4 or Letter, with up to 100 questions on a page. On A4 you can print two per page to save paper.
> • Different test papers? Print Set A to Set D and scan them all mixed. The app knows each sheet's set.
> • Tap the right answers, or print a key sheet, shade it, and scan it.
> • When a mark is faint, erased, or double, the app asks you. It shows a close-up, so you don't need the paper.
> • No sheet for a student? Type the answers or the score. It is marked Typed.
> • See who passed, who is missing, and which questions most students missed.
> • Export the scores to Excel, and print a summary for each student.
>
> Your data stays with you
> • Works with no signal. The app has no internet permission at all.
> • No account, no ads, no trackers.
> • Backups go only to the folders you pick: on your phone, in a cloud folder such as Google Drive, or both.
>
> BubbleLibre is free and open source, made by one developer, Max. Questions or problems? In Settings, open Help and about, then
> Report a problem.

**Release notes, 1.2.1** (500 max; the first version on Play, so they name what came in 1.2.0):

> • Sets A to D for different test papers
> • A key sheet you can print, shade, and scan
> • The score shows after each scan
> • Item analysis lists every question and can be printed
> • New quiz is simpler, and Back asks before unsaved changes are lost

**Pictures** (made on 2026-12-22 from the app's own screens with sample names; kept outside the repo, in
`~/orca/workspaces/bubble-libre/specs/play-store/out/`, with the script beside it): `icon-512.png`, `feature-graphic.png` (1024 x 500) and
`screenshot-1.png` to `screenshot-6.png` (1080 x 1920), in that order.

## App content

| Section | Answer |
|---|---|
| Privacy policy | `https://bubblelibre.vercel.app/privacy` |
| Ads | No, the app contains no ads. |
| App access | All functionality is available without special access (no login). |
| Content rating | Questionnaire category: Utility, productivity, communication or other. No violence, sexual content, language, controlled substances, gambling, user-to-user communication or sharing of location. Expected rating: Everyone / PEGI 3. |
| Target audience | **18 and over only** (teachers). Do not tick any age under 13: that would put the app under the Families policy. The listing does not appeal to children. |
| News app | No. |
| Government app | No. |
| Financial features | None. |
| Health | None. |
| Data safety | See below. |

## Data safety

"Collected" in Play's sense means sent off the phone by the app. BubbleLibre has no INTERNET permission, so:

- **Does your app collect or share any of the required user data types?** No.
- Is all of the user data collected by your app encrypted in transit? Not asked once the answer above is No.
- Do you provide a way for users to request that their data is deleted? Not asked; the data is on the phone and goes
  with an uninstall.

Why this is true (keep it true):
- Names, student IDs, scores and sheet photos are kept on the phone in the app's own storage.
- Copies to a folder the teacher picks, an Excel export or a shared backup happen only when the teacher sets them up or
  taps them, through Android's own folder picker or share menu. Play counts user-initiated transfers by the system as
  not collected by the app.
- The camera is used on the phone only; photos never leave the app except inside a backup the teacher makes.
- Links in Settings, under Help and about (how to use, privacy, Report a problem) open the phone's browser; the app itself never goes online.

If a future version adds anything that sends data (crash reports, sync with sign-in), this form must change first.

## Permissions Play will show

- Camera: to scan the answer sheets.
- Vibrate: the optional buzz after a saved sheet.

Nothing else: the storage and network-state permissions some plugins add are removed in the app's manifest, and
picked photos come through Android's own picker, which needs no permission.

No sensitive permissions needing a declaration (no location, contacts, SMS, all-files access).

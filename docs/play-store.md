# Google Play: what to fill in

> **Halted (owner, 2026-12-20).** The app is given out on GitHub Releases only, and nothing was uploaded to Play. These
> notes are kept in case the owner picks it up again. Until then, do none of the steps below.

Ready to copy into Play Console once the identity check passes. Words follow `bubblelibre-website/docs/app-facts.md`:
no claim the app does not keep. "Open source" is fine since 2026-12-19 (GPL-3.0, ADR-0008). Owner decisions referenced: Play first (2026-12-08), testers through
the closed test (2026-12-10), APKs also on the public GitHub releases (2026-12-19), our own key for Play App Signing (2026-12-10).

## Steps in Play Console, in order

1. **Create app.** Name `BubbleLibre`, default language English (United States), App, Free. Accept the declarations.
2. **App signing (one-time, cannot be changed later).** On the first release, under "App signing", choose
   **"Use a key from Java keystore"** and follow its PEPK steps with `upload.jks`. Then Play installs and the APKs the
   owner sent carry the same signature, and a Play update installs over a sent APK with the data kept.
3. **Store listing** (below), **App content** (below), **Store settings**: category Education, contact email (the owner's,
   typed by the owner).
4. **Testing → Closed testing → Create track.** Testers: a Google Group (for example `bubblelibre-testers`) that testers
   join themselves, so no emails are collected by us. Countries: all, or the Philippines first.
5. **Upload** `bubblelibre-<version>.aab` from `~/bubblelibre-releases/` (the newest beta). Release notes: the CHANGELOG
   part of that version.
6. Copy the **opt-in link** into website issue #18 so the /testers page can go live.
7. The 14 days start when 12 testers have opted in. Then apply for production (Dashboard → "Apply for production").

## Store listing

**App name** (30 max): `BubbleLibre`

**Short description** (80 max, 74 used):

> Check bubble-sheet quizzes with your phone's camera. Free, no ads, offline.

**Full description** (4000 max):

> BubbleLibre checks multiple-choice answer sheets with your phone's camera. Print the sheets, give the quiz, then point
> the camera at each sheet: the score is saved by itself, and the scanner waits for the next one.
>
> Made for teachers
> • Make a quiz with choose-one, select-all, true or false, number and ranking questions, with your own points per question.
> • Print answer sheets on A4 or Letter, one or two per page.
> • Scan a whole class in minutes. A sheet the app is not sure about goes to "To check", never to a wrong score.
> • Fix a flagged question from a close-up of the marks, without the paper.
> • Type the answers or the score for a student with no sheet (a lost paper or an oral make-up). It is marked Typed.
> • Results per class: scores, who passed, who is missing, and which questions were hard.
> • Export a gradebook to Excel, and print a summary for each student.
>
> Your data stays with you
> • Works with no signal. The app has no internet permission at all.
> • No account, no ads, no trackers.
> • Copies go only to the folders you pick: a folder on your phone, a cloud folder such as Google Drive, or both.
>
> BubbleLibre is free and made by one developer, Max. Questions and problems: the Report a problem link in Settings, under Help and about.

**Graphics needed:**
- App icon 512×512 PNG: from `app/assets/brand/` (the plain icon, not the BETA one).
- Feature graphic 1024×500 PNG: to make (logo and the short description on the brand yellow).
- Phone screenshots, 2 to 8, each side at most twice the other. The goldens are 360×640, too small to look sharp: render
  them again at 3× (1080×1920) for these screens, light theme, stable look (no BETA):
  `home_first_run`, `quizzes_screen`, `new_quiz_screen`, `check_screen`, `results_screen`, `item_analysis_light`,
  `settings_screen` (the Save your data part). A real-phone screenshot of the scanner is the best first picture; the
  Realme's 1080×2400 must be cropped to 1080×2160 or less.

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

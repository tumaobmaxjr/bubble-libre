# What's new in the app (short design)

Approved by the owner 2026-12-11.

**Why:** testers (and later Play users) update without reading release notes. After an update the app tells them
once, offline, what changed.

**Approaches considered:**
- *Bundle `CHANGELOG.md` and show its section (chosen):* one text to write, already in teacher words, works offline.
- A separate short note per release: twice the writing, drifts from the CHANGELOG.
- Fetch notes from the website: the app has no INTERNET permission (ADR-0006). Ruled out.

**Design:**
- `app/assets/CHANGELOG.md` is a symlink to the repo's `CHANGELOG.md`, listed in pubspec assets.
- A parser reads `## <version> - <date>` sections with their `### Added/Changed/Fixed` groups and `- ` bullets
  (continuation lines joined). Text before the first `###` (such as "The first build for testers.") is kept as an intro.
- On Home (Quizzes) the first open after an update shows a sheet "What's new in <version>" with every section newer than
  the version last seen, and one button, Got it. Seen version is stored in pref `whats_new_seen` (versionName).
- A new install shows nothing: if `whats_new_seen` is missing and the app has no quiz and no class, it stores the
  current version silently. If it is missing but there is data (an update from beta.3 or older), it shows the current
  version's section only.
- A version with no CHANGELOG section shows nothing and is stored as seen.
- Settings -> About gets a row "What's new" that opens the whole changelog, newest first.

**Non-goals:** markdown links or formatting beyond bullets; any network fetch; per-language text.

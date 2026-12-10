# Phase 2.5: automatic backup and gradebook in a folder on the phone (design, draft)

Owner, 2026-12-05 and 2026-12-10. Offline: no INTERNET permission (ADR-0006).

## Why
- A teacher loses everything on an uninstall, a data clear or a bad update. Today the backup only happens when they
  remember to tap Back up.
- Teachers want to see the results after scanning without opening the app: in a folder on the phone, on a computer, or
  in Google Drive.

## The folder

The teacher picks it once, with Android's folder picker.

```
BubbleLibre/
  Gradebook.xlsx                        one file, every class
  Backups/
    BubbleLibre backup 2026-12-10.xlsx  one per day, the newest 10 kept
    BubbleLibre backup 2026-12-09.xlsx
    ...
```

### Gradebook.xlsx
- One tab per class.
- Students are rows and quizzes are columns. It is the same file as today's Export gradebook (`lib/data/gradebook_xlsx.dart`).
- A sheet not yet checked says "To check", never a wrong score.
- A new quiz becomes a new column. There is no new file per quiz.
- Item analysis stays in the app and is not in the file.
- One file for every class on the phone. No school year in the name: schools start their year in different months
  (owner, 2026-12-10). Last year's classes stay in it until the teacher deletes them.

### Backups/
- The whole backup: classes, students, quizzes, keys, every scanned sheet with its photo. Restore brings everything back.
- One file per day. A later backup on the same day replaces that day's file.
- Only the newest 10 are kept. Only files the app made are deleted.

## When it runs
- When the teacher leaves the app (Home button, switching apps, locking the phone) and there are sheets not yet in a
  backup. Android gives no warning before an uninstall, a data clear or an update, so leaving the app is the last sure
  moment.
- The gradebook and the backup are written together.
- Safe if Android kills the app halfway: each file is written whole under a temporary name first, then put in place of
  the old one. A half-written file never replaces a good one. If it did not finish, it runs again the next time the
  teacher leaves.

## In the app
- **Settings:** a "Backup folder" row picks or changes the folder. Its second line says "Last backup: today, on this
  phone".
- **Home's reminder card** stays only for a teacher who has not set a folder.
- **Restore** offers the files in `Backups/` first.
- **Said plainly in the app:** a backup on this phone does not survive a lost or broken phone. Copy it to a computer or
  Drive now and then. Phase 5 adds Drive.
- If the folder was deleted or its permission is gone, Settings says so and asks for the folder again. The Home card comes
  back.

## Approaches (for writing into the folder)
1. **Chosen: a small Kotlin addition to `MainActivity`'s existing channel.** It opens the folder picker, keeps the
   permission, copies a finished file in, and deletes old backups. No new dependency.
2. `file_picker` (already used): it cannot write into a picked folder on Android 11 and later.
3. A pub plugin for Android's storage framework: most are unmaintained, and it is one more dependency.

## Not in this phase
- Report-card PDFs, and a folder per school year or per class. The owner wants few files.
- Upload to Google Drive (Phase 5). To try: whether Google Drive shows up in the folder picker on the Realme. If it does,
  the folder can live in Drive with no extra work.

## Status
Approved by the owner, 2026-12-10. Plan: `docs/superpowers/plans/2026-12-10-auto-backup.md`.

## Addendum, 2026-12-10: "Save to a folder", read-only (owner, after the Realme test)
- The owner found four look-alike backup rows confusing, and asked for "sync". We settled on one direction only: most
  teachers keep their own Excel gradebooks and will read and copy from ours, or type. The file is not for editing, and
  nothing in it comes back to the app. Two-way sync is out of scope.
- Settings, "Your data": **Save to a folder** (the folder row), then **Restore**. A new "More ways" section below holds
  **Share a backup file** (was "Back up everything") and **Export gradebook**.
- The folder row's second line says `Last saved: today` (yesterday, N days ago) when the last mark came from the folder.
- Note under the row: `The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app.`
- `Gradebook.xlsx` in the folder: every tab protected (cells can be selected and copied, not edited; no password: it
  guards against accidents, not people), and a first line on each tab: `Made by BubbleLibre. To change a score,
  change it in the app; this file is rewritten each time.`
- To check on the Realme: whether Google Sheets keeps the protection.

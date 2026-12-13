# ADR-0010: Copies to folders the teacher picks, still offline

**Status:** Accepted · **Date:** 2026-12-10 · **Amends:** ADR-0006

## Context

A teacher loses everything on an uninstall, a cleared app, a bad update or a lost phone, and the
backup used to happen only when they remembered to tap it. Teachers also want to see the results
outside the app, on a computer or in Google Drive. ADR-0006 keeps the app offline, and the owner
chose to keep it that way: a Drive sign-in (and the Drive "Lock" that would need it) was weighed
and turned down.

## Decision

- The app still declares no `INTERNET` permission and holds no account or sign-in.
- In Settings → Save your data, the teacher may pick a folder **on this phone**, a folder **in the
  cloud**, or both, through Android's folder picker (a persisted folder permission). A cloud folder
  belongs to a cloud app such as Google Drive; that app, under the teacher's own account, does the
  upload. BubbleLibre only writes files into the folder.
- Into each folder the app writes `BubbleLibre/Gradebook.xlsx` (every class) and
  `BubbleLibre/Backups/BubbleLibre backup <date>.xlsx` (the whole backup, newest 10 kept). The
  gradebook is updated a few seconds after a change and the backup about a minute after scanning
  stops and when the teacher leaves the app. Existing files are updated in place.
- The gradebook in a folder is for reading and copying. Nothing comes back from it to the app. If a
  teacher edits it anyway, their copy is kept as "Gradebook (your edits, <date>)" and never overwritten.
- Android Auto Backup stays off: nothing goes to a cloud the teacher did not pick.

## Consequences

- "No student data leaves the phone" is now "the app sends nothing; copies go only to folders the
  teacher picks". A cloud folder holds names, IDs and sheet photos inside the backup file, in the
  teacher's own account. The privacy page and the website say so (bubblelibre-website #20).
- The guarantee is still checkable: the manifest has no `INTERNET` permission.
- The app cannot know whether the cloud app has uploaded yet; "Saved" means written into the folder.
- A Google Sheets user can edit a cloud copy (Sheets ignores Excel's sheet protection); the
  "your edits" rule keeps that safe.
- Design and rulings: `docs/superpowers/specs/2026-12-10-auto-backup-design.md`.

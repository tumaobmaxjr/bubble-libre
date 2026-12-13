# Automatic backup and gradebook in a folder: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The teacher picks a folder once. From then on, each time they leave the app with new sheets, the app writes that day's backup and the gradebook into the folder, and keeps the newest 10 backups.

**Architecture:**
- Pure Dart rules (file names, which backups to prune) live in `lib/data/auto_backup.dart`.
- The Android storage calls live in a new `bubblelibre/folder` channel in `MainActivity.kt`. Dart reaches it through a small `BackupFolder` class behind a provider, so tests use an in-memory fake.
- `runAutoBackup` reuses `writeBackupXlsx` and `gradebookXlsx` unchanged. An `AppLifecycleListener` in `main.dart` runs it when the app is hidden.

**Tech Stack:** Flutter/Dart, drift, Riverpod, Kotlin (`DocumentsContract`, no new dependency).

**Spec:** `docs/superpowers/specs/2026-12-10-auto-backup-design.md`

## Global Constraints
- No INTERNET permission and no new pub or Gradle dependency.
- Folder layout inside the picked folder:
  - `BubbleLibre/Gradebook.xlsx`;
  - `BubbleLibre/Backups/BubbleLibre backup <YYYY-MM-DD>.xlsx`.
- No school year anywhere: schools start their year in different months.
- Keep the newest 10 backups. Delete only names that match `^BubbleLibre backup \d{4}-\d{2}-\d{2}\.xlsx$`.
- A file is written as `<name>.partial` and renamed over `<name>` only when whole. A half-written file never replaces a good one.
- It runs only when a folder is set and `sheetsSince > 0`. Afterwards it calls `markBackedUp()`.
- School and teacher at the top of each tab come from the prefs `backup_school` and `backup_teacher` (blank if unset). The app never asks while leaving.
- Prefs:
  - `backup_folder_uri`: the tree URI;
  - `backup_folder_name`: shown in Settings;
  - `backup_folder_lost`: `'1'` when a write found no permission or no folder.
- Copy, exact:
  - Settings row title: `Backup folder`;
  - subtitle when not set: `Not set. Pick one and backups happen by themselves.`;
  - subtitle when set: the folder name;
  - subtitle when lost: `Folder not found. Pick it again.`;
  - the last-backup line with a folder: `Last backup: today, on this phone`, and so on for yesterday and `N days ago`;
  - the note under the row: `A backup on this phone is lost with the phone. Copy it to a computer or Drive now and then.`
- English UI, as in the rest of the app. Screen-reader labels on every new row.

## Review Focus
1. **The folder was deleted, or its permission was taken away in Android settings.**
   - No crash and no error shown while leaving.
   - `backup_folder_lost` = `'1'`; Settings shows `Folder not found. Pick it again.`; the Home card can show again.
   - Test in Task 3.
2. **Leaving the app while a manual backup, restore or export runs, or leaving twice fast.**
   - The second run does nothing: it goes through `runExclusive`.
   - Test in Task 3.
3. **The teacher's own files in `Backups/`, a leftover `.partial` from a killed run, or more than 10 backups.**
   - Only matching names are pruned, the newest first kept.
   - `.partial` files of ours are deleted on the next run.
   - Test in Task 1.
4. **No classes yet but some sheets** (scan-anywhere sheets).
   - The backup is written and the gradebook skipped, since a workbook with no tabs will not open.
   - Test in Task 3.
5. **The same day twice.**
   - The second run replaces that day's file; there are never two files for one day.
   - Test in Task 3.

---

### Task 1: The rules: names, pruning, and what Home and Settings say

**Files:**
- Create: `app/lib/data/auto_backup.dart`
- Modify: `app/lib/data/backup_reminder.dart` (BackupState, `showBackupCard`, `lastBackupLine`)
- Modify: `app/lib/data/db.dart:650-663` (`backupState()` fills the new fields)
- Test: `app/test/data/auto_backup_test.dart` (new), `app/test/data/backup_reminder_test.dart`

**Interfaces:**
- Produces:
  - `String backupFileName(DateTime day)` returns `'BubbleLibre backup 2026-12-10.xlsx'`.
  - `const gradebookFolderFileName = 'Gradebook.xlsx';`
  - `List<String> backupsToDelete(List<String> names, {int keep = 10})`: our dated names past the newest `keep`, plus our `.partial` names.
  - BackupState gains `bool folderSet, bool folderLost`.

- [ ] **Step 1: Write the failing tests**
  - `auto_backup_test.dart` checks:
    - `backupFileName(DateTime(2026,1,5))=='BubbleLibre backup 2026-01-05.xlsx'`.
  - The prune test takes 12 dated names, plus `'notes.xlsx'`, `'BubbleLibre backup copy.xlsx'` and `'BubbleLibre backup 2026-12-01.xlsx.partial'`. It expects the 2 oldest dated names and the `.partial` name, and nothing else.
  - The prune order comes from the date in the name, not the list order.
  - In `backup_reminder_test.dart`, `state()` gets `folderSet`/`folderLost` (default false). It checks:
    - `shows(state(last: 30, folderSet: true))` is false;
    - `shows(state(last: 30, folderSet: true, folderLost: true))` is true;
    - `lastBackupLine(state(last: 0, folderSet: true), now)=='Last backup: today, on this phone'`.

- [ ] **Step 2: Run them to see them fail**
  - Run: `cd app && flutter test test/data/auto_backup_test.dart test/data/backup_reminder_test.dart`
  - Expected: compile errors for the new names.

- [ ] **Step 3: Implement the functions in `auto_backup.dart`, then the new fields in `backup_reminder.dart` and `db.dart`**
  - `showBackupCard` returns false when `folderSet && !folderLost`.
  - `lastBackupLine` adds `, on this phone` after the when-word if `folderSet && !folderLost`.
  - `backupState()` reads `folderSet` as pref `backup_folder_uri != null`, and `folderLost` as pref `backup_folder_lost == '1'`.

- [ ] **Step 4: Run them to see them pass, then run the whole suite**
  - Run: `flutter test test/data` (pass), then `flutter test` (goldens unchanged).

- [ ] **Step 5: Commit** `feat(app): the rules for automatic backups: file names and the newest 10`

### Task 2: The folder on Android

**Files:**
- Modify: `app/android/app/src/main/kotlin/org/bubblelibre/bubblelibre/MainActivity.kt` (a new channel `bubblelibre/folder`, `onActivityResult`)
- Create: `app/lib/data/backup_folder.dart`
- Modify: `app/lib/app_state.dart` (`backupFolderProvider`)
- Test: `app/test/data/backup_folder_test.dart`, `app/test/offline_test.dart`

**Interfaces:**
- Produces (Dart, `backup_folder.dart`):
  ```dart
  class FolderLost implements Exception { const FolderLost(); }
  class BackupFolder {
    const BackupFolder([this.channel = const MethodChannel('bubblelibre/folder')]);
    Future<({String uri, String name})?> pick();
    Future<void> write(String uri, String sub, String name, String srcPath);   // sub '' or 'Backups'
    Future<List<String>> list(String uri, String sub);
    Future<void> delete(String uri, String sub, String name);
    Future<void> copyOut(String uri, String sub, String name, String destPath);
  }
  final backupFolderProvider = Provider<BackupFolder>((ref) => const BackupFolder());
  ```
- A `PlatformException` with code `'lost'` becomes `FolderLost`.
- Channel methods and arguments match the Dart names:
  - `pick`: no arguments; returns `{uri, name}` or null;
  - the others take `{uri, sub, name, src|dest}`.

- [ ] **Step 1: Write the failing tests**
  - `backup_folder_test.dart` sets `TestDefaultBinaryMessengerBinding...setMockMethodCallHandler` on `bubblelibre/folder`. It checks:
    - `write('content://t','Backups','a.xlsx','/tmp/a')` sends method `write` with exactly those four arguments;
    - a handler throwing `PlatformException(code:'lost')` makes `write` throw `FolderLost`;
    - `pick()` returning null gives null.
  - `offline_test.dart` checks that MainActivity.kt has `"bubblelibre/folder"`, `takePersistableUriPermission` and `.partial`.

- [ ] **Step 2: Run them to see them fail**
  - Run: `flutter test test/data/backup_folder_test.dart test/offline_test.dart`

- [ ] **Step 3: Implement**
  - **`pick`:**
    - opens `Intent.ACTION_OPEN_DOCUMENT_TREE` and keeps the pending `MethodChannel.Result` until `onActivityResult`;
    - calls `takePersistableUriPermission` with read and write;
    - finds or creates a `BubbleLibre` child, unless the picked folder is already named `BubbleLibre`;
    - returns the tree URI and the picked folder's display name.
  - **The other methods:**
    - find `BubbleLibre`, and `Backups` when `sub` is `Backups`, creating them if missing;
    - work through `DocumentsContract` (`buildChildDocumentsUriUsingTree`, `createDocument`, `renameDocument`, `deleteDocument`).
  - **`write`:**
    - copies `src` into `<name>.partial`, deleting a leftover one first;
    - deletes the old `<name>`, then renames the partial to `<name>`.
  - **Errors:**
    - no persisted permission, or a `FileNotFoundException`/`SecurityException`, answers `result.error("lost", ...)`;
    - IO runs off the main thread with a single-thread executor, and the result is posted back on the main looper.

- [ ] **Step 4: Run the tests to see them pass**
  - Run: `flutter test test/data/backup_folder_test.dart test/offline_test.dart`
  - Run: `cd android && ./gradlew :app:compileDebugKotlin` (with the env from `docs/RELEASING.md`). Expected: BUILD SUCCESSFUL.

- [ ] **Step 5: Commit** `feat(android): pick a folder once and write files into it safely`

### Task 3: Back up on leaving the app

**Files:**
- Modify: `app/lib/data/auto_backup.dart` (`runAutoBackup`)
- Modify: `app/lib/main.dart` (`AppLifecycleListener(onHide:)` in `BubbleLibreApp`, which becomes a `ConsumerStatefulWidget`)
- Test: `app/test/data/auto_backup_test.dart` with a `FakeBackupFolder` (an in-memory `Map<String, Map<String, List<int>>>` by sub, which throws `FolderLost` when `lost` is set)

**Interfaces:**
- Consumes:
  - from Task 1, the names, `backupsToDelete` and `backupState()`;
  - from Task 2, `BackupFolder` and `FolderLost`;
  - `writeBackupXlsx(db, path, school:, teacher:)`, `gradebooks(db)`, `gradebookXlsx(books, school:, teacher:, now:)`;
  - `runExclusive` from `widgets/backup_sheet.dart`.
- Produces: `Future<bool> runAutoBackup(AppDb db, BackupFolder folder, Directory temp, DateTime now)`. It returns true if it wrote a backup. A run through `runExclusive` that was skipped also returns false.

- [ ] **Step 1: Write the failing tests** (db made the way `test/data/backup_xlsx_test.dart` makes it)
  - **`no folder: nothing written`:** without `backup_folder_uri` it returns false.
  - **`no new sheets: nothing written`:** `sheetsSince == 0` returns false and the fake stays empty.
  - **`writes backup and gradebook`:** with a class, a quiz and a sheet:
    - the fake has `Backups/BubbleLibre backup 2026-12-10.xlsx` and `Gradebook.xlsx`;
    - `backupState().sheetsSince == 0` afterwards.
  - **`same day replaces`:** with a second sheet and a second run, there is still one dated file in `Backups`.
  - **`prunes to 10`:** the fake holds 12 older dated backups plus `notes.xlsx`; after a run there are 10 dated files, and `notes.xlsx` is still there.
  - **`sheets but no class: backup only`:** no gradebook file is written.
  - **`folder lost`:**
    - `fake.lost = true` gives false, no throw, and pref `backup_folder_lost == '1'`;
    - `backupState().sheetsSince` is unchanged.
  - **`busy: skipped`:** started inside `runExclusive(() => completer.future)`, it returns false.
  - **Temp files:** none are left in `temp` after any run.

- [ ] **Step 2: Run them to see them fail**
  - Run: `flutter test test/data/auto_backup_test.dart`

- [ ] **Step 3: Implement `runAutoBackup`**
  - The order:
    1. write the backup to `temp/auto-backup/`;
    2. write it into the folder;
    3. write the gradebook if `gradebooks(db)` is not empty;
    4. list `Backups` and delete `backupsToDelete`;
    5. `markBackedUp()`;
    6. clear `backup_folder_lost`.
  - `FolderLost` sets the pref and returns false. Any other error is caught, logged with `debugPrint` with no names, and returns false.
  - The gradebook holds every class, as Export gradebook does.
  - Add `auto-backup` to the temp folders that `recoverDbFiles` clears (`app_state.dart:221`).
  - In `main.dart`:
    - `onHide` calls `runAutoBackup(ref.read(dbProvider), ref.read(backupFolderProvider), await ref.read(tempDirProvider)(), DateTime.now())`;
    - then invalidates nothing, since the screens reload on resume.

- [ ] **Step 4: Run them to see them pass, then run `flutter test`**

- [ ] **Step 5: Commit** `feat(app): leaving the app with new sheets backs up and writes the gradebook into the folder`

### Task 4: Settings, Home and Restore

**Files:**
- Modify: `app/lib/screens/settings_screen.dart`:
  - a `Backup folder` row as the first row under "Your data", with the note under it;
  - `_restore` first offers the folder's backups.
- Create: `app/lib/widgets/restore_sheet.dart`. It is a bottom sheet listing the folder's backups, newest first, as `Dec 10, 2026` labels, plus a last row `Choose another file`.
- Test: `app/test/screens/backup_folder_settings_test.dart`, and the goldens `settings_screen`, `settings_backup` (+dark), plus a new `restore_sheet` golden.

**Interfaces:**
- Consumes:
  - `backupFolderProvider`, the prefs, and `backupState()` from Tasks 1–2;
  - `pickBackupProvider` stays for `Choose another file`.
- Produces: `Future<String?> showRestoreSheet(BuildContext context, List<String> names)` returns the chosen name, `''` for Choose another file, or null on cancel.

- [ ] **Step 1: Write the failing widget tests**, using `pumpScreen` and a `FakeBackupFolder` override
  - The row reads `Not set. Pick one and backups happen by themselves.`
  - A tap with the fake's `pick` returning `(uri:'content://x', name:'Documents')` saves both prefs and shows `Documents`.
  - With `backup_folder_lost='1'`, it shows `Folder not found. Pick it again.`
  - With a folder set and 2 backups in the fake, a tap on `Restore from a file`:
    - shows `Dec 10, 2026` above `Dec 9, 2026` and `Choose another file`;
    - choosing `Dec 10, 2026` calls `copyOut` into temp, then the usual check runs.
  - The row's semantics label is `Backup folder, <subtitle>`.

- [ ] **Step 2: Run them to see them fail**

- [ ] **Step 3: Implement**
  - Picking a folder:
    - sets `backup_folder_uri` and `backup_folder_name`;
    - deletes `backup_folder_lost`;
    - then runs `runAutoBackup` at once if there are sheets not in a backup, behind `withProgress(..., 'Making the backup…')`.
  - Restore from the folder copies the chosen file into `temp/restoring-backup/`. It then continues through the existing `isZipFile`/`extractBackupDb` path, using that copy as `picked`.
  - The Home card needs no change beyond Task 1.

- [ ] **Step 4: Run the tests, regenerate the touched goldens with `flutter test --update-goldens <files>`, look at each PNG, and run `flutter test` and `flutter analyze`**

- [ ] **Step 5: Commit** `feat(app): Settings picks the backup folder, and Restore offers its backups first`

### Task 5: On the Realme, then wrap up

- [ ] **Step 1:** Build a split-per-abi release (with `key.properties` copied in, then removed) and install it on the Realme with `adb install -r`. Expected: `Success` and the data kept.
- [ ] **Step 2:** With the owner, on the phone:
  1. pick a folder;
  2. scan one sheet;
  3. press Home;
  4. in the Files app, see `BubbleLibre/Backups/BubbleLibre backup <today>.xlsx` and `BubbleLibre/Gradebook.xlsx`;
  5. open the gradebook in Sheets or Excel;
  6. Restore from the folder.

  Also check whether Google Drive is offered in the folder picker, and write the answer in the spec.
- [ ] **Step 3:** In `CHANGELOG.md` under Unreleased: `Pick a folder once in Settings: each time you leave the app with new sheets, it saves a backup and the gradebook there, and keeps the last 10 backups.`
- [ ] **Step 4:** Publish an as-built board on the canvas. Open a bubblelibre-website issue (backups and Settings changed; list the goldens touched). Commit, merge into `dev` with the owner's OK, then push.

### Task 6: "Save to a folder", and a read-only gradebook (addendum)

**Files:**
- Modify: `app/lib/data/xlsx_writer.dart` (`workbookParts` / tab XML: optional sheet protection)
- Modify: `app/lib/data/gradebook_xlsx.dart` (`gradebookXlsx` gains `{bool locked = false}`: protection plus the first-line note)
- Modify: `app/lib/data/auto_backup.dart` (the folder gradebook is written with `locked: true`; Export gradebook stays unlocked)
- Modify: `app/lib/data/backup_reminder.dart` (`lastSavedLine`), `app/lib/screens/settings_screen.dart` (rows and sections)
- Test: `app/test/data/gradebook_xlsx_test.dart`, `app/test/data/backup_reminder_test.dart`, `app/test/screens/backup_folder_settings_test.dart`, and the Settings goldens

**Interfaces:**
- `Future<List<int>> gradebookXlsx(List<ClassGradebook> books, {String? school, String? teacher, required DateTime now, bool locked = false})`
- `String lastSavedLine(BackupState s, DateTime now)` gives `Last saved: today` / `yesterday` / `N days ago`.

- [ ] **Step 1: Write the failing tests**
  - Locked workbook:
    - every `xl/worksheets/sheet*.xml` has `<sheetProtection sheet="1"` with no password attribute;
    - edits are blocked;
    - selecting locked and unlocked cells is allowed (`selectLockedCells`/`selectUnlockedCells` absent or "0");
    - the first row of each tab contains `Made by BubbleLibre. To change a score, change it in the app; this file is rewritten each time.`
  - Unlocked: neither the protection nor the note appears, and the output is the same as today.
  - `runAutoBackup` writes a locked gradebook.
  - Settings:
    - the rows read `Save to a folder` and `Restore`, then the eyebrow `More ways` with `Share a backup file` and `Export gradebook`;
    - the folder row's second line is `Last saved: today` after a folder run;
    - the note reads exactly as in the spec addendum.
- [ ] **Step 2: Run them to see them fail**
- [ ] **Step 3: Implement**
  - Keep every existing behaviour of the rows: only titles, order and section change.
  - The `Backup folder` title becomes `Save to a folder`, and its semantics label follows.
  - The lost and not-set subtitles stay as they are.
- [ ] **Step 4: Run the focused tests, regenerate the Settings goldens and look at them, then run `flutter test` and `flutter analyze`**
- [ ] **Step 5: Commit** `feat(app): Save to a folder, with a gradebook that is for reading and copying`

### Task 7: Where it saves, the status, and keeping a teacher's edits (addendum 2)

**Files:**
- Modify: `MainActivity.kt` (`bubblelibre/folder`):
  - `describe(uri)` returns `{where: String, cloud: Boolean}`. The where-text is the provider's app label (resolve the
    authority via `packageManager.resolveContentProvider(...).loadLabel`) and the folder path. For
    `com.android.externalstorage.documents` it is `Phone storage` and the path after `primary:`, split on `/`, with
    `BubbleLibre` appended. `cloud` is false only for externalstorage.
  - `stat(uri, sub, name)` returns `{size, modified}` or null.
  - `rename(uri, sub, from, to)`.
- Modify: `app/lib/data/backup_folder.dart` (the three methods; same lost/io mapping), `app/test/fake_backup_folder.dart`.
- Modify: `app/lib/data/auto_backup.dart`:
  - before writing the gradebook, `stat`; if it exists and differs from pref `gradebook_written` (`'<size>:<modified>'`), rename it to `gradebookEditsName(DateTime now, Set<String> taken)`;
  - after the write, `stat` again and save the pref;
  - prefs `backup_folder_error` (`'1'` on a non-lost failure, cleared on success) and `gradebook_edits_kept` (the kept name, or deleted when a run finds no edit);
  - a `ValueNotifier<bool> autoSaving` that is true while a run is going.
- Modify: `app/lib/data/backup_reminder.dart`: `String folderStatusLine(BackupState s, DateTime now, {required bool saving})` following the spec's order. BackupState gains `bool folderError` and `String? editsKept`.
- Modify: `app/lib/screens/settings_screen.dart`:
  - the folder row gets a ⟳ icon;
  - the where-line comes from `describe` (☁ if cloud, else 📱), loaded with the screen; if `describe` fails, it shows the saved folder name;
  - the status line rebuilds on `autoSaving`.
- Test: `auto_backup_test.dart`, `backup_folder_test.dart`, `backup_reminder_test.dart`, `backup_folder_settings_test.dart`, the Settings goldens.

**Interfaces:**
- `Future<({String where, bool cloud})> describe(String uri)`
- `Future<({int size, int modified})?> stat(String uri, String sub, String name)`
- `Future<void> rename(String uri, String sub, String from, String to)`
- `String gradebookEditsName(DateTime day, Set<String> taken)` gives `'Gradebook (your edits, Dec 10).xlsx'`, then `'... Dec 10 2).xlsx'`.

- [ ] **Step 1: Write the failing tests**
  - Edit detection:
    - a gradebook changed in the fake after a run (different bytes, hence a different size or a bumped modified) is renamed to `Gradebook (your edits, Dec 10).xlsx`;
    - a new `Gradebook.xlsx` is written;
    - `editsKept` is set, and the next clean run clears it.
  - An unchanged gradebook is simply replaced.
  - No pref yet (the first run after updating): no rename.
  - Each status line in the spec's order, with exact copy.
  - The row shows `Phone storage › Documents › BubbleLibre` or `Google Drive › BubbleLibre` from the fake's `describe`.
  - The Dart channel tests cover the three new methods' arguments and the lost/io mapping.
- [ ] **Step 2: Run them to see them fail**
- [ ] **Step 3: Implement.** The Kotlin `rename` keeps Task 2's rules: catch everything, so a failed rename answers `io` and loses nothing. If the edit rename fails, do not overwrite: skip the gradebook this run and set `backup_folder_error`.
- [ ] **Step 4: Focused tests, Settings goldens regenerated and looked at, then `flutter test` and `flutter analyze`, and one Kotlin compile check**
- [ ] **Step 5: Commit** `feat(app): Save to a folder shows where and how it is doing, and never overwrites a teacher's edit`

### Task 8: Two places, phone and cloud (addendum 3)
- Prefs per place, prefix `phone_` / `cloud_` (`*_folder_uri`, `*_folder_name`, `*_folder_lost`, `*_folder_error`, `*_gradebook_written`, `*_gradebook_edits_kept`, `*_last_saved_at`), with a one-time migration of the single-folder prefs to the place `describe(uri).cloud` says.
- `runAutoBackup` saves to every set place. A failure in one place never stops the other. `markBackedUp` happens when at least one place got the backup.
- Settings shows two rows under `Save your data`: `📱 On this phone` and `☁️ In the cloud`, each with where, status, Pick/Change, and `Turn off`.
- A pick whose `describe().cloud` does not match the row is refused with a snackbar: `That folder is on this phone. Pick one in Google Drive or another cloud.` or `That folder is in the cloud. Pick one on this phone.`, and the prefs stay unchanged.
- The restore sheet lists the backups of both places, newest first, each tagged 📱/☁️.
- Restore carry-over covers the new prefs.
- Tests cover: the migration (cloud and phone), saving to both, one place lost while the other saves, the mismatch refusal, turning off, the restore list from both places, and the Settings goldens.

### Task 9: Write into the existing file (addendum 3)
- Kotlin `write`:
  - when `<name>` exists, open it with mode `"wt"` (falling back to `"rwt"`) and copy `src` in;
  - if neither mode is supported, fall back to the current `.partial` swap;
  - when `<name>` is missing, create it and copy.
- Dart sets pref `<place>_writing=<name>` before a write and clears it after. When the next run finds it set, it skips the edit check for that name.
- Leftover `.partial`/`.old` files from older builds are still pruned.
- Tests cover the `writing` flag. The Kotlin side is covered by a compile check plus the device check.

### Task 10: Update right after scanning (addendum 3)
- An `AutoSaver` listens to drift `tableUpdates` for sheets, quizzes, keys, students and class lists:
  - the gradebook is updated 5 s after the last change, the timer restarting on each change;
  - the full backup runs 60 s after the last saved sheet, and on hide;
  - all of it goes through `runExclusive`.
- Nothing runs while no place is set.
- Status lines: `↻ Saving…` while running; the not-yet-saved line becomes `• Saving soon…` while a timer is pending.
- Tests use `fakeAsync`: a burst of 5 sheets gives one gradebook write; a key edit updates the gradebook; 60 s idle gives one backup; with no place set nothing is written.

### Task 11: Open folder (owner, fourth Realme test)
- Kotlin `bubblelibre/folder` `open(uri)`:
  - builds the BubbleLibre folder's document uri (via the same lookup `bubbleDir` uses), then starts `ACTION_VIEW` with type `DocumentsContract.Document.MIME_TYPE_DIR` and `FLAG_GRANT_READ_URI_PERMISSION`;
  - if no app handles it, launches the provider's own app (`packageManager.getLaunchIntentForPackage` of the package that owns the tree's authority);
  - returns `"folder"`, `"app"` or `"none"`;
  - follows the usual lost/io rules.
- Dart: `Future<String> open(String uri)` on BackupFolder and the fake.
- Settings: the set row's sheet gets `Open folder` as its first item. On `"none"` it shows the snackbar `Couldn't open the folder. Look for BubbleLibre in your Files or Drive app.`, and on FolderLost the usual lost handling.
- Tests: the channel arguments; the sheet item calls `open` with the place's uri; the snackbar on `"none"`.
- One Kotlin compile check.

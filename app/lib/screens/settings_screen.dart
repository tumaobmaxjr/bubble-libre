import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/auto_backup.dart';
import '../data/backup_folder.dart';
import '../data/backup_reminder.dart';
import '../data/backup_xlsx.dart';
import '../data/db.dart';
import '../data/exclusive.dart' show exclusiveBusy;
import '../app_version.dart';
import '../data/quiz_data.dart';
import '../feedback.dart';
import '../open_link.dart';
import '../theme.dart';
import '../widgets/backup_sheet.dart';
import '../widgets/beta_pill.dart';
import '../widgets/board_icons.dart';
import '../widgets/brand_mark.dart';
import '../widgets/gradebook_sheet.dart';
import '../widgets/link_row.dart';
import '../widgets/page.dart';
import '../widgets/restore_sheet.dart';
import '../widgets/ruled.dart';
import '../widgets/paper_switch.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/whats_new_sheet.dart';
import '../whats_new.dart';
import 'support_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _restore(BuildContext context, WidgetRef ref) => runExclusive(() async {
        final messenger = ScaffoldMessenger.of(context);
        final navigator = Navigator.of(context, rootNavigator: true);
        void say(String message) => messenger.showSnackBar(SnackBar(content: Text(message)));
        // This screen is rebuilt on the new database, so read these now.
        final restore = ref.read(restoreDbProvider);
        final clearPicked = ref.read(clearPickedFilesProvider);
        final db = ref.read(dbProvider);
        final tempDir = ref.read(tempDirProvider);
        final freeSpace = ref.read(freeSpaceProvider);
        final folder = ref.read(backupFolderProvider);
        Directory? unpacked, copied;
        try {
          // The places' own backups come first; a lost folder, an empty one or a failure goes to the file picker.
          final backups = <({String place, String name})>[];
          final uris = <String, String>{};
          for (final place in places) {
            final uri = await db.getPref('${place}_folder_uri');
            if (uri == null || await db.getPref('${place}_folder_lost') == '1') continue;
            uris[place] = uri;
            try {
              backups.addAll([for (final n in await folder.list(uri, backupsSub)) if (datedBackupName.hasMatch(n)) (place: place, name: n)]);
            } catch (_) {}
          }
          if (!context.mounted) return;
          final chosen = backups.isEmpty ? (place: '', name: '') : await showRestoreSheet(context, backups);
          if (chosen == null || !context.mounted) return;
          final String? chosenPath;
          if (chosen.name.isEmpty) {
            chosenPath = await ref.read(pickBackupProvider)();
          } else {
            // Not in restoring-backup: unpacking clears that folder, and the copy is what gets unpacked.
            final dir = copied = Directory('${(await tempDir()).path}/restoring-copy');
            try {
              chosenPath = await withProgress(navigator, 'Checking the file…', () async {
                if (await dir.exists()) await dir.delete(recursive: true);
                await dir.create(recursive: true);
                await folder.copyOut(uris[chosen.place]!, backupsSub, chosen.name, '${dir.path}/${chosen.name}');
                return '${dir.path}/${chosen.name}';
              });
            } on FolderLost {
              await db.setPref('${chosen.place}_folder_lost', '1');
              say('Folder not found. Pick it again.');
              return;
            } catch (_) {
              say('Could not open that backup. Try again.');
              return;
            }
          }
          if (chosenPath == null || !context.mounted) return;
          final picked = chosenPath;
          var path = picked;
          var noBackupInside = false;
          final ({int quizzes, int sheets})? held;
          try {
            held = await withProgress(navigator, 'Checking the file…', () async {
              if (await isZipFile(picked)) {
                final dir = unpacked = Directory('${(await tempDir()).path}/restoring-backup');
                if (await dir.exists()) await dir.delete(recursive: true);
                await dir.create(recursive: true);
                path = '${dir.path}/backup.sqlite';
                try {
                  noBackupInside = !await extractBackupDb(picked, path, freeBytes: await freeSpace(dir));
                } finally {
                  // The picker's copy is not needed once unpacked; a big backup would sit on the phone twice.
                  try {
                    await clearPicked();
                  } catch (_) {} // the next launch tries again
                }
                if (noBackupInside) return null;
              }
              return db.backupContents(path);
            });
          } on DamagedBackup {
            say('This backup file is damaged or incomplete. Nothing was changed.');
            return;
          } on FormatException {
            say('That file is not a BubbleLibre backup. Nothing was changed.');
            return;
          } on NotEnoughSpace {
            say('Not enough space on the phone to restore this file. Nothing was changed.');
            return;
          } on FileSystemException {
            say('Not enough space on the phone to restore this file. Nothing was changed.');
            return;
          } catch (_) {
            say('Could not read that file. Nothing was changed. Try again.');
            return;
          }
          if (noBackupInside) {
            say("This Excel file isn't a BubbleLibre backup.");
            return;
          }
          if (held == null) {
            say('That file is not a BubbleLibre backup. Nothing was changed.');
            return;
          }
          if (!context.mounted) return;
          final (:quizzes, :sheets) = held;
          final yes = await showPaperSheet<bool>(
            context,
            (context) => _ReplaceSheet('This backup holds $quizzes ${quizzes == 1 ? 'quiz' : 'quizzes'} and '
                '$sheets ${sheets == 1 ? 'sheet' : 'sheets'}. The quizzes, classes and scanned sheets on '
                'this phone are replaced by the ones in the backup. This cannot be undone.'),
          );
          if (yes != true) return;
          try {
            await withProgress(navigator, 'Restoring…', () => restore(path));
            navigator.popUntil((r) => r.isFirst); // Settings is pushed: Home restarts on the database, so go back to it
            say('Restored from the backup');
          } on RestoreRollbackFailed {
            say('Could not restore that file. Your data is kept: close the app and open it again to bring it back.');
          } catch (_) {
            say('Could not restore that file. Nothing was changed.');
          }
        } finally {
          try {
            await clearPicked();
          } catch (_) {} // the next launch tries again
          try {
            await unpacked?.delete(recursive: true);
          } catch (_) {} // the next launch clears it
          try {
            await copied?.delete(recursive: true);
          } catch (_) {} // the next launch clears it
        }
      });

  /// 'Google Drive › BubbleLibre' or 'Phone storage › Documents › BubbleLibre', stored when the folder was picked; the saved folder name until then.
  static Future<String> _placeWhere(AppDb db, String place) async =>
      await db.getPref('${place}_folder_where') ?? await db.getPref('${place}_folder_name') ?? '';

  /// Stores [described] for [place]'s folder, unless the place was turned off or changed meanwhile.
  static Future<void> _storeWhere(AppDb db, String place, String uri, ({String where, bool cloud}) described) async {
    if (await db.getPref('${place}_folder_uri') != uri) return;
    await db.setPref('${place}_folder_where', described.where);
    if (described.cloud) {
      await db.setPref('${place}_folder_cloud', '1');
    } else {
      await db.deletePref('${place}_folder_cloud');
    }
  }

  /// A set place: pick another folder, or stop saving there.
  Future<void> _placeMenu(BuildContext context, WidgetRef ref, String place) async {
    final db = ref.read(dbProvider);
    // the teacher has seen the "your edits" note
    await db.deletePref('${place}_gradebook_edits_kept');
    await db.deletePref('${place}_gradebook_edits_on');
    if (!context.mounted) return;
    final state = await db.backupState();
    final unsaved = state.sheetsSince > 0 || (place == 'phone' ? state.phone : state.cloud).error;
    if (!context.mounted) return;
    final choice = await showPaperSheet<String>(context, (context) {
      final p = context.palette;
      return Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: RuledList(rows: [
          if (unsaved) RuledRow(title: Text('Save now', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, 'save')),
          RuledRow(title: Text('Open folder', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, 'open')),
          RuledRow(title: Text('Pick another folder', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, 'pick')),
          RuledRow(title: Text('Turn off', style: sheetText(17, color: p.red)), onTap: () => Navigator.pop(context, 'off')),
        ]),
      );
    });
    if (choice == null || !context.mounted) return;
    if (choice == 'pick') return _pickFolder(context, ref, place);
    if (choice == 'save') return _saveNow(context, ref);
    final folder = ref.read(backupFolderProvider);
    if (choice == 'open') return _openFolder(context, db, folder, place);
    // A run in flight must not write this place's prefs back after they are gone: wait for it, then hold the lock.
    while (exclusiveBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await runExclusive(() async {
      final uri = await db.getPref('${place}_folder_uri');
      for (final k in placePrefs(place)) {
        await db.deletePref(k);
      }
      if (uri != null) await releaseUnlessUsed(db, folder, uri);
    });
  }

  /// Saves every set place now, under the same lock as the AutoSaver.
  Future<void> _saveNow(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context), navigator = Navigator.of(context, rootNavigator: true);
    void say(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));
    if (exclusiveBusy) return say('Saving already. It will finish by itself.');
    final db = ref.read(dbProvider), folder = ref.read(backupFolderProvider);
    final temp = await ref.read(tempDirProvider)();
    if (!context.mounted) return;
    if (exclusiveBusy) return say('Saving already. It will finish by itself.');
    final saved = await withProgress(navigator, 'Saving…', () => runAutoBackup(db, folder, temp, DateTime.now(), force: true));
    // the run flags a place that failed; a false with nothing flagged means the lock was taken meanwhile
    if (saved) return say('Saved');
    final lost = [
      for (final p in places)
        if (await db.getPref('${p}_folder_lost') == '1') p,
    ];
    say(switch (lost) {
      [] => "Couldn't save. Check the folder, then tap Save now again.",
      ['phone'] => 'The folder on this phone was not found. Pick it again.',
      ['cloud'] => 'The cloud folder was not found. Pick it again.',
      _ => 'Both folders were not found. Pick them again.',
    });
  }

  Future<void> _openFolder(BuildContext context, AppDb db, BackupFolder folder, String place) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = await db.getPref('${place}_folder_uri');
    if (uri == null) return;
    try {
      if (await folder.open(uri) != 'none') return;
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't open the folder. Look for BubbleLibre in your Files or Drive app.")));
    } on FolderLost {
      await db.setPref('${place}_folder_lost', '1');
    } on PlatformException {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't open the folder. Look for BubbleLibre in your Files or Drive app.")));
    }
  }

  Future<void> _pickFolder(BuildContext context, WidgetRef ref, String place) async {
    final db = ref.read(dbProvider), folder = ref.read(backupFolderProvider), tempDir = ref.read(tempDirProvider);
    final navigator = Navigator.of(context, rootNavigator: true), messenger = ScaffoldMessenger.of(context);
    void say(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));
    final cloud = place == 'cloud';
    try {
      final picked = await folder.pick();
      if (picked == null) return;
      final before = await db.getPref('${place}_folder_uri');
      final described = await folder.describe(picked.uri);
      if (described.cloud != cloud) {
        await releaseUnlessUsed(db, folder, picked.uri);
        return say(cloud ? 'That folder is on this phone. Pick one in Google Drive or another cloud.' : 'That folder is in the cloud. Pick one on this phone.');
      }
      await db.setPref('${place}_folder_uri', picked.uri);
      await db.setPref('${place}_folder_name', picked.name);
      await db.setPref('${place}_folder_lost', '');
      await db.setPref('${place}_folder_error', '');
      await _storeWhere(db, place, picked.uri, described);
      if (before != picked.uri) {
        // The new folder's Gradebook.xlsx is not one this app wrote: the first save keeps it as the teacher's own.
        for (final s in ['gradebook_written', 'gradebook_edits_kept', 'gradebook_edits_on', 'writing']) {
          await db.deletePref('${place}_$s');
        }
      }
      if (before != null && before != picked.uri) await releaseUnlessUsed(db, folder, before);
    } on FolderLost {
      return say('Could not use that folder. Pick another.');
    } on PlatformException {
      return say('Could not use that folder. Pick another.');
    }
    if (!context.mounted) return;
    final temp = await tempDir();
    if (!context.mounted) return;
    // Backs up now, new sheets or not: the new folder must not stay empty.
    final saved = await withProgress(navigator, 'Making the backup…', () => runAutoBackup(db, folder, temp, DateTime.now(), force: true));
    // e.g. the lock was busy: the next run or leaving the app tries again
    if (!saved) await db.setPref('${place}_folder_error', '1');
  }

  Future<void> _pickPaper(BuildContext context, WidgetRef ref) async {
    final paper = await showPaperSheet<String>(context, (context) {
      final p = context.palette;
      return Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12), child: Text('Paper size', style: sheetTitle(p.ink))),
          RuledList(rows: [
            for (final (value, label) in _papers)
              RuledRow(title: Text(label, style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, value)),
          ]),
        ]),
      );
    });
    if (paper != null) await ref.read(dbProvider).setPref('paper', paper);
  }

  static const _papers = [('a4', 'A4'), ('letter', 'Letter')];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final theme = ref.watch(themeModeProvider);
    final showScores = ref.watch(showScoresProvider);
    Text title(String t, {String? say}) => Text(t, semanticsLabel: say, style: sheetText(17, color: p.ink));
    Text small(String t, {String? say}) => Text(t, semanticsLabel: say, style: sheetText(13, color: p.muted));
    // the status's leading sign drawn as the app's own icon, so it shows on every phone and in the goldens (#19)
    Widget statusLine(String status) {
      final icon = switch (status.characters.first) { '⚠' => BoardIcons.warning, '↻' => BoardIcons.sync, '✓' => BoardIcons.check, _ => null };
      if (icon == null) return small(status);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: icon(size: 13, color: p.muted)),
        Expanded(child: small(status.substring(status.characters.first.length).trimLeft())),
      ]);
    }
    Text value(String t) => Text(t, style: sheetText(16, weight: FontWeight.w800, color: p.muted));
    Widget chevron() => BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2);
    return TitledPage(
      title: 'Settings',
      bottomBar: const AppBottomBar(),
      body: _DescribeOnce(
        child: Live(
        load: (db) async {
          return (
            await ref.read(scanFeedbackProvider).mode(),
            await db.getPref('paper'),
            await db.backupState(),
            (await db.allClassLists()).isNotEmpty,
            {for (final p in places) p: await _placeWhere(db, p)},
          );
        },
        builder: (context, (FeedbackMode, String?, BackupState, bool, Map<String, String>) data) {
          final (mode, chosenPaper, backup, hasClasses, where) = data;
          final paper = chosenPaper ?? defaultPaper(View.of(context).platformDispatcher.locale);
          Future<void> setMode(FeedbackMode m) => ref.read(scanFeedbackProvider).setMode(m);
          void setBeep(bool on) => setMode(FeedbackMode.of(beeps: on, vibrates: mode.vibrates));
          void setVibrate(bool on) => setMode(FeedbackMode.of(beeps: mode.beeps, vibrates: on));
          return ListView(children: [
            const Eyebrow('Appearance', padding: _eyebrow),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: _Appearance(current: theme, onPick: ref.read(themeModeProvider.notifier).set),
            ),
            const Eyebrow('After each scan', padding: _eyebrow),
            RuledList(rows: [
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.speaker),
                title: title('Beep', say: 'Beep, a short tone confirms a saved sheet'),
                trailing: PaperSwitch(value: mode.beeps, onChanged: setBeep),
                onTap: () => setBeep(!mode.beeps),
              ),
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.vibrate),
                title: title('Vibrate', say: 'Vibrate, useful in a noisy classroom'),
                trailing: PaperSwitch(value: mode.vibrates, onChanged: setVibrate),
                onTap: () => setVibrate(!mode.vibrates),
              ),
            ]),
            const Eyebrow('Privacy', padding: _eyebrow),
            RuledList(rows: [
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.eyeOff),
                title: Text('Show scores in lists', style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
                subtitleGap: 2,
                subtitle: small('Off: scores show only when you open a student'),
                trailing: PaperSwitch(key: const Key('show-scores-switch'), value: showScores, onChanged: ref.read(showScoresProvider.notifier).set),
                onTap: () => ref.read(showScoresProvider.notifier).set(!showScores),
              ),
            ]),
            const Eyebrow('Printing', padding: _eyebrow),
            RuledList(rows: [
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.paper),
                title: title('Paper size', say: 'Paper size, used for answer sheets and student summaries'),
                trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                  value(_papers.firstWhere((e) => e.$1 == paper, orElse: () => _papers.first).$2),
                  chevron(),
                ]),
                onTap: () => _pickPaper(context, ref),
              ),
            ]),
            const Eyebrow('Save your data', padding: _eyebrow),
            Container(
              margin: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
              child: Row(spacing: 10, children: [
                BoardIcons.lock(size: 18, color: p.ink),
                Expanded(
                  child: Text('Works offline. Copies go only to the folders you pick.',
                      semanticsLabel: 'The app works with no signal. Your data is copied only to the folders you pick.',
                      style: sheetText(14, color: p.ink)),
                ),
              ]),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([autoSaving, autoPending]),
              builder: (context, _) {
                final saving = autoSaving.value, pending = autoPending.value;
                return RuledList(rows: [
                  for (final (place, label, icon, state, empty) in [
                    ('phone', 'On this phone', BoardIcons.phone, backup.phone, 'Not set. Tap to pick a folder.'),
                    ('cloud', 'In the cloud', BoardIcons.cloud, backup.cloud, 'Not set. Tap to pick a folder in Google Drive.'),
                  ])
                    () {
                      final status = folderStatusLine(backup, state, DateTime.now(), saving: saving, pending: pending);
                      final says = state.set ? where[place]! : empty;
                      return RuledRow(
                        gap: 14,
                        leading: IconTile(icon),
                        title: Text(label,
                            semanticsLabel: '$label, $says${status == null ? '' : ', ${status.replaceFirst(RegExp(r'^\S+\s'), '')}'}', style: sheetText(17, color: p.ink)),
                        subtitleGap: 2,
                        subtitle: ExcludeSemantics(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [small(says), if (status != null) statusLine(status)]),
                        ),
                        trailing: chevron(),
                        onTap: () => state.set ? _placeMenu(context, ref, place) : _pickFolder(context, ref, place),
                      );
                    }(),
                ]);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 12),
              child: small("The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app."),
            ),
            RuledList(rows: [
              RuledRow(gap: 14, leading: IconTile(BoardIcons.restore), title: title('Restore'), trailing: chevron(), onTap: () => _restore(context, ref)),
            ]),
            const Eyebrow('More ways', padding: _eyebrow),
            RuledList(rows: [
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.export),
                title: title('Share a backup file'),
                subtitleGap: 2,
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  small('To restore on a new phone. Includes sheet photos.'),
                  small(lastBackupLine(backup, DateTime.now())),
                ]),
                trailing: chevron(),
                onTap: () => backUpToFile(context, ref),
              ),
              // off until there is a class: muted, no chevron, nothing to tap
              RuledRow(
                gap: 14,
                leading: IconTile(BoardIcons.list, color: hasClasses ? null : p.muted),
                title: Text('Export gradebook',
                    semanticsLabel: hasClasses ? null : 'Export gradebook, no classes yet', style: sheetText(17, color: hasClasses ? p.ink : p.muted)),
                subtitleGap: 2,
                subtitle: hasClasses ? small('Scores for school forms. Can\'t be restored.') : ExcludeSemantics(child: small('No classes yet')),
                trailing: hasClasses ? chevron() : null,
                onTap: hasClasses ? () => exportGradebook(context, ref) : null,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
              // The canvas has this warning; the backup holds every name.
              child: Row(spacing: 8, children: [
                BoardIcons.shield(size: 16, color: p.muted),
                Expanded(
                  child: small('Exports show names and IDs. Staff only.',
                      say: 'Exports include full student names and IDs. Share them only with school staff.'),
                ),
              ]),
            ),
            const Eyebrow('Help and support', padding: _eyebrow),
            RuledList(rows: [
              LinkRow(
                icon: BoardIcons.heart,
                title: 'Support BubbleLibre',
                said: 'Support BubbleLibre, opens a screen',
                subtitle: small('Buy me a coffee'),
                trailing: chevron(),
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SupportScreen())),
              ),
              LinkRow(
                icon: BoardIcons.flag,
                title: 'Report a problem',
                said: 'Report a problem, opens the website\'s form in your browser. $privacyWarning',
                subtitle: const PrivacyWarning(),
                onTap: () => openLink(context, reportUrl(versionQuery(ref.read(appVersionProvider).value ?? pubspecVersion)), noBrowser),
              ),
              const MessageDeveloperRow(),
            ]),
            const Eyebrow('About', padding: _eyebrow),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 2, gutter, 14),
              child: Row(spacing: 14, children: [
                const BrandMark(size: 36),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Wrap: at big text the pill goes under the name instead of past the edge
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('BubbleLibre', style: sheetText(17, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.17)),
                      const BetaPill(),
                    ]),
                    // its own consumer: the version arriving must not rebuild the whole screen
                    Consumer(builder: (context, ref, _) => small('Version ${ref.watch(appVersionProvider).value ?? pubspecVersion}')),
                    Consumer(builder: (context, ref, _) => watchBeta(ref) ? Padding(padding: const EdgeInsets.only(top: 6), child: small(betaNote)) : const SizedBox.shrink()),
                  ]),
                ),
              ]),
            ),
            RuledList(rows: [
              LinkRow(
                icon: BoardIcons.sparkle,
                title: "What's new",
                said: "What's new, what changed in each version",
                subtitle: small('What changed in each version'),
                trailing: BoardIcons.chevronRight(size: 18, color: p.muted),
                onTap: () async {
                  final sections = parseChangelog(await rootBundle.loadString('assets/CHANGELOG.md'));
                  if (context.mounted && sections.isNotEmpty) await showWhatsNew(context, sections, title: "What's new");
                },
              ),
              for (final (icon, name, line, url) in [
                (BoardIcons.book, 'How to use', 'Make, print, scan and check a quiz', guideUrl),
                (BoardIcons.info, 'About BubbleLibre', 'What it does and who makes it', aboutUrl),
                (BoardIcons.shield, 'Privacy', 'What the app keeps, and where', privacyUrl),
                (BoardIcons.globe, 'Website', 'bubblelibre.vercel.app', websiteUrl),
              ])
                LinkRow(icon: icon, title: name, said: '$name, opens in your browser', subtitle: small(line), onTap: () => openLink(context, url, noBrowser)),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 18),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                BoardIcons.lock(size: 16, color: p.muted),
                Expanded(child: small('These open in your browser. The app itself never goes online.')),
              ]),
            ),
          ]);
        },
        ),
      ),
    );
  }
}

const _eyebrow = EdgeInsets.fromLTRB(gutter, 24, gutter, 8);

/// Light, Dark or System: a soft pill with 48 high choices, 14/700 with an icon.
/// Describes, once when Settings opens, the folders picked by an older build and stores the answer;
/// Settings itself only reads prefs, so a slow provider or a save in flight never holds it up.
class _DescribeOnce extends ConsumerStatefulWidget {
  const _DescribeOnce({required this.child});

  final Widget child;

  @override
  ConsumerState<_DescribeOnce> createState() => _DescribeOnceState();
}

class _DescribeOnceState extends ConsumerState<_DescribeOnce> {
  @override
  void initState() {
    super.initState();
    _backfill(ref.read(dbProvider), ref.read(backupFolderProvider));
  }

  Future<void> _backfill(AppDb db, BackupFolder folder) async {
    for (final place in places) {
      try {
        final uri = await db.getPref('${place}_folder_uri');
        if (uri == null || await db.getPref('${place}_folder_lost') == '1' || await db.getPref('${place}_folder_where') != null) continue;
        await SettingsScreen._storeWhere(db, place, uri, await folder.describe(uri));
      } catch (e) {
        debugPrint('describe failed: ${e.runtimeType}'); // the row keeps the folder name
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Appearance extends StatelessWidget {
  const _Appearance({required this.current, required this.onPick});
  final ThemeMode current;
  final ValueChanged<ThemeMode> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final options = [(ThemeMode.light, 'Light', BoardIcons.sun), (ThemeMode.dark, 'Dark', BoardIcons.moon), (ThemeMode.system, 'System', BoardIcons.halfCircle)];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(color: p.soft, shape: const StadiumBorder()),
      child: Row(spacing: 4, children: [
        for (final (mode, label, icon) in options)
          Expanded(
            child: Semantics(
              inMutuallyExclusiveGroup: true,
              checked: mode == current,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(mode),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(color: mode == current ? p.ink : null, shape: const StadiumBorder()),
                  child: ExcludeSemantics(
                    child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                      icon(size: 18, color: mode == current ? p.paper : p.ink),
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: sheetText(14, weight: FontWeight.w700, color: mode == current ? p.paper : p.ink)))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Asks before a restore replaces what is on the phone. Pops true to go ahead.
class _ReplaceSheet extends StatelessWidget {
  const _ReplaceSheet(this.body);
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Row(spacing: 10, children: [
          Icon(Icons.error_outline, size: 22, color: p.red),
          Expanded(child: Text('Replace everything on this phone?', style: sheetTitle(p.ink))),
        ]),
        Text(body, style: sheetText(16, color: p.ink).copyWith(height: 1.5)),
        // the safe choice is the filled one; the one that cannot be undone is outlined in red, as on Delete class
        FilledButton(style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)), onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        DangerButton('Replace', onPressed: () => Navigator.pop(context, true)),
      ]),
    );
  }
}

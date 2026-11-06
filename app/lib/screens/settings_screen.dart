import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/backup_xlsx.dart';
import '../data/quiz_data.dart';
import '../feedback.dart';
import '../theme.dart';
import '../widgets/backup_sheet.dart';
import '../widgets/brand_mark.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import '../widgets/ruled.dart';
import '../widgets/paper_switch.dart';
import '../widgets/app_bottom_bar.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// A backup or restore is running. Static: a restore rebuilds this screen on the new database.
  static bool _running = false;

  /// Runs [work] unless a backup or restore is already running, whose second tap does nothing.
  static Future<void> _once(Future<void> Function() work) async {
    if (_running) return;
    _running = true;
    try {
      await work();
    } finally {
      _running = false;
    }
  }

  /// Runs [work] behind a dialog the teacher cannot dismiss, so nothing else can be reached meanwhile.
  static Future<T> _withProgress<T>(NavigatorState navigator, String label, Future<T> Function() work) async {
    final route = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(spacing: 16, children: [const CircularProgressIndicator(), Expanded(child: Text(label))]),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      return await work();
    } finally {
      navigator.removeRoute(route);
    }
  }

  Future<void> _backUp(BuildContext context, WidgetRef ref) => _once(() async {
        final messenger = ScaffoldMessenger.of(context);
        final navigator = Navigator.of(context, rootNavigator: true);
        final db = ref.read(dbProvider);
        final school = await db.getPref('backup_school') ?? '', teacher = await db.getPref('backup_teacher') ?? '';
        if (!context.mounted) return;
        final asked = await showBackupSheet(context, school: school, teacher: teacher);
        if (asked == null) return;
        Directory? dir;
        var keep = false;
        try {
          await db.setPref('backup_school', asked.school);
          await db.setPref('backup_teacher', asked.teacher);
          await _withProgress(navigator, 'Making the backup…', () async {
            dir = Directory('${(await ref.read(tempDirProvider)()).path}/shared-backup');
            // Earlier backups are deleted first, so at most one copy is ever left on the phone.
            if (await dir!.exists()) await dir!.delete(recursive: true);
            await dir!.create(recursive: true);
            final path = '${dir!.path}/bubblelibre-backup-${DateTime.now().toIso8601String().substring(0, 10)}.xlsx';
            await writeBackupXlsx(db, path, school: asked.school, teacher: asked.teacher);
            await ref.read(shareBackupProvider)(path);
            // Android shares share_plus's own copy (Share.kt, copyToShareCacheFolder). iOS shares this
            // one and may still be reading it, so it stays until the next launch clears it.
            keep = defaultTargetPlatform != TargetPlatform.android;
          });
        } catch (_) {
          messenger.showSnackBar(const SnackBar(content: Text('Could not make the backup. Try again.')));
        } finally {
          try {
            if (!keep) await dir?.delete(recursive: true);
          } catch (_) {} // the next launch clears it
        }
      });

  Future<void> _restore(BuildContext context, WidgetRef ref) => _once(() async {
        final messenger = ScaffoldMessenger.of(context);
        final navigator = Navigator.of(context, rootNavigator: true);
        void say(String message) => messenger.showSnackBar(SnackBar(content: Text(message)));
        // This screen is rebuilt on the new database, so read these now.
        final restore = ref.read(restoreDbProvider);
        final clearPicked = ref.read(clearPickedFilesProvider);
        final db = ref.read(dbProvider);
        final tempDir = ref.read(tempDirProvider);
        final freeSpace = ref.read(freeSpaceProvider);
        Directory? unpacked;
        try {
          final picked = await ref.read(pickBackupProvider)();
          if (picked == null || !context.mounted) return;
          var path = picked;
          var noBackupInside = false;
          final ({int quizzes, int sheets})? held;
          try {
            held = await _withProgress(navigator, 'Checking the file…', () async {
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
          final yes = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Replace everything on this phone?'),
              content: Text('This backup holds $quizzes ${quizzes == 1 ? 'quiz' : 'quizzes'} and '
                  '$sheets ${sheets == 1 ? 'sheet' : 'sheets'}. The quizzes, classes and scanned sheets on '
                  'this phone are replaced by the ones in the backup. This cannot be undone.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
              ],
            ),
          );
          if (yes != true) return;
          try {
            await _withProgress(navigator, 'Restoring…', () => restore(path));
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
        }
      });

  Future<void> _pickPaper(BuildContext context, WidgetRef ref) async {
    final paper = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(title: const Text('Paper size'), children: [
        for (final (value, label) in _papers)
          SimpleDialogOption(onPressed: () => Navigator.pop(context, value), child: Text(label)),
      ]),
    );
    if (paper != null) await ref.read(dbProvider).setPref('paper', paper);
  }

  static const _papers = [('a4', 'A4'), ('letter', 'Letter')];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final theme = ref.watch(themeModeProvider);
    final showScores = ref.watch(showScoresProvider);
    Text title(String t, {String? say}) => Text(t, semanticsLabel: say, style: sheetText(17, color: p.ink));
    Text small(String t, {String? say}) => Text(t, semanticsLabel: say, style: sheetText(12, color: p.muted));
    Text value(String t) => Text(t, style: sheetText(16, weight: FontWeight.w800, color: p.muted));
    return TitledPage(
      title: 'Settings',
      bottomBar: const AppBottomBar(),
      body: Live(
        load: (db) async => (await ref.read(scanFeedbackProvider).mode(), await db.getPref('paper')),
        builder: (context, (FeedbackMode, String?) data) {
          final (mode, chosenPaper) = data;
          final paper = chosenPaper ?? defaultPaper(View.of(context).platformDispatcher.locale);
          Future<void> setMode(FeedbackMode m) => ref.read(scanFeedbackProvider).setMode(m);
          void setBeep(bool on) => setMode(FeedbackMode.of(beeps: on, vibrates: mode.vibrates));
          void setVibrate(bool on) => setMode(FeedbackMode.of(beeps: mode.beeps, vibrates: on));
          return ListView(children: [
            const Eyebrow('Appearance', padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: PillChoice<ThemeMode>(
                options: const [(ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark'), (ThemeMode.system, 'System')],
                current: theme,
                icons: const {
                  ThemeMode.light: Icons.light_mode_outlined,
                  ThemeMode.dark: Icons.dark_mode_outlined,
                  ThemeMode.system: Icons.contrast,
                },
                onPick: ref.read(themeModeProvider.notifier).set,
              ),
            ),
            const Eyebrow('After each scan'),
            RuledList(rows: [
              RuledRow(
                icon: Icons.volume_up_outlined,
                title: title('Beep', say: 'Beep, a short tone confirms a saved sheet'),
                trailing: Checkbox(value: mode.beeps, onChanged: (v) => setBeep(v!)),
                onTap: () => setBeep(!mode.beeps),
              ),
              RuledRow(
                icon: Icons.vibration,
                title: title('Vibrate', say: 'Vibrate, useful in a noisy classroom'),
                trailing: Checkbox(value: mode.vibrates, onChanged: (v) => setVibrate(v!)),
                onTap: () => setVibrate(!mode.vibrates),
              ),
            ]),
            const Eyebrow('Privacy'),
            RuledList(rows: [
              RuledRow(
                icon: Icons.visibility_off_outlined,
                title: title('Show scores in lists'),
                subtitle: small('Off: scores show only when you open a student'),
                trailing: PaperSwitch(key: const Key('show-scores-switch'), value: showScores, onChanged: ref.read(showScoresProvider.notifier).set),
                onTap: () => ref.read(showScoresProvider.notifier).set(!showScores),
              ),
            ]),
            const Eyebrow('Printing'),
            RuledList(rows: [
              RuledRow(
                icon: Icons.print_outlined,
                title: title('Paper size', say: 'Paper size, used for answer sheets and report cards'),
                trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                  value(_papers.firstWhere((e) => e.$1 == paper, orElse: () => _papers.first).$2),
                  Icon(Icons.chevron_right, size: 20, color: p.muted),
                ]),
                onTap: () => _pickPaper(context, ref),
              ),
            ]),
            const Eyebrow('Your data'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              child: Row(spacing: 10, children: [
                Icon(Icons.lock_outline, size: 20, color: p.ink),
                Expanded(
                  child: Text('Stays on this phone. Works offline.',
                      semanticsLabel: 'Everything stays on this phone. Nothing is uploaded, and the app works with no signal.',
                      style: sheetText(15, color: p.ink).copyWith(height: 1.5)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                OutlinedButton.icon(
                    onPressed: () => _backUp(context, ref), icon: const Icon(Icons.file_upload_outlined), label: const Text('Back up to a file')),
                OutlinedButton.icon(
                    onPressed: () => _restore(context, ref), icon: const Icon(Icons.settings_backup_restore), label: const Text('Restore from a file')),
                // The canvas dropped this warning; the backup holds every name, so a short form stays.
                small('Exports show names and IDs. Staff only.',
                    say: 'Exports include full student names and IDs. Share them only with school staff.'),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(spacing: 10, children: [
                    const BrandMark(),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('BubbleLibre', style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                      small('Version 1.0'),
                    ]),
                  ]),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

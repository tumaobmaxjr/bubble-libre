import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/quiz_data.dart';
import '../feedback.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _backUp(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dir = Directory('${(await ref.read(tempDirProvider)()).path}/shared-backup');
      // Earlier backups are deleted first, so at most one copy is ever left on the phone.
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final path = '${dir.path}/bubblelibre-backup-${DateTime.now().toIso8601String().substring(0, 10)}.sqlite';
      await ref.read(dbProvider).backupTo(path);
      await ref.read(shareBackupProvider)(path);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not make the backup. Try again.')));
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final restore = ref.read(restoreDbProvider); // this screen is rebuilt on the new database, so read it now
    final path = await ref.read(pickBackupProvider)();
    if (path == null || !context.mounted) return;
    if (!await ref.read(dbProvider).isBackup(path)) {
      messenger.showSnackBar(const SnackBar(content: Text('That file is not a BubbleLibre backup. Nothing was changed.')));
      return;
    }
    if (!context.mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace everything on this phone?'),
        content: const Text('The quizzes, classes and scanned sheets on this phone are replaced by the ones in the backup. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await restore(path);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not restore that file. Nothing was changed.')));
    }
  }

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
    final hairline = Divider(height: 1, thickness: 1, color: p.hairline);
    Text title(String t) => Text(t, style: sheetText(17, color: p.ink));
    Text small(String t) => Text(t, style: sheetText(12, color: p.muted));
    Text value(String t) => Text(t, style: sheetText(16, weight: FontWeight.w800, color: p.muted));
    return TitledPage(
      title: 'Settings',
      body: Live(
        load: (db) async => (await ref.read(scanFeedbackProvider).mode(), await db.getPref('paper')),
        builder: (context, (FeedbackMode, String?) data) {
          final (mode, chosenPaper) = data;
          final paper = chosenPaper ?? defaultPaper(View.of(context).platformDispatcher.locale);
          Future<void> setMode(FeedbackMode m) => ref.read(scanFeedbackProvider).setMode(m);
          void setBeep(bool on) => setMode(FeedbackMode.of(beeps: on, vibrates: mode.vibrates));
          void setVibrate(bool on) => setMode(FeedbackMode.of(beeps: mode.beeps, vibrates: on));
          return ListView(children: [
            const Eyebrow('Appearance', padding: EdgeInsets.fromLTRB(18, 0, 18, 8)),
            _Appearance(current: theme, onPick: ref.read(themeModeProvider.notifier).set),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Text('New installs start on Light.', style: sheetText(13, color: p.muted)),
            ),
            const Eyebrow('When a sheet is scanned'),
            hairline,
            RuledRow(
              title: title('Beep'),
              subtitle: small('A short tone confirms a saved sheet'),
              trailing: Switch(value: mode.beeps, onChanged: setBeep),
              onTap: () => setBeep(!mode.beeps),
            ),
            hairline,
            RuledRow(
              title: title('Vibrate'),
              subtitle: small('Useful in a noisy classroom'),
              trailing: Switch(value: mode.vibrates, onChanged: setVibrate),
              onTap: () => setVibrate(!mode.vibrates),
            ),
            hairline,
            const Eyebrow('Printing and grading'),
            hairline,
            RuledRow(
              title: title('Paper size'),
              subtitle: small('Used for answer sheets and report cards'),
              trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                value(_papers.firstWhere((e) => e.$1 == paper, orElse: () => _papers.first).$2),
                Icon(Icons.chevron_right, size: 20, color: p.muted),
              ]),
              onTap: () => _pickPaper(context, ref),
            ),
            hairline,
            RuledRow(
              title: title('Pass mark'),
              subtitle: small('Set for each quiz when you create it'),
              trailing: value('Per quiz'),
            ),
            hairline,
            const Eyebrow('Your data'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text('Everything stays on this phone. Nothing is uploaded, and the app works with no signal.',
                  style: sheetText(15, color: p.ink).copyWith(height: 1.5)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                OutlinedButton(onPressed: () => _backUp(context, ref), child: const Text('Back up everything to a file')),
                OutlinedButton(onPressed: () => _restore(context, ref), child: const Text('Restore from a backup file')),
                small('Moving to a new phone? Send the backup file to it, then restore it here.'),
                small('Exports include full student names and IDs. Share them only with school staff.'),
                Padding(padding: const EdgeInsets.only(top: 8), child: small('BubbleLibre 1.0')),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

/// Light, Dark, System: one pill holding three, the chosen one in ink.
class _Appearance extends StatelessWidget {
  const _Appearance({required this.current, required this.onPick});

  final ThemeMode current;
  final ValueChanged<ThemeMode> onPick;

  static const _modes = [(ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark'), (ThemeMode.system, 'System')];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: ShapeDecoration(color: p.soft, shape: const StadiumBorder()),
      child: Row(children: [
        for (final (mode, label) in _modes)
          Expanded(
            child: Semantics(
              inMutuallyExclusiveGroup: true,
              checked: mode == current,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(mode),
                // The pill is 44 high; its padding makes the tap target 52.
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: mode == current ? ShapeDecoration(color: p.ink, shape: const StadiumBorder()) : null,
                    child: Text(label, style: sheetText(15, weight: FontWeight.w700, color: mode == current ? p.paper : p.ink)),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

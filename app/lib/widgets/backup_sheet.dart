import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import '../app_state.dart';
import '../data/backup_xlsx.dart';
import '../theme.dart';
import 'page.dart';
import 'quiz_form.dart' show FieldWithLabel;

/// A backup, restore or export is running. Global: a restore rebuilds the screen that started it.
bool _running = false;

/// Runs [work] unless a backup, restore or gradebook export is already running, whose second tap does nothing.
Future<void> runExclusive(Future<void> Function() work) async {
  if (_running) return;
  _running = true;
  try {
    await work();
  } finally {
    _running = false;
  }
}

/// Runs [work] behind a dialog the teacher cannot dismiss, so nothing else can be reached meanwhile.
Future<T> withProgress<T>(NavigatorState navigator, String label, Future<T> Function() work) async {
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

/// Asks for school and teacher, makes the backup and hands it to the share menu: Settings' row and Home's card.
Future<void> backUpToFile(BuildContext context, WidgetRef ref) => runExclusive(() async {
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context, rootNavigator: true);
      void say(String message) => messenger.showSnackBar(SnackBar(content: Text(message)));
      // Home's card can leave the tree while this runs, so read these now.
      final db = ref.read(dbProvider);
      final tempDir = ref.read(tempDirProvider);
      final share = ref.read(shareBackupProvider);
      final school = await db.getPref('backup_school') ?? '', teacher = await db.getPref('backup_teacher') ?? '';
      if (!context.mounted) return;
      final asked = await showBackupSheet(context, school: school, teacher: teacher);
      if (asked == null) return;
      Directory? dir;
      var keep = false;
      try {
        await db.setPref('backup_school', asked.school);
        await db.setPref('backup_teacher', asked.teacher);
        final status = await withProgress(navigator, 'Making the backup…', () async {
          dir = Directory('${(await tempDir()).path}/shared-backup');
          // Earlier backups are deleted first, so at most one copy is ever left on the phone.
          if (await dir!.exists()) await dir!.delete(recursive: true);
          await dir!.create(recursive: true);
          final path = '${dir!.path}/bubblelibre-backup-${DateTime.now().toIso8601String().substring(0, 10)}.xlsx';
          await writeBackupXlsx(db, path, school: asked.school, teacher: asked.teacher);
          final status = await share(path);
          // Android shares share_plus's own copy (Share.kt, copyToShareCacheFolder). iOS shares this
          // one and may still be reading it, so it stays until the next launch clears it.
          keep = defaultTargetPlatform != TargetPlatform.android;
          // "unavailable": the phone cannot tell what the teacher did
          if (status != ShareResultStatus.dismissed) {
            try {
              await db.markBackedUp();
            } catch (_) {} // the file was handed off: a date that cannot be saved is not a failed backup
          }
          return status;
        });
        if (status == ShareResultStatus.dismissed) say("The backup wasn't shared, so it isn't counted. Try again when you're ready.");
      } catch (_) {
        say('Could not make the backup. Try again.');
      } finally {
        try {
          if (!keep) await dir?.delete(recursive: true);
        } catch (_) {} // the next launch clears it
      }
    });

/// Asks for the school and teacher that go at the top of the backup's tabs; null if cancelled.
Future<({String school, String teacher})?> showBackupSheet(BuildContext context, {String school = '', String teacher = ''}) =>
    showSchoolSheet(context, BackupSheet(school: school, teacher: teacher));

/// A sheet that pops the school and teacher typed in it, above the keyboard; null if cancelled.
Future<({String school, String teacher})?> showSchoolSheet(BuildContext context, Widget sheet) =>
    showModalBottomSheet<({String school, String teacher})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [const SheetHandle(), sheet]),
      ),
    );

/// School or Teacher, on the backup's and the gradebook's sheets.
class SchoolField extends StatelessWidget {
  const SchoolField(this.label, this.hint, this.controller, {super.key});
  final String label, hint;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FieldWithLabel(
      label,
      child: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.words,
          style: sheetText(16, color: p.ink),
          decoration: InputDecoration(hintText: hint, hintStyle: sheetText(16, color: p.muted))),
    );
  }
}

/// Cancel and [confirm], side by side at the foot of those sheets; stacked, [confirm] first, with large text.
class SheetButtons extends StatelessWidget {
  const SheetButtons(this.confirm, {super.key, required this.onConfirm});
  final String confirm;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.symmetric(horizontal: 16); // none above or below: 56 high at any text size
    final cancel = OutlinedButton(
      style: OutlinedButton.styleFrom(
          padding: padding, minimumSize: const Size(48, 56), side: BorderSide(color: context.palette.muted), textStyle: sheetText(17, weight: FontWeight.w700)),
      onPressed: () => Navigator.pop(context),
      child: const Text('Cancel'),
    );
    final done = FilledButton(
      style: FilledButton.styleFrom(padding: padding, textStyle: sheetText(17, weight: FontWeight.w700)),
      onPressed: onConfirm,
      child: Text(confirm),
    );
    return largeText(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [done, cancel])
        : Row(spacing: 10, children: [Expanded(child: cancel), Expanded(child: done)]);
  }
}

class BackupSheet extends StatefulWidget {
  const BackupSheet({super.key, this.school = '', this.teacher = ''});
  final String school, teacher;

  @override
  State<BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends State<BackupSheet> {
  late final _school = TextEditingController(text: widget.school);
  late final _teacher = TextEditingController(text: widget.teacher);

  @override
  void dispose() {
    _school.dispose();
    _teacher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Text('Back up to Excel', style: sheetTitle(p.ink)),
        Text('One file with your classes, students, quizzes and scores. You can open it in Excel or Google Sheets.',
            style: sheetText(16, color: p.ink).copyWith(height: 1.45)),
        SchoolField('School', '[School name]', _school),
        SchoolField('Teacher', '[Teacher name]', _teacher),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
          child: Text.rich(
            TextSpan(style: sheetText(15, color: p.ink).copyWith(height: 1.45), children: [
              TextSpan(text: 'Keep this file as it is.', style: sheetText(15, weight: FontWeight.w700, color: p.ink).copyWith(height: 1.45)),
              const TextSpan(text: ' To restore your data later, use the file exactly as the app made it. To edit or print, save a copy first.'),
            ]),
          ),
        ),
        Text('It has student names and scores. Share it only with staff.', style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
        SheetButtons('Save file', onConfirm: () => Navigator.pop(context, (school: _school.text.trim(), teacher: _teacher.text.trim()))),
      ]),
    );
  }
}

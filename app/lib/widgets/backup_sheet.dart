import 'package:flutter/material.dart';

import '../theme.dart';
import 'page.dart';
import 'quiz_form.dart' show FieldWithLabel;

/// Asks for the school and teacher that go at the top of the backup's tabs; null if cancelled.
Future<({String school, String teacher})?> showBackupSheet(BuildContext context, {String school = '', String teacher = ''}) =>
    showModalBottomSheet<({String school, String teacher})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [const SheetHandle(), BackupSheet(school: school, teacher: teacher)]),
      ),
    );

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

  Widget _field(String label, TextEditingController controller) => FieldWithLabel(
        label,
        child: TextField(controller: controller, textCapitalization: TextCapitalization.words, style: sheetText(17, color: context.palette.ink)),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Text('Back up to Excel', style: sheetTitle(p.ink)),
        Text('One file with your classes, students, quizzes and scores. You can open it in Excel or Google Sheets.',
            style: sheetText(16, color: p.ink).copyWith(height: 1.45)),
        _field('School', _school),
        _field('Teacher', _teacher),
        const NoteBox('Keep this file as it is. To restore your data later, use the file exactly as the app made it. To edit or print, save a copy first.',
            size: 15),
        Text('It has student names and scores. Share it only with staff.', style: sheetText(13, color: p.muted)),
        Row(spacing: 10, children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, (school: _school.text.trim(), teacher: _teacher.text.trim())),
              child: const Text('Save file'),
            ),
          ),
        ]),
      ]),
    );
  }
}

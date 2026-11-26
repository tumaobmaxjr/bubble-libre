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

  Widget _field(String label, String hint, TextEditingController controller) => FieldWithLabel(
        label,
        child: TextField(
            controller: controller,
            textCapitalization: TextCapitalization.words,
            style: sheetText(16, color: context.palette.ink),
            decoration: InputDecoration(hintText: hint, hintStyle: sheetText(16, color: context.palette.muted))),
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
        _field('School', '[School name]', _school),
        _field('Teacher', '[Teacher name]', _teacher),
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
        Row(spacing: 10, children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56), side: BorderSide(color: p.muted), textStyle: sheetText(17, weight: FontWeight.w700)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
              onPressed: () => Navigator.pop(context, (school: _school.text.trim(), teacher: _teacher.text.trim())),
              child: const Text('Save file'),
            ),
          ),
        ]),
      ]),
    );
  }
}

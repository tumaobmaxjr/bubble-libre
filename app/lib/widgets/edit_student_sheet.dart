import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../theme.dart';

/// Changes a student's name and ID. Their sheets follow them.
class EditStudentSheet extends ConsumerStatefulWidget {
  const EditStudentSheet(this.student, {super.key});

  final Student student;

  @override
  ConsumerState<EditStudentSheet> createState() => _EditStudentSheetState();
}

class _EditStudentSheetState extends ConsumerState<EditStudentSheet> {
  late final _name = TextEditingController(text: widget.student.name);
  late final _id = TextEditingController(text: widget.student.studentId);
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim(), id = _id.text.trim();
    if (name.isEmpty || id.isEmpty) return setState(() => _error = 'Type the Student ID and the name.');
    if (_saving) return;
    _saving = true;
    final nav = Navigator.of(context);
    try {
      await ref.read(dbProvider).updateStudent(widget.student.id, name: name, studentId: id);
      nav.pop();
    } on StudentIdTaken catch (e) {
      _saving = false;
      setState(() => _error = e.removed
          ? '$id was ${e.name}\'s ID, and they were removed. Add them back instead.'
          : '$id is ${e.name}\'s ID.');
    } catch (_) {
      _saving = false;
      setState(() => _error = 'Could not save. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        Text('Edit student', style: sheetText(23, weight: FontWeight.w800, color: p.ink)),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        TextField(
          controller: _id,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Student ID'),
          onSubmitted: (_) => _save(),
        ),
        if (_error != null) Text(_error!, style: sheetText(14, weight: FontWeight.w700, color: p.red)),
        FilledButton(onPressed: _save, child: const Text('Save')),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ]),
    );
  }
}

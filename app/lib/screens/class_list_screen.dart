import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/import_csv.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';

/// One class: its students by ID and name, typed in or imported from a CSV file.
class ClassListScreen extends ConsumerWidget {
  const ClassListScreen({super.key, required this.classListId});

  final int classListId;

  Future<void> _rename(BuildContext context, WidgetRef ref, ClassList list) async {
    final name = await askText(context, title: 'Rename', label: 'Class name', action: 'Save', initial: list.name);
    if (name != null) await ref.read(dbProvider).renameClassList(list.id, name);
  }

  Future<void> _import(BuildContext context, WidgetRef ref, List<Student> existing) async {
    final text = await ref.read(pickCsvProvider)();
    if (text == null) return;
    final (:students, :problems) = parseClassListCsv(text);
    final have = {for (final s in existing) s.studentId};
    final db = ref.read(dbProvider);
    var added = 0;
    final already = <String>[];
    await db.transaction(() async {
      for (final s in students) {
        if (have.contains(s.studentId)) {
          already.add(s.studentId);
        } else {
          await db.addStudent(classListId: classListId, studentId: s.studentId, name: s.name);
          added++;
        }
      }
    });
    already.addAll(problems.duplicates);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(added == 0 ? 'No students imported' : 'Imported ${plural(added, 'student')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            if (already.isNotEmpty) Text('Already on the list: ${already.join(', ')}'),
            for (final row in problems.emptyRows) Text('No ID in row $row'),
            for (final row in problems.badIds) Text('ID in row $row is not all digits'),
            for (final row in problems.noNames) Text('No name in row $row'),
            if (already.isEmpty && problems.isEmpty) const Text('Every row was imported.'),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) async => (await db.getClassList(classListId), await db.studentsIn(classListId)),
      builder: (context, (ClassList, List<Student>) data) {
        final (list, students) = data;
        return TitledPage(
          title: list.name,
          subtitle: plural(students.length, 'student'),
          actions: [
            IconButton(
                tooltip: 'Rename', icon: const Icon(Icons.edit_outlined), onPressed: () => _rename(context, ref, list))
          ],
          body: students.isEmpty
              ? const EmptyNote('No students yet')
              : SingleChildScrollView(
                  child: RuledList(rows: [
                    for (final s in students)
                      RuledRow(title: Text(s.name), subtitle: Text(s.studentId)),
                  ]),
                ),
          bottom: Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => _import(context, ref, students),
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Import CSV')),
              ),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.add),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _AddStudentDialog(classListId: classListId, taken: {for (final s in students) s.studentId}),
                  ),
                  label: const Text('Add student'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AddStudentDialog extends ConsumerStatefulWidget {
  const _AddStudentDialog({required this.classListId, required this.taken});
  final int classListId;
  final Set<String> taken;

  @override
  ConsumerState<_AddStudentDialog> createState() => _AddStudentDialogState();
}

class _AddStudentDialogState extends ConsumerState<_AddStudentDialog> {
  final _id = TextEditingController(), _name = TextEditingController();
  String? _error;

  Future<void> _add() async {
    final id = _id.text.trim(), name = _name.text.trim();
    if (id.isEmpty || name.isEmpty) return setState(() => _error = 'Type the Student ID and the name.');
    if (widget.taken.contains(id)) return setState(() => _error = '$id is already on this list.');
    await ref.read(dbProvider).addStudent(classListId: widget.classListId, studentId: id, name: name);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add student'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _id,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Student ID'),
          ),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (_) => _add(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: sheetText(14, weight: FontWeight.w700)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _add, child: const Text('Add student')),
      ],
    );
  }
}

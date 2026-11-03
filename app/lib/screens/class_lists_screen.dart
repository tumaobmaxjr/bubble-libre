import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'class_list_screen.dart';

/// Class lists, made once and reused across quizzes.
class ClassListsScreen extends ConsumerWidget {
  const ClassListsScreen({super.key});

  Future<void> _new(BuildContext context, WidgetRef ref) async {
    final name = await askText(context, title: 'New class list', label: 'Class name', action: 'Save');
    if (name == null) return;
    final id = await ref.read(dbProvider).addClassList(name);
    if (context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: id)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) async {
        final students = await db.allStudents();
        return [
          for (final c in await db.allClassLists()) (c, students.where((s) => s.classListId == c.id).length)
        ];
      },
      builder: (context, List<(ClassList, int)> lists) => TitledPage(
        title: 'Class lists',
        body: lists.isEmpty
            ? const EmptyNote("No class lists yet. Add one with your students' IDs and names.")
            : SingleChildScrollView(
                child: RuledList(rows: [
                  for (final (c, n) in lists)
                    RuledRow(
                      icon: Icons.groups_outlined,
                      title: Text(c.name),
                      subtitle: Text(plural(n, 'student')),
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: c.id))),
                    ),
                ]),
              ),
        bottom: FilledButton.icon(
            onPressed: () => _new(context, ref), icon: const Icon(Icons.add), label: const Text('New class list')),
      ),
    );
  }
}

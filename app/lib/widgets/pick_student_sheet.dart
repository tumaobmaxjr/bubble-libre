import 'package:flutter/material.dart';

import '../data/db.dart';
import '../theme.dart';
import 'page.dart' show SheetHandle;
import 'search_field.dart';

/// Pick student: everyone on the lists of the classes using [quizId], grouped by class, with search. Null if closed.
Future<Student?> pickStudent(BuildContext context, AppDb db, int quizId) async {
  final ids = await db.classesOf(quizId);
  final groups = [
    for (final c in await db.allClassLists())
      if (ids.contains(c.id)) (c, await db.studentsIn(c.id)),
  ];
  if (!context.mounted) return null;
  return showModalBottomSheet<Student>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PickStudent(groups),
  );
}

class _PickStudent extends StatefulWidget {
  const _PickStudent(this.groups);
  final List<(ClassList, List<Student>)> groups;

  @override
  State<_PickStudent> createState() => _PickStudentState();
}

class _PickStudentState extends State<_PickStudent> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = foldName(_query.trim());
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          const SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 8),
            child: SearchField(hint: 'Search students', onChanged: (v) => setState(() => _query = v)),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final (c, students) in widget.groups) ...[
                  for (final (i, s) in [
                    for (final s in students)
                      if (q.isEmpty || foldName(s.name).contains(q) || s.studentId.contains(q)) s,
                  ].indexed) ...[
                    if (i == 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 4),
                        child: Text(
                          c.name,
                          style: sheetText(13, weight: FontWeight.w700, color: p.muted),
                        ),
                      ),
                    ListTile(
                      minTileHeight: 48,
                      title: Text(lastFirst(s.name)),
                      subtitle: Text(s.studentId),
                      onTap: () => Navigator.pop(context, s),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import 'import_guide_screen.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/search_field.dart';
import '../widgets/student_filter.dart' show listSortStrip;
import '../widgets/class_dot.dart';
import '../widgets/delete_class_sheet.dart';
import '../widgets/icon_count.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/swipe_actions.dart';
import 'class_list_screen.dart';
import 'new_class_screen.dart';
import '../widgets/board_icons.dart';

/// Classes, made once and reused across quizzes.
class ClassListsScreen extends ConsumerStatefulWidget {
  const ClassListsScreen({super.key});

  @override
  ConsumerState<ClassListsScreen> createState() => _ClassListsScreenState();
}

class _ClassListsScreenState extends ConsumerState<ClassListsScreen> {
  var _query = '';
  var _order = ListOrder.date, _down = true; // newest first, every time the screen opens

  void _form(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _open(int id) => Navigator.push(context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: id)));

  Future<void> _importClass() async {
    final db = ref.read(dbProvider);
    // The class is made only once the teacher has confirmed students on the check screen.
    final others = await otherClassIds(db);
    if (!mounted) return;
    final list = await importExcel(context, otherClasses: others);
    if (list == null || !mounted) return;
    final name = await askText(context, title: 'New class', label: 'Class name', action: 'Save');
    if (name == null || !mounted) return;
    final id = await db.addClassList(name);
    if (!mounted) return;
    await importStudents(context, db, id, const [], list);
    if (mounted) _open(id);
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async => (await db.allClassLists(), await db.allStudents(), await db.select(db.quizClasses).get()),
      builder: (context, (List<ClassList>, List<Student>, List<QuizClassesData>) data) {
        final (lists, students, assigned) = data;
        final p = context.palette;
        final q = _query.trim().toLowerCase();
        final shown = sortedClasses([for (final c in lists) if (c.name.toLowerCase().contains(q)) c], _order, _down);
        return TitledPage(
          title: 'Classes',
          subtitleWidget: Row(spacing: 14, children: [
            for (final (icon, text) in [(BoardIcons.doc, plural(lists.length, 'class', 'classes')), (BoardIcons.people, plural(students.length, 'student'))])
              Row(spacing: 5, children: [icon(size: 16, color: p.muted), Text(text, style: sheetText(14, color: p.muted))]),
          ]),
          actions: [IconButton(tooltip: 'New class', icon: BoardIcons.plus(), onPressed: () => _form(NewClassScreen(classCount: lists.length)))],
          body: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (lists.isEmpty)
                const EmptyNote("No classes yet. Add one with your students' IDs and names.")
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 8),
                  child: SearchField(hint: 'Search', label: 'Search classes', onChanged: (v) => setState(() => _query = v)),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, lists.isEmpty ? 16 : 0, gutter, 0),
                child: OutlinedButton.icon(onPressed: _importClass, icon: BoardIcons.export(size: 20), label: const Text('Import Excel')),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: gutter),
                child: ImportGuideLink(onChoose: _importClass),
              ),
              if (lists.isNotEmpty) ...[
                listSortStrip(
                    order: _order,
                    down: _down,
                    onChange: (o, d) => setState(() {
                      _order = o;
                      _down = d;
                    })),
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
                  child: Row(spacing: 6, children: [
                    BoardIcons.arrowLeft(size: 14, color: p.muted),
                    Text('Swipe left to edit', semanticsLabel: 'Swipe a class left to edit or delete it', style: sheetText(12, color: p.muted)),
                  ]),
                ),
                if (shown.isEmpty)
                  const EmptyNote('No class matches.')
                else
                  RuledList(rows: [
                    for (final c in shown)
                      SwipeActions(
                        key: ValueKey(c.id),
                        subject: c.name,
                        actions: [
                          ('Edit', p.muted, BoardIcons.pencil, () => _form(NewClassScreen(editing: c))),
                          ('Delete', p.red, BoardIcons.trash, () => showDeleteClassSheet(context, c.id)),
                        ],
                        child: RuledRow(
                          gap: 12,
                          vertical: 11,
                          subtitleGap: 3,
                          leading: ClassDot(c, size: 12),
                          title: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                          subtitle: Builder(builder: (_) {
                            final n = students.where((s) => s.classListId == c.id).length;
                            final quizzes = assigned.where((a) => a.classListId == c.id).length;
                            return Wrap(spacing: 12, children: [
                              IconCount(BoardIcons.people, '$n', label: plural(n, 'student')),
                              IconCount(BoardIcons.doc, '$quizzes', label: plural(quizzes, 'quiz', 'quizzes')),
                            ]);
                          }),
                          trailing: BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
                          onTap: () => _open(c.id),
                        ),
                      ),
                  ]),
              ],
            ]),
          ),
        );
      },
    );
  }
}

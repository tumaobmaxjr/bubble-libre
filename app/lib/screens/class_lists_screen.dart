import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/import_csv.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/delete_class_sheet.dart';
import '../widgets/icon_count.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/swipe_actions.dart';
import 'class_list_screen.dart';
import 'new_class_screen.dart';

/// Classes, made once and reused across quizzes.
class ClassListsScreen extends ConsumerStatefulWidget {
  const ClassListsScreen({super.key});

  @override
  ConsumerState<ClassListsScreen> createState() => _ClassListsScreenState();
}

class _ClassListsScreenState extends ConsumerState<ClassListsScreen> {
  var _query = '';

  void _form(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _open(int id) => Navigator.push(context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: id)));

  Future<void> _importClass() async {
    final db = ref.read(dbProvider);
    final text = await ref.read(pickCsvProvider)();
    if (text == null || !mounted) return;
    // A file with no students must leave nothing behind: read it before making the class.
    final (:students, :problems) = parseClassListCsv(text);
    if (students.isEmpty) return showImportResult(context, problems: problems);
    final name = await askText(context, title: 'New class', label: 'Class name', action: 'Save');
    if (name == null || !mounted) return;
    final id = await db.addClassList(name);
    if (!mounted) return;
    await importStudents(context, db, id, const [], text);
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
        final shown = [for (final c in lists) if (c.name.toLowerCase().contains(q)) c];
        return TitledPage(
          title: 'Classes',
          subtitleWidget: Row(spacing: 14, children: [
            Text(plural(lists.length, 'class', 'classes'), style: sheetText(13, color: p.muted)),
            Row(spacing: 4, children: [
              Icon(Icons.people_outline, size: 14, color: p.muted),
              Text(plural(students.length, 'student'), style: sheetText(13, color: p.muted)),
            ]),
          ]),
          actions: [IconButton(tooltip: 'New class', iconSize: 26, icon: const Icon(Icons.add), onPressed: () => _form(NewClassScreen(classCount: lists.length)))],
          body: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (lists.isEmpty)
                const EmptyNote("No classes yet. Add one with your students' IDs and names.")
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    style: sheetText(16, color: p.ink),
                    decoration: InputDecoration(
                      hintText: 'Search classes',
                      prefixIcon: Icon(Icons.search, size: 20, color: p.muted),
                      filled: true,
                      fillColor: p.soft,
                      constraints: const BoxConstraints(minHeight: 48),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: p.outline)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                  child: Row(spacing: 6, children: [
                    Icon(Icons.arrow_back, size: 14, color: p.muted),
                    Text('Swipe left to edit', semanticsLabel: 'Swipe a class left to rename or delete it', style: sheetText(13, color: p.muted)),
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
                          ('Rename', p.muted, () => _form(NewClassScreen(editing: c))),
                          ('Delete', p.red, () => showDeleteClassSheet(context, c.id)),
                        ],
                        child: RuledRow(
                          title: Row(spacing: 8, children: [
                            ClassDot(c),
                            Expanded(child: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink))),
                          ]),
                          subtitle: Builder(builder: (_) {
                            final n = students.where((s) => s.classListId == c.id).length;
                            final quizzes = assigned.where((a) => a.classListId == c.id).length;
                            return Wrap(spacing: 12, children: [
                              IconCount(Icons.people_outline, '$n', label: plural(n, 'student')),
                              IconCount(Icons.format_list_bulleted, '$quizzes', label: plural(quizzes, 'quiz', 'quizzes')),
                            ]);
                          }),
                          trailing: Icon(Icons.chevron_right, size: 17, color: p.muted),
                          onTap: () => _open(c.id),
                        ),
                      ),
                  ]),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: OutlinedButton.icon(onPressed: _importClass, icon: const Icon(Icons.file_upload_outlined), label: const Text('Import CSV')),
              ),
            ]),
          ),
        );
      },
    );
  }
}

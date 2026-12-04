import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import '../app_state.dart';
import '../data/gradebook.dart';
import '../data/gradebook_xlsx.dart';
import '../data/quiz_data.dart' show plural;
import '../theme.dart';
import 'backup_sheet.dart';
import 'board_icons.dart';
import 'page.dart';

/// What the confirm sheet says is not final before sharing, or null when every cell is.
String? gradebookNote(({int toCheck, List<String> toCheckQuizzes, List<String> noKey, bool noColumns}) open) {
  final (:toCheck, :toCheckQuizzes, :noKey, noColumns: _) = open;
  final parts = [
    if (toCheck > 0)
      '${plural(toCheck, 'score')} ${toCheck == 1 ? 'is' : 'are'} still to check${toCheckQuizzes.length == 1 ? ' on ${toCheckQuizzes.single}' : ''}.',
    if (noKey.isNotEmpty) noKey.length == 1 ? '${noKey.single} has no answer key yet.' : '${noKey.length} quizzes have no answer key yet.',
  ];
  if (parts.isEmpty) return null;
  final (cells, first) = noKey.isEmpty
      ? toCheck == 1
          ? ('Its cell says To check', 'Check it')
          : ('Those cells say To check', 'Check them')
      : toCheck > 0
          ? ('Those cells say To check or No key yet', 'Check them')
          : noKey.length == 1
              ? ('Its cells say No key yet', 'Add the key')
              : ('Their cells say No key yet', 'Add the keys');
  // one score is one student's; a quiz with no key is many students'
  final who = noKey.isEmpty && toCheck == 1 ? 'that student has' : 'those students have';
  return '${parts.join(' ')} $cells, not a number, and $who no average yet. $first first if you need final grades.';
}

/// Asks first, saying what is not final, then writes the gradebook of one class, or of every class when
/// [classListId] is null, and hands it to the share menu. Not a backup: the backup date does not move.
Future<void> exportGradebook(BuildContext context, WidgetRef ref, {int? classListId}) => runExclusive(() async {
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context, rootNavigator: true);
      void say(String message) => messenger.showSnackBar(SnackBar(content: Text(message)));
      // the screen can leave the tree while this runs, so read these now
      final db = ref.read(dbProvider);
      final share = ref.read(shareGradebookProvider);
      try {
        final books = await gradebooks(db, classListId: classListId);
        if (books.isEmpty) return; // every class deleted since the tap: a workbook with no tabs won't open
        final open = openCells(books);
        final one = classListId == null ? null : books.single;
        final school = await db.getPref('backup_school') ?? '', teacher = await db.getPref('backup_teacher') ?? '';
        if (!context.mounted) return;
        final asked = await showSchoolSheet(
          context,
          GradebookSheet(
            eyebrow: one == null ? 'All classes · ${books.length}' : '${one.list.name} · ${plural(one.columns.length, 'quiz', 'quizzes')}',
            allClasses: one == null,
            note: gradebookNote(open),
            softNote: !open.noColumns
                ? null
                : 'No quiz has sheets${one == null ? '' : ' from this class'} yet.'
                    '${books.every((b) => b.rows.isEmpty) ? '' : ' The file will list the students, with no scores.'}',
            school: school,
            teacher: teacher,
          ),
        );
        if (asked == null) return;
        await db.setPref('backup_school', asked.school);
        await db.setPref('backup_teacher', asked.teacher);
        final status = await withProgress(navigator, 'Making the gradebook…', () async {
          final now = DateTime.now();
          final bytes = await gradebookXlsx(books, school: asked.school, teacher: asked.teacher, now: now);
          return share(bytes, gradebookFileName(one?.list.name, now));
        });
        if (status != ShareResultStatus.dismissed) say(status == ShareResultStatus.success ? 'Gradebook shared' : 'Sent to the share menu');
      } catch (e) {
        debugPrint('Gradebook export failed: $e');
        say('Could not make the gradebook. Try again.');
      }
    });

/// The gradebook's confirm sheet; pops the school and teacher on Share file.
class GradebookSheet extends StatefulWidget {
  const GradebookSheet({super.key, required this.eyebrow, required this.allClasses, this.note, this.softNote, this.school = '', this.teacher = ''});
  final String eyebrow, school, teacher;
  final bool allClasses;

  /// What is not final, in the yellow note; [softNote] when there are no scores at all.
  final String? note, softNote;

  @override
  State<GradebookSheet> createState() => _GradebookSheetState();
}

class _GradebookSheetState extends State<GradebookSheet> {
  late final _school = TextEditingController(text: widget.school);
  late final _teacher = TextEditingController(text: widget.teacher);

  @override
  void dispose() {
    _school.dispose();
    _teacher.dispose();
    super.dispose();
  }

  Widget _note(String text, Palette p, {required bool warns}) {
    final style = sheetText(15, color: p.ink).copyWith(height: 1.45);
    // the board bolds the count of what is to check
    final bold = RegExp(r'^\d+ scores? (is|are) still to check').stringMatch(text) ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: warns ? p.note : p.soft, borderRadius: BorderRadius.circular(14), border: warns ? Border.all(color: p.outline) : null),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        if (warns) BoardIcons.warning(size: 20, color: p.ink),
        Expanded(
          child: Text.rich(TextSpan(style: style, children: [
            TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: text.substring(bold.length)),
          ])),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
          Eyebrow(widget.eyebrow, padding: EdgeInsets.zero),
          Text('Export gradebook', style: sheetTitle(p.ink)),
        ]),
        Text(
            'An Excel file with ${widget.allClasses ? 'one tab for each class: ' : ''}a row for each student and a column for each quiz. '
            'Scores are the try that counts. Missed counts as 0 once a quiz is Done.',
            style: sheetText(16, color: p.ink).copyWith(height: 1.45)),
        if (widget.note case final note?) _note(note, p, warns: true),
        if (widget.softNote case final note?) _note(note, p, warns: false),
        SchoolField('School', '[School name]', _school),
        SchoolField('Teacher', '[Teacher name]', _teacher),
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          BoardIcons.shield(size: 16, color: p.muted),
          Expanded(child: Text('It has full student names and IDs. Share it only with school staff.', style: sheetText(13, color: p.muted).copyWith(height: 1.4))),
        ]),
        SheetButtons('Share file', onConfirm: () => Navigator.pop(context, (school: _school.text.trim(), teacher: _teacher.text.trim()))),
      ]),
    );
  }
}

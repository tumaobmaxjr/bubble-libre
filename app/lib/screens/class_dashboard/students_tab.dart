import 'package:flutter/material.dart';

import '../../data/class_dashboard.dart';
import '../../data/db.dart' show lastFirst;
import '../../data/quiz_data.dart' show fmtNum;
import '../../data/report.dart';
import '../../theme.dart';
import '../../widgets/board_icons.dart';
import '../../widgets/page.dart' show EmptyNote;
import '../../widgets/search_field.dart';
import '../../widgets/status_pill.dart';
import 'parts.dart';

const _cellWidth = 50.0;

/// A sliver that stays under the tabs while the page scrolls.
class PinnedBar extends SliverPersistentHeaderDelegate {
  const PinnedBar({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;
  @override
  bool shouldRebuild(PinnedBar old) => true;
}

/// The Students tab's controls: search, Show scores, and the sort and filter chips.
class StudentControls extends StatelessWidget {
  const StudentControls({
    super.key,
    required this.reports,
    required this.scores,
    required this.search,
    required this.onSearch,
    required this.onScores,
    required this.toCheckOnly,
    required this.missingOnly,
    required this.onToCheck,
    required this.onMissing,
  });

  final List<StudentReport> reports;
  final bool scores, toCheckOnly, missingOnly;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final VoidCallback onScores, onToCheck, onMissing;

  @override
  Widget build(BuildContext context) {
    final toCheck = reports.where(needsCheck).length, missing = reports.where(isMissing).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The fields are 48 to tap but drawn 40 and 34: the padding takes the difference off.
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
        child: Row(spacing: 8, children: [
          Expanded(child: SearchField(hint: 'Name or ID', label: 'Find a student by name or ID', height: 40, controller: search, onChanged: onSearch)),
          DashChip(scores ? 'Hide scores' : 'Show scores', selected: scores, padding: 10, onTap: onScores),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
        child: Semantics(
          container: true,
          label: 'Sort and filter students',
          child: Wrap(spacing: 8, children: [
            DashChip('Last name', icon: BoardIcons.sort, selected: true, say: 'Sorted by last name'),
            DashChip('To check $toCheck', icon: BoardIcons.flag, selected: toCheckOnly, onTap: onToCheck),
            DashChip('Missing $missing', icon: BoardIcons.person, selected: missingOnly, onTap: onMissing),
          ]),
        ),
      ),
    ]);
  }
}

/// The table's header: Student, then Q-number of each shown quiz.
class StudentColumns extends StatelessWidget {
  /// The pinned height: 6 above the 30 high header, more when the text is big.
  static double extent(BuildContext context) => 6 + (MediaQuery.textScalerOf(context).scale(12) * 1.3 + 6).clamp(30, double.infinity);

  const StudentColumns(this.quizzes, {super.key});

  final List<QuizEntry> quizzes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = quizzes.length > shownQuizzes ? quizzes.sublist(quizzes.length - shownQuizzes) : quizzes;
    final style = sheetText(12, weight: FontWeight.w700, color: p.muted);
    return Container(
      color: p.paper,
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.only(left: gutter, right: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
        child: Row(children: [
          Expanded(child: Text('Student', style: style)),
          for (final q in shown)
            SizedBox(
              width: _cellWidth,
              // Long press says which quiz it is: the columns have no room for names.
              child: Tooltip(
                message: 'Q${q.number}: ${q.quiz.name}',
                child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Q${q.number}', style: style))),
              ),
            ),
          const SizedBox(width: 22),
        ]),
      ),
    );
  }
}

/// One cell of the table.
class StudentCell extends StatelessWidget {
  const StudentCell(this.row, {super.key, required this.scores});

  final ReportRow row;
  final bool scores;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = cellOf(row.result, scores: scores);
    return SizedBox(
      width: _cellWidth,
      child: Center(
        child: switch (v.cell) {
          Cell.check => BoardIcons.check(size: 18, color: p.ink, stroke: 2.2),
          Cell.score => FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(fmtNum(row.right!), style: sheetText(16, weight: FontWeight.w800, tabular: true, color: v.below ? p.red : p.ink)),
            ),
          Cell.tile => const ToCheckTile(),
          Cell.missed => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text('Missed', style: sheetText(13, weight: FontWeight.w700, color: p.muted))),
          ),
          Cell.dash => Text('–', style: sheetText(16, color: p.muted)),
        },
      ),
    );
  }

  /// In words, for a screen reader.
  String say(int number) {
    final v = cellOf(row.result, scores: scores);
    final what = switch (v.cell) {
      Cell.check => 'scanned',
      Cell.score => '${fmtNum(row.right!)} of ${fmtNum(row.total!)}${v.below ? ', below pass' : ''}',
      Cell.tile => 'to check',
      Cell.missed => 'missed',
      Cell.dash => row.result == ReportResult.noKey ? 'no key yet' : 'not scanned yet',
    };
    return 'Q$number ${row.quiz.name}, $what';
  }
}

/// A student: name and ID, a cell for each shown quiz, and the way to their summary.
class StudentTableRow extends StatelessWidget {
  const StudentTableRow(this.report, {super.key, required this.scores, required this.numbers, required this.onTap});

  final StudentReport report;
  final bool scores;
  final List<int> numbers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cells = [for (final r in shownRows(report)) StudentCell(r, scores: scores)];
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '${lastFirst(report.student.name)}, ID ${report.student.studentId}. '
          '${[for (final (i, c) in cells.indexed) c.say(numbers[i])].join('. ')}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.only(left: gutter, right: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(lastFirst(report.student.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                Text(report.student.studentId, style: sheetText(12, color: p.muted, tabular: true)),
              ]),
            ),
            ...cells,
            SizedBox(width: 22, child: Align(alignment: Alignment.centerRight, child: BoardIcons.chevronRight(size: 15, color: p.muted, stroke: 2.2))),
          ]),
        ),
      ),
    );
  }
}

/// What the cells mean, at the end of the list.
class StudentLegend extends StatelessWidget {
  const StudentLegend({super.key, required this.scores});

  final bool scores;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = sheetText(12, color: p.muted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 20),
      child: ExcludeSemantics(
        child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (scores)
            Text.rich(TextSpan(children: [TextSpan(text: 'Red', style: sheetText(12, weight: FontWeight.w700, color: p.red)), const TextSpan(text: ': below pass')]), style: style)
          else
            Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [BoardIcons.check(size: 14, color: p.muted), Text('scanned', style: style)]),
          Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            Container(
              width: 18,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(4)),
              child: BoardIcons.flag(size: 11, color: p.onNeedsYou),
            ),
            Text('to check', style: style),
          ]),
          Text('Missed: no sheet', style: style),
        ]),
      ),
    );
  }
}

/// The Students tab: its rows, or what to do when there are none to show.
List<Widget> studentRows(
  BuildContext context, {
  required List<StudentReport> shown,
  required List<QuizEntry> quizzes,
  required bool scores,
  required ValueChanged<StudentReport> onOpen,
}) {
  final numbers = shownNumbers(quizzes.length);
  return [
    if (shown.isEmpty) const EmptyNote('No student matches.'),
    for (final r in shown) StudentTableRow(r, scores: scores, numbers: numbers, onTap: () => onOpen(r)),
  ];
}

/// Search by name or ID, then the chips' filters.
List<StudentReport> filterStudents(List<StudentReport> reports, String query, {required bool toCheck, required bool missing}) => [
      for (final r in byLastName(reports))
        if (matchesStudent(r.student, query) && (!toCheck || needsCheck(r)) && (!missing || isMissing(r))) r
    ];

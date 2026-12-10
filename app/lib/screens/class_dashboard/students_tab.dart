import 'package:flutter/material.dart';

import '../../data/class_dashboard.dart';
import '../../data/db.dart' show lastFirst;
import '../../data/quiz_data.dart' show fmtNum;
import '../../data/report.dart';
import '../../theme.dart';
import '../../widgets/board_icons.dart';
import '../../widgets/charts.dart' show shownPercent;
import '../../widgets/page.dart' show EmptyNote, InfoNote, largeText, missedZeroNote;
import '../../widgets/status_pill.dart';
import '../../widgets/type_score_sheet.dart' show typedReasons;
import '../../widgets/student_filter.dart';
import 'parts.dart';

/// The No. column: 28 wide, wider with big text so "No." stays whole.
double numWidth(BuildContext context) => 28 * (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1, double.infinity);

// The board's table: No. and Student stay put, the quiz columns scroll sideways.
const _nameWidth = 150.0, _cellWidth = 60.0, _tailWidth = 22.0;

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

/// The Students tab's controls: search, Show scores, and the filter.
class StudentControls extends StatelessWidget {
  const StudentControls({
    super.key,
    required this.reports,
    required this.scores,
    required this.search,
    required this.onSearch,
    required this.onScores,
    required this.filter,
    required this.onFilter,
  });

  final List<StudentReport> reports;
  final bool scores;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final VoidCallback onScores;
  final StudentFilter filter;
  final ValueChanged<StudentFilter> onFilter;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          SearchScoresRow(search: search, onSearch: onSearch, scores: scores, onScores: onScores),
          StudentFilterTrack(
              all: reports.length, toCheck: reports.where(needsCheck).length, missing: reports.where(isMissing).length, selected: filter, onChanged: onFilter),
        ]),
      );
}

/// The table's header: No., Student, then a short name for each quiz. [controller] is the body's, followed so both scroll together.
class StudentColumns extends StatelessWidget {
  /// A quiz's header text: its short name, or its full name when another quiz of the class has the same short name.
  static List<String> labels(List<QuizEntry> quizzes) {
    final shorts = [for (final q in quizzes) shortQuizName(q.quiz.name)];
    return [for (final (i, q) in quizzes.indexed) shorts.where((s) => s == shorts[i]).length > 1 ? q.quiz.name.trim() : shorts[i]];
  }

  /// The pinned height: the sort heading's 48, or the quiz names when they are taller, and the line under them.
  static double extent(BuildContext context, List<QuizEntry> quizzes, {bool scores = true}) {
    final scale = MediaQuery.textScalerOf(context).scale(12);
    final perLine = (_cellWidth - 4 - (scores ? 17 : 0)) / (scale * .6); // about how many characters of 12/700 fit, beside the arrow
    final lines = labels(quizzes).any((l) => l.length > perLine) ? 2 : 1;
    // with big text "No." has a line of its own, and the Student heading under it
    final student = largeText(context) ? scale * 1.3 + (scale * 2.6).clamp(48, double.infinity) : 48.0;
    return (scale * 1.3 * lines + 6).clamp(student, double.infinity) + 1;
  }

  const StudentColumns(this.quizzes, {super.key, required this.controller, required this.sort, required this.onSort, required this.scores});

  final List<QuizEntry> quizzes;
  final ScrollController controller;
  final ColumnSort sort;

  /// Tapped a heading: null for Student, else the quiz's id.
  final ValueChanged<int?> onSort;

  /// With scores hidden the quiz headings are plain text: a score order would tell passed from below.
  final bool scores;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final labels = StudentColumns.labels(quizzes);
    final byName = sort.scoreOf == null;
    // No. and Student are one button: a student's number is their place by last name, so the two sorts are the same
    final student = SortHeading(
      name: 'Student',
      kind: SortKind.name,
      sorted: byName,
      down: sort.down,
      onTap: () => onSort(null),
      builder: (style, arrow) {
        final number = SizedBox(width: numWidth(context), child: Padding(padding: const EdgeInsets.only(right: 6), child: Text('No.', textAlign: TextAlign.right, style: style)));
        final name = Row(mainAxisSize: MainAxisSize.min, children: [Text('Student', style: style), ?arrow]);
        return largeText(context)
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [number, name])
            : Row(mainAxisSize: MainAxisSize.min, children: [number, Padding(padding: const EdgeInsets.only(left: 4), child: name)]);
      },
    );
    return Container(
      decoration: BoxDecoration(color: p.paper, border: Border(bottom: BorderSide(color: p.ink))),
      child: Row(children: [
        SizedBox(width: numWidth(context) + _nameWidth, child: student),
        Expanded(
          child: _EdgeFade(
            controller: controller,
            columns: quizzes.length,
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(), // follows the rows below
              child: Row(children: [
                for (final (i, q) in quizzes.indexed)
                  SizedBox(
                    width: _cellWidth,
                    // Long press says which quiz it is in full; a screen reader gets the full name too.
                    child: Tooltip(
                      message: q.quiz.name,
                      excludeFromSemantics: true, // the heading's label already says the full name: read once
                      child: SortHeading(
                        name: q.quiz.name,
                        kind: SortKind.quiz,
                        sorted: sort.scoreOf == q.quiz.id,
                        down: sort.down,
                        onTap: scores ? () => onSort(q.quiz.id) : null,
                        alignment: Alignment.center,
                        builder: (style, arrow) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(child: Text(labels[i], maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: style)),
                            ?arrow,
                          ]),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: _tailWidth),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Fades the table's right edge while quiz columns lie off it, as [controller] scrolls.
class _EdgeFade extends StatelessWidget {
  const _EdgeFade({required this.controller, required this.columns, required this.child});

  final ScrollController controller;
  final int columns;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final paper = context.palette.paper;
    return LayoutBuilder(
      builder: (context, box) => Stack(children: [
        child,
        Positioned(
          top: 0,
          right: 0,
          bottom: 0,
          width: 36,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => columns * _cellWidth - (controller.hasClients ? controller.offset : 0) > box.maxWidth + .5
                  ? DecoratedBox(key: const ValueKey('edge-fade'), decoration: BoxDecoration(gradient: LinearGradient(colors: [paper.withValues(alpha: 0), paper])))
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ]),
    );
  }
}

/// One cell of the table.
class StudentCell extends StatelessWidget {
  const StudentCell(this.row, {super.key, required this.scores, this.onMark, this.onTries});

  final ReportRow row;
  final bool scores;

  /// Opens the mark sheet: given for a cell with no sheet, where the tap marks instead of opening the summary.
  final VoidCallback? onMark;

  /// Opens the tries list: given for a cell with more than one try.
  final VoidCallback? onTries;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = cellOf(row.result, scores: scores);
    final cell = SizedBox(
      width: _cellWidth,
      height: onMark == null && onTries == null ? null : studentRowHeight(context),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        switch (v.cell) {
          Cell.check => BoardIcons.check(size: 18, color: p.ink, stroke: 2.2),
          Cell.score => FittedBox(
              fit: BoxFit.scaleDown,
              // a retake quiz of another length: the count can't share the column, so a percent
              child: Text(row.asPercent ? '${shownPercent(row.percent!, row.quiz.passPercent)}%' : fmtNum(row.right!),
                  style: sheetText(16, weight: FontWeight.w800, tabular: true, color: v.below ? p.red : p.ink)),
            ),
          Cell.tile => const ToCheckTile(),
          // no sheet, and the quiz is not Done for the class yet
          Cell.missed when row.awaited => _word('Not\nscanned', p.muted),
          // a Missed 0, with scores shown
          Cell.missed when scores && row.countsAsZero => FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('0', style: sheetText(16, weight: FontWeight.w800, tabular: true, color: p.missed).copyWith(height: 1.1)),
              Text('Missed', style: sheetText(11, weight: FontWeight.w700, color: p.missed)),
            ]),
          ),
          Cell.missed => _word('Missed', p.missed),
          Cell.dash => Text('–', style: sheetText(16, color: p.muted)),
          Cell.excused => _word('Excused', p.excused),
          Cell.exempt => _word('Exempt', p.muted),
        },
        if (row.tries > 1) TriesMark(row.tries, compact: true),
        if (row.typed) const TypedTag(compact: true),
        ]),
      ),
    );
    return onMark == null && onTries == null ? cell : InkWell(onTap: onMark ?? onTries, child: cell);
  }

  /// A status in its colour, shrunk to the 60-wide column.
  static Widget _word(String word, Color color) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(word, textAlign: TextAlign.center, semanticsLabel: word.replaceAll('\n', ' '), style: sheetText(12, weight: FontWeight.w800, color: color).copyWith(height: 1.2))),
      );

  /// In words, for a screen reader.
  String say() {
    final v = cellOf(row.result, scores: scores);
    final what = switch (v.cell) {
      Cell.check => 'scanned',
      Cell.score => '${row.asPercent ? '${shownPercent(row.percent!, row.quiz.passPercent)} percent' : '${fmtNum(row.right!)} of ${fmtNum(row.total!)}'}${v.below ? ', below pass' : ''}',
      Cell.tile => 'to check',
      Cell.missed => row.awaited ? 'not scanned' : scores && row.countsAsZero ? 'Missed, counts as 0' : 'missed',
      Cell.dash => row.result == ReportResult.noKey ? 'no key yet' : row.notOnList ? 'not on the list yet' : 'not scanned',
      Cell.excused => 'excused',
      Cell.exempt => 'exempt',
    };
    return '${row.quiz.name}, $what${row.typed ? ', typed${typedReasons[row.typedReason] == null ? '' : ', ${typedReasons[row.typedReason]}'}' : ''}${row.tries > 1 ? ', ${row.tries} tries' : ''}';
  }
}

/// The height of a student's row: 50, more when the text is big.
double studentRowHeight(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  return (scaler.scale(15) * 1.35 + scaler.scale(12) * 1.35 + 6).clamp(50, double.infinity);
}

/// The fixed part of a student's row: number, name and ID, and the way to their summary.
class StudentTableRow extends StatelessWidget {
  const StudentTableRow(this.report, {super.key, required this.number, required this.cells, required this.onTap});

  final StudentReport report;
  final int number;
  final List<StudentCell> cells;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$number. ${lastFirst(report.student.name)}, ID ${report.student.studentId}. ${[for (final c in cells) c.say()].join('. ')}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: studentRowHeight(context),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: Row(children: [
            SizedBox(
              width: numWidth(context),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text('$number', textAlign: TextAlign.right, style: sheetText(12, weight: FontWeight.w700, color: p.muted, tabular: true)),
              ),
            ),
            SizedBox(
              width: _nameWidth,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(lastFirst(report.student.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(report.student.studentId, style: sheetText(12, color: p.muted, tabular: true))),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// What the cells mean, at the end of the list.
class StudentLegend extends StatelessWidget {
  const StudentLegend({super.key, required this.scores, required this.rows, this.tries = 0, this.percents = false, this.zeros = false});

  /// The cells shown: the legend names only the statuses among them.
  final Iterable<ReportRow> rows;

  final bool scores;

  /// The most tries any student has on a quiz here, and whether any cell is a percent: the legend explains only what shows.
  final int tries;
  final bool percents;

  /// Any cell is a Missed 0: the legend and the note say what it is.
  final bool zeros;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = sheetText(12, color: p.muted);
    Widget named(String words, Color color) => Text(words, style: sheetText(12, weight: FontWeight.w800, color: color));
    bool any(bool Function(ReportRow) test) => rows.any(test);
    bool anyCell(bool Function(CellView) test) => any((x) => test(cellOf(x.result, scores: scores)));
    final legend = Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
      child: ExcludeSemantics(
        child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (anyCell((v) => v.below))
            Text.rich(TextSpan(children: [TextSpan(text: 'Red', style: sheetText(12, weight: FontWeight.w700, color: p.red)), const TextSpan(text: ': below pass')]), style: style),
          if (anyCell((v) => v.cell == Cell.check))
            Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [BoardIcons.check(size: 14, color: p.muted), Text('scanned', style: style)]),
          if (anyCell((v) => v.cell == Cell.tile)) const StatusChip(Status.toCheck),
          if (any((x) => x.awaited)) named('Not scanned: no sheet yet', p.muted),
          if (any((x) => x.countsAsZero)) named('Missed: no sheet', p.missed),
          if (any((x) => x.result == ReportResult.excused)) named('Excused', p.excused),
          if (any((x) => x.result == ReportResult.exempt)) named('Exempt', p.muted),
          if (any((x) => x.typed))
            Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [BoardIcons.pencil(size: 12, color: p.muted, stroke: 2.4), Text('Typed: no sheet', style: style)]),
          if (zeros)
            Text.rich(TextSpan(children: [TextSpan(text: '0', style: sheetText(12, weight: FontWeight.w700, color: p.missed)), const TextSpan(text: ' Missed: counts as 0')]), style: style),
          if (tries > 1)
            Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
              BoardIcons.copy(size: 12, color: p.muted, stroke: 2.4),
              Text('2: tries, the score shown counts', style: style),
            ]),
          if (percents) Text('%: counted try is a retake quiz of a different length', style: style),
        ]),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [legend, if (zeros) const InfoNote(missedZeroNote)]),
    );
  }
}

/// The Students tab: every student shown, numbered, with the quiz columns scrolling sideways beside the fixed names.
List<Widget> studentRows(
  BuildContext context, {
  required List<StudentReport> shown,
  required Map<int, int> numbers,
  required bool scores,
  required ScrollController controller,
  required StudentFilter filter,
  required bool searched,
  required ValueChanged<StudentReport> onOpen,
  required void Function(StudentReport, ReportRow) onMark,
  void Function(StudentReport, ReportRow)? onTries,
}) {
  if (shown.isEmpty) return [EmptyNote(emptyFilterNote(filter, searched: searched, all: 'No student matches.'))];
  // shortcut: every row and cell is built; upgrade to lazy rows with one shared sideways scroll when classes pass about 100.
  final p = context.palette;
  final height = studentRowHeight(context);
  final cells = {for (final r in shown) r: [for (final x in r.rows) StudentCell(x, scores: scores, onMark: markable(x) ? () => onMark(r, x) : null, onTries: x.tries > 1 && onTries != null ? () => onTries(r, x) : null)]};
  return [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(children: [
        for (final r in shown) StudentTableRow(r, number: numbers[r.student.id]!, cells: cells[r]!, onTap: () => onOpen(r)),
      ]),
      Expanded(
        child: _EdgeFade(
          controller: controller,
          columns: cells.values.first.length,
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              child: Column(children: [
                for (final r in shown)
                  ExcludeSemantics(
                    child: InkWell(
                      onTap: () => onOpen(r),
                      child: Container(
                        width: (cells[r]!.length * _cellWidth + _tailWidth).clamp(box.maxWidth, double.infinity),
                        height: height,
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
                        child: Row(children: [
                          ...cells[r]!,
                          const Spacer(),
                          const SizedBox(width: _tailWidth), // as the board: no chevron, the whole row opens the summary
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    ]),
  ];
}

/// A report's score on a quiz as the Students tab shows it: the percent, 0 for a Missed that counts, else none.
num? scoreOn(StudentReport r, int quizId) {
  for (final x in r.rows) {
    if (x.quiz.id != quizId) continue;
    if (x.result == ReportResult.passed || x.result == ReportResult.below) return x.percent;
    return x.countsAsZero ? 0 : null;
  }
  return null;
}

/// Search by name or ID, then the filter, in the sort's order.
List<StudentReport> filterStudents(List<StudentReport> reports, String query, {required StudentFilter filter, required ColumnSort sort}) => sortStudents(
      [
        for (final r in byLastName(reports))
          if (matchesStudent(r.student, query) &&
              switch (filter) { StudentFilter.all => true, StudentFilter.toCheck => needsCheck(r), StudentFilter.missing => isMissing(r) })
            r
      ],
      sort,
      (r) => (name: r.student.name, score: sort.scoreOf == null ? null : scoreOn(r, sort.scoreOf!)),
    );

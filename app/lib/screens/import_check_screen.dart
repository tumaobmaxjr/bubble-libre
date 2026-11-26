import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../data/db.dart' show lastFirst, studentIdKey;
import '../data/import_csv.dart';
import '../data/quiz_data.dart';
import '../sheet/layout.dart' show maxIdDigits;
import '../theme.dart';
import '../widgets/page.dart' show largeText;

/// The columns and the students found in a file, for the teacher to check. Pops with them when the button is tapped; saves nothing.
class ImportCheckScreen extends StatefulWidget {
  const ImportCheckScreen({super.key, required this.fileName, required this.tabs, this.removedIdKeys = const {}, this.existingIdKeys = const {}, this.idDigits = 6, this.otherClasses = const {}});

  final String fileName;
  final Map<String, List<List<String>>> tabs; // visible tab name to rows
  final Set<String> removedIdKeys, existingIdKeys; // removed students come back; existing ones are on the class already
  final int idDigits; // the ID length quizzes of this class use
  final Map<String, Set<String>> otherClasses; // every other class's name to its IDs, by studentIdKey

  @override
  State<ImportCheckScreen> createState() => _ImportCheckScreenState();
}

class _ImportCheckScreenState extends State<ImportCheckScreen> {
  late String _tab = widget.tabs.keys.first;
  late List<List<String>> _rows;
  late int _heading;
  late int? _id, _name, _last, _first;
  late ParsedList _parsed; // parsed when a column or the tab changes, not on every rebuild

  @override
  void initState() {
    super.initState();
    _pick(_tab);
  }

  void _pick(String tab) {
    _tab = tab;
    _rows = widget.tabs[tab]!;
    _heading = findHeadingRow(_rows);
    final g = guessColumns(_rows, _heading);
    _id = g.idCol;
    _name = g.nameCol;
    _last = g.lastCol;
    _first = g.firstCol;
    _parse();
  }

  void _parse() => _parsed = parseClassList(_rows, ColumnGuess(idCol: _id, nameCol: _name, lastCol: _last, firstCol: _first, startRow: _heading + 1),
      removedIdKeys: widget.removedIdKeys, existingIdKeys: widget.existingIdKeys);

  int get _width => _rows.fold(0, (m, r) => max(m, r.length));

  String _label(int col) {
    final head = _heading < 0 || col >= _rows[_heading].length ? '' : _rows[_heading][col].trim();
    var letters = '';
    for (var n = col + 1; n > 0; n = (n - 1) ~/ 26) {
      letters = String.fromCharCode(65 + (n - 1) % 26) + letters;
    }
    return head.isEmpty ? 'Column $letters' : head;
  }

  Widget _select(String label, int? value, void Function(int?) set) {
    final p = context.palette;
    return _labelled(
      label,
        Semantics(
          label: label,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(border: Border.all(color: p.muted), borderRadius: BorderRadius.circular(12)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: value ?? -1,
                style: sheetText(15, color: p.ink),
                items: [
                  const DropdownMenuItem(value: -1, child: Text('None')),
                  for (var c = 0; c < _width; c++) DropdownMenuItem(value: c, child: Text(_label(c), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() {
                  set(v == null || v < 0 ? null : v);
                  _parse();
                }),
              ),
            ),
          ),
        ),
    );
  }

  /// A label beside its select; at large text, above it, where a 96 wide column would break the words.
  Widget _labelled(String label, Widget select) {
    final text = Text(label, style: sheetText(15, weight: FontWeight.w700));
    return largeText(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [text, select])
        : Row(spacing: 10, children: [SizedBox(width: 96, child: text), Expanded(child: select)]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (:students, :problems) = _parsed;
    final out = [
      for (final r in problems.emptyRows) 'Row $r has no ID.',
      for (final r in problems.badIds) "Row $r has an ID that isn't all digits.",
      for (final r in problems.noNames) 'Row $r has no name.',
      for (final e in problems.unreadable.entries) 'Row ${e.key}: ${e.value}.',
      for (final e in problems.duplicateRows.entries) 'Row ${e.key}: ID ${e.value} is used more than once. Only its first row is added.',
    ];
    final added = students.where((s) => !s.existing).length; // new and returning; those already on the class stay as they are
    final warnings = [
      if (problems.longestId > maxIdDigits)
        "These IDs have ${problems.longestId} digits. The answer sheet has room for at most $maxIdDigits, so they won't fit.",
      if (problems.longestId > widget.idDigits && problems.longestId <= maxIdDigits)
        "These IDs have ${problems.longestId} digits. Set quizzes for this class to ${problems.longestId} digits, or they won't fit the sheet.",
      // numbers that restart in each class are fine; the scanner asks when the names differ
      for (final e in widget.otherClasses.entries)
        if (students.where((s) => e.value.contains(studentIdKey(s.studentId))).length case final n when n > 0)
          "$n of these IDs ${n == 1 ? 'is' : 'are'} also in ${e.key}. That's fine. When a quiz has both classes, the app asks which class if the names differ.",
      if (problems.mixedIdLengths)
        'Some IDs are shorter than others. Excel may have dropped their leading zeros. They still match their sheets.',
    ];
    const inset = EdgeInsets.symmetric(horizontal: gutter);
    Widget note(String title, List<String> lines) => Container(
          margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            if (title.isNotEmpty) Text(title, style: sheetText(14, weight: FontWeight.w800, color: p.onNeedsYou)),
            for (final l in lines) Text(l, style: sheetText(13, color: p.onNeedsYou).copyWith(height: 1.4)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            // the preview's rules run the full width; everything else keeps the gutter
            child: ListView(padding: const EdgeInsets.fromLTRB(0, 2, 0, 16), children: [
              Padding(padding: inset, child: Semantics(header: true, child: Text('Check your list', style: pageTitle(p.ink).copyWith(fontSize: 28)))),
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                child: Text('${widget.fileName} has ${plural(_rows.length - _heading - 1, 'row')} and ${plural(_width, 'column')}', style: sheetText(14, color: p.muted)),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 8), child: Text('Which column is which?', style: sheetText(14, weight: FontWeight.w700, color: p.muted))),
              Padding(padding: inset, child: Column(spacing: 8, children: [
                if (widget.tabs.length > 1)
                  _labelled(
                    'Excel tab',
                      Semantics(
                        label: 'Excel tab',
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(border: Border.all(color: p.muted), borderRadius: BorderRadius.circular(12)),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _tab,
                              style: sheetText(15, color: p.ink),
                              items: [for (final t in widget.tabs.keys) DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis))],
                              onChanged: (t) => setState(() => _pick(t!)),
                            ),
                          ),
                        ),
                      ),
                  ),
                _select('Student ID', _id, (v) => _id = v),
                // all three always: a heading the guess doesn't know (Apellido, Nombre) is set by hand. Last and First win over Name.
                _select('Name', _name, (v) {
                  _name = v;
                  if (v != null) _last = _first = null;
                }),
                _select('Last name', _last, (v) {
                  _last = v;
                  if (v != null) _name = null;
                }),
                _select('First name', _first, (v) {
                  _first = v;
                  if (v != null) _name = null;
                }),
              ])),
              Padding(padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 6), child: Text('How it will look', style: sheetText(14, weight: FontWeight.w700, color: p.muted))),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                child: Column(children: [
                  for (final s in students.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 9),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Expanded(flex: 2, child: Padding(padding: const EdgeInsets.only(right: 8), child: Text(lastFirst(s.name), style: sheetText(16, weight: FontWeight.w700)))),
                        Flexible(
                            flex: 3,
                            child: Text(s.existing ? 'Already on the class · ${s.studentId}' : s.returning ? 'Returning · ${s.studentId}' : s.studentId,
                                textAlign: TextAlign.end, style: sheetText(13, color: p.muted))),
                      ]),
                    ),
                ]),
              ),
              if (students.length > 3)
                Padding(padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0), child: Text('and ${students.length - 3} more', style: sheetText(13, color: p.muted))),
              if (out.isNotEmpty) note('${plural(out.length, 'row')} will be left out', out),
              if (warnings.isNotEmpty) note('', warnings),
            ]),
          ),
          Container(
            decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
            child: FilledButton(
              onPressed: added == 0 ? null : () => Navigator.pop<ParsedList>(context, (students: students, problems: problems)),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 54), textStyle: sheetText(17, weight: FontWeight.w800)),
              child: Text(added == 0 ? 'No students to add' : 'Add ${plural(added, 'student')}'),
            ),
          ),
        ]),
      ),
    );
  }
}

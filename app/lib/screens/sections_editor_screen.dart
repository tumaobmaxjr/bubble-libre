import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/dashed_border.dart';
import '../widgets/item_scoring_sheet.dart' show HowToScore, PointsStepper, pointsValue;
import '../widgets/quiz_form.dart';

/// The types this screen offers; A to C stays on a section that already has it.
const _trueFalse = 0;

const _addRadius = 14.0;

const _wordsForParts = ['one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'];

/// Quiz sections: mix question types in one quiz. Returns the sections, or null on Cancel.
class SectionsEditorScreen extends StatefulWidget {
  const SectionsEditorScreen({super.key, required this.heading, required this.base, required this.sections, required this.passPercent});

  final String heading;

  /// The spec's paper and Student ID digits, to check the sections fit.
  final Map<String, dynamic> base;
  final List<Map<String, dynamic>> sections;
  final int passPercent;

  @override
  State<SectionsEditorScreen> createState() => _SectionsEditorState();
}

class _SectionsEditorState extends State<SectionsEditorScreen> {
  var _uid = 0;
  late final List<(int, Map<String, dynamic>)> _sections = [
    for (final s in widget.sections) (_uid++, Map<String, dynamic>.of(s)),
  ];
  final _counts = <int, TextEditingController>{};

  @override
  void dispose() {
    for (final c in _counts.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get _plain => [for (final (_, s) in _sections) s];

  /// A section this screen can change; any other is kept as it is.
  static bool _editable(Map<String, dynamic> s) =>
      s['type'] == 'true_false' || (s['type'] == 'options' && const {3, 4, 5}.contains(s['options']));

  static int _choice(Map<String, dynamic> s) => s['type'] == 'true_false' ? _trueFalse : s['options'] as int;

  void _setChoice(int i, int c) => setState(() {
        final s = _sections[i].$2;
        if (c == _trueFalse) {
          s['type'] = 'true_false';
          s.remove('options');
        } else {
          s['type'] = 'options';
          s['options'] = c;
        }
      });

  void _step(int uid, Map<String, dynamic> s, int by) => setState(() {
        final n = ((s['count'] as int? ?? 0) + by).clamp(1, 100);
        s['count'] = n;
        _counts[uid]?.text = '$n';
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final plain = _plain;
    final total = totalQuestions(plain);
    final error = sectionsError(plain, widget.base);
    final parts = plain.length <= _wordsForParts.length ? _wordsForParts[plain.length - 1] : '${plain.length}';
    var next = 1;
    return FormPage(
      closeIcon: Icons.chevron_left,
      closeLabel: 'Back',
      eyebrow: widget.heading,
      title: 'Sections',
      summary: error != null
          ? FormError(error)
          : Text('${sectionsLine(plain)} · one answer sheet, $parts ${plain.length == 1 ? 'part' : 'parts'}',
              style: sheetText(13, color: p.muted)),
      secondary: 'Cancel',
      onSecondary: () => Navigator.pop(context),
      primary: 'Use these sections',
      onPrimary: error == null ? () => Navigator.pop(context, plain) : null,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
          child: Text('Mix question types in one quiz. Each section gets its own type and number of questions, and prints in this order.',
              style: sheetText(15, color: p.muted)),
        ),
        for (final (i, (uid, s)) in _sections.indexed) ...() {
          final first = next;
          next += questionsIn(s);
          return [_card(i, uid, s, first)];
        }(),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
          child: CustomPaint(
            foregroundPainter: DashedBorder(p.muted, radius: _addRadius),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_addRadius)),
                side: BorderSide.none,
              ),
              onPressed: () => setState(() => _sections.add((_uid++, {'type': 'options', 'options': 4, 'count': 10}))),
              child: const Text('Add a section'),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
          decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _stat('Total', Text('$total', style: _statStyle), left: 0, rule: true),
              _stat('Pass mark', Text('${widget.passPercent}%', style: _statStyle), rule: true),
              _stat(
                  'To pass',
                  Text.rich(TextSpan(style: _statStyle, children: [
                    TextSpan(text: '${toPass(total, widget.passPercent)}'),
                    TextSpan(text: ' of $total', style: sheetText(14, weight: FontWeight.w800, color: p.muted).copyWith(letterSpacing: -0.28)),
                  ]))),
            ]),
          ),
        ),
      ],
    );
  }

  TextStyle get _statStyle => sheetText(24, weight: FontWeight.w800).copyWith(letterSpacing: -0.48);

  Widget _stat(String label, Widget value, {double left = 10, bool rule = false}) => Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(left, 11, 10, 11),
          decoration: rule ? BoxDecoration(border: Border(right: BorderSide(color: context.palette.hairline))) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final line in [Text(label, style: sheetText(12, color: context.palette.muted)), value])
              FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: line),
          ]),
        ),
      );

  Widget _card(int i, int uid, Map<String, dynamic> s, int first) {
    final p = context.palette;
    final n = questionsIn(s);
    final editable = _editable(s);
    final section = i + 1;
    final count = s['count'] as int? ?? 0;
    return Container(
      margin: EdgeInsets.fromLTRB(gutter, i == 0 ? 18 : 12, gutter, 0),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Section $section', style: sheetText(17, weight: FontWeight.w800)),
              Text(n <= 1 ? 'Question $first' : 'Questions $first to ${first + n - 1}', style: sheetText(13, color: p.muted)),
            ]),
          ),
          if (editable && _sections.length > 1)
            StepButton(
              icon: Icons.delete_outline,
              label: 'Remove section $section',
              onPressed: () => setState(() {
                _sections.removeAt(i);
                _counts.remove(uid)?.dispose();
              }),
            ),
        ]),
        const SizedBox(height: 12),
        Text(editable ? 'Question type' : 'Question type (kept as it is)',
            style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
        const SizedBox(height: 6),
        if (editable)
          PillChoice<int>(
            options: [
              (_trueFalse, 'True / False'),
              if (s['options'] == 3) (3, 'A to C'),
              (4, 'A to D'),
              (5, 'A to E'),
            ],
            current: _choice(s),
            size: 14,
            onPick: (c) => _setChoice(i, c),
          )
        else ...[
          Text(sectionLabel(s), style: sheetText(15, weight: FontWeight.w700)),
          Text(n == 1 ? '1 question' : '$n questions', style: sheetText(13, color: p.muted)),
        ],
        if (editable) ...[
          const SizedBox(height: 12),
          Row(spacing: 8, children: [
            Expanded(
              // The field reaches under the word "questions", so the tap target is 48 and the card stays as drawn.
              child: Stack(children: [
                Semantics(
                  label: 'Questions in section $section',
                  child: TextField(
                    key: ValueKey('section-count-$i'),
                    controller: _counts.putIfAbsent(uid, () => TextEditingController(text: '$count')),
                    keyboardType: TextInputType.number,
                    style: sheetText(26, weight: FontWeight.w800).copyWith(height: 1.1),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                    decoration: const InputDecoration(
                      hintText: '0',
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.only(bottom: 20),
                    ),
                    onChanged: (text) => setState(() => s['count'] = int.tryParse(text) ?? 0),
                  ),
                ),
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: IgnorePointer(child: Text('questions', style: sheetText(13, color: p.muted))),
                ),
              ]),
            ),
            StepButton(
              icon: Icons.remove,
              label: 'Fewer questions in section $section',
              onPressed: count <= 1 ? null : () => _step(uid, s, -1),
            ),
            StepButton(
              icon: Icons.add,
              label: 'More questions in section $section',
              onPressed: count >= 100 ? null : () => _step(uid, s, 1),
            ),
          ]),
        ],
        // points and scoring are not layout: a kept section changes them too
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Points each', style: sheetText(13, weight: FontWeight.w700, color: p.muted))),
          PointsStepper(
            points: (s['points'] as num?)?.toDouble() ?? 1,
            what: ' in section $section',
            onChanged: (x) => setState(() => x == 1 ? s.remove('points') : s['points'] = pointsValue(x)),
          ),
        ]),
        if (s['type'] == 'multi_select') ...[
          const SizedBox(height: 12),
          Text('How to score', style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
          HowToScore(
            value: s['scoring'] as String? ?? 'exact',
            onChanged: (v) => setState(() => v == 'exact' ? s.remove('scoring') : s['scoring'] = v),
          ),
        ],
      ]),
    );
  }
}

/// Flutter has no dashed border: the canvas draws Add a section with one.

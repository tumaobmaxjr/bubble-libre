import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/quiz_data.dart';
import '../sheet/layout.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/sheet_preview.dart';
import 'quiz_screen.dart';

const _types = {
  'options': 'Choose one',
  'true_false': 'True / False',
  'multi_select': 'Select all that apply',
  'numerical': 'Number',
  'matrix': 'Grid',
  'ranking': 'Ranking',
  'ordinal_scale': 'Rating scale',
};

const _defaults = <String, Map<String, dynamic>>{
  'options': {'count': 10, 'options': 4},
  'true_false': {'count': 10},
  'multi_select': {'count': 5, 'options': 5},
  'numerical': {'digits': 3},
  'matrix': {'rows': ['1', '2', '3'], 'columns': ['A', 'B', 'C']},
  'ranking': {'items': ['A', 'B', 'C', 'D']},
  'ordinal_scale': {'count': 5, 'min': 1, 'max': 5},
};

const _labels = {
  'count': 'Questions',
  'options': 'Choices',
  'digits': 'Digits',
  'min': 'Lowest',
  'max': 'Highest',
  'rows': 'Rows',
  'columns': 'Columns',
  'items': 'Items',
};

const _oneQuestion = {'numerical', 'matrix', 'ranking'};

/// Step 2: Build your own. Sections in, a laid-out sheet out; the app places every bubble.
/// With [quizId] it edits that (unprinted) quiz; with [copyOf] saving makes a copy of that quiz, with its
/// pass mark, classes and key; otherwise saving makes a new quiz.
class SectionsEditorScreen extends ConsumerStatefulWidget {
  const SectionsEditorScreen({super.key, required this.paper, this.name = '', this.spec, this.quizId, this.copyOf, this.quizDate});

  final String paper;
  final String name;
  final Map<String, dynamic>? spec;
  final int? quizId;
  final int? copyOf;

  /// Only a new quiz takes it; editing keeps the quiz's own date.
  final DateTime? quizDate;

  @override
  ConsumerState<SectionsEditorScreen> createState() => _SectionsEditorState();
}

class _SectionsEditorState extends ConsumerState<SectionsEditorScreen> {
  late final _name = TextEditingController(text: widget.spec?['name'] as String? ?? widget.name);
  late var _paper = widget.spec?['paper'] as String? ?? widget.paper;
  late var _digits = widget.spec?['student_id_digits'] as int? ?? 6;
  var _uid = 0;
  late final List<(int, Map<String, dynamic>)> _sections = [
    for (final s in (widget.spec?['sections'] as List?)?.cast<Map>() ??
        [
          {'type': 'options', 'options': 4, 'count': 20}
        ])
      (_uid++, Map<String, dynamic>.of(s.cast<String, dynamic>())),
  ];

  Template? _preview;
  String? _error;
  int? _errorSection;

  @override
  void initState() {
    super.initState();
    _layout();
  }

  Map<String, dynamic> get _spec => {
        'name': _name.text.trim(),
        'paper': _paper,
        'student_id_digits': _digits,
        'sections': [for (final (_, s) in _sections) s],
      };

  /// Lays the sheet out again; keeps the last good preview while a section does not fit.
  void _layout() {
    try {
      _preview = Template.fromJson(layoutSheet({..._spec, 'id': 0}));
      _error = _errorSection = null;
    } on TemplateError catch (e) {
      final m = RegExp(r'^section (\d+) \([^)]*\):? ?(.*)$').firstMatch(e.message);
      final text = m == null ? e.message : m[2]!;
      _error = text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
      _errorSection = m == null ? null : int.parse(m[1]!);
    }
  }

  void _change(VoidCallback f) => setState(() {
        f();
        _layout();
      });

  Future<void> _save() async {
    final db = ref.read(dbProvider);
    final id = widget.quizId, copyOf = widget.copyOf, date = widget.quizDate;
    if (id == null) {
      final int newId;
      if (copyOf == null) {
        newId = await createQuiz(db, _spec, quizDate: date);
      } else {
        newId = await db.duplicateQuiz(copyOf, name: _spec['name'] as String);
        await updateQuizSpec(db, newId, _spec);
        if (date != null) await db.setQuizDate(newId, date);
      }
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: newId)));
    } else {
      await updateQuizSpec(db, id, _spec);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _error == null && _name.text.trim().isNotEmpty;
    final firsts = <int>[];
    var next = 1;
    for (final (_, sec) in _sections) {
      firsts.add(next);
      next += _oneQuestion.contains(sec['type']) ? 1 : ((sec['count'] as int?) ?? 0).clamp(0, 1 << 20);
    }
    return TitledPage(
      title: widget.quizId == null ? 'Build your own' : 'Edit quiz',
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Quiz name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Paper', style: sheetText(17, weight: FontWeight.w700))),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'a4', label: Text('A4')),
                  ButtonSegment(value: 'letter', label: Text('Letter')),
                ],
                selected: {_paper},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _change(() => _paper = s.single),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text('Student ID digits', style: sheetText(17, weight: FontWeight.w700))),
              IconButton(
                tooltip: 'Fewer Student ID digits',
                icon: const Icon(Icons.remove),
                onPressed: _digits > 4 ? () => _change(() => _digits--) : null,
              ),
              SizedBox(width: 28, child: Text('$_digits', textAlign: TextAlign.center, style: sheetText(16, weight: FontWeight.w700))),
              IconButton(
                tooltip: 'More Student ID digits',
                icon: const Icon(Icons.add),
                onPressed: _digits < 12 ? () => _change(() => _digits++) : null,
              ),
            ],
          ),
          for (final (i, (uid, sec)) in _sections.indexed) ...[
            const SizedBox(height: 24),
            _section(i, uid, sec, firsts[i]),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _change(() => _sections.add((_uid++, {'type': 'options', ..._defaults['options']!}))),
              icon: const Icon(Icons.add),
              label: const Text('Add section'),
            ),
          ),
          if (_error != null && _errorSection == null) _ErrorText(_error!),
          const SizedBox(height: 12),
          Text('Preview', style: sheetText(16, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_preview != null)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Opacity(opacity: _error == null ? 1 : .4, child: SheetPreview(_preview!)),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
      bottom: FilledButton(onPressed: canSave ? _save : null, child: const Text('Save quiz')),
    );
  }

  Widget _section(int i, int uid, Map<String, dynamic> sec, int first) {
    final type = sec['type'] as String;
    final count = (sec['count'] as int?) ?? 0;
    final range = _oneQuestion.contains(type)
        ? 'Question $first'
        : count <= 1
            ? 'Question $first'
            : 'Questions $first–${first + count - 1}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Its own semantics node, so the contrast check measures the heading, not the whole section.
            Expanded(
                child: Semantics(
                    container: true, header: true, child: Text(range, style: sheetText(15, weight: FontWeight.w700)))),
            if (_sections.length > 1)
              IconButton(
                tooltip: 'Remove this section',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _change(() => _sections.removeAt(i)),
              ),
          ],
        ),
        DropdownButton<String>(
          value: type,
          isExpanded: true,
          items: [for (final MapEntry(:key, :value) in _types.entries) DropdownMenuItem(value: key, child: Text(value))],
          onChanged: (t) => _change(() => _sections[i] = (uid, {'type': t!, ..._defaults[t]!})),
        ),
        Wrap(
          spacing: 12,
          children: [
            for (final field in _defaults[type]!.keys)
              SizedBox(
                width: _defaults[type]![field] is List ? double.infinity : 96,
                child: _field(i, uid, type, field, sec[field]),
              ),
          ],
        ),
        if (_errorSection == i) _ErrorText(_error!),
      ],
    );
  }

  Widget _field(int i, int uid, String type, String field, Object? value) {
    final isList = value is List;
    return TextFormField(
      key: ValueKey('$uid-$type-$field'),
      initialValue: isList ? value.join(', ') : '${value ?? ''}',
      keyboardType: isList ? TextInputType.text : TextInputType.number,
      inputFormatters: isList ? null : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
      decoration: InputDecoration(labelText: _labels[field], helperText: isList ? 'Separate with commas' : null),
      onChanged: (text) => _change(() {
        _sections[i].$2[field] = isList
            ? [for (final s in text.split(',')) if (s.trim().isNotEmpty) s.trim()]
            : int.tryParse(text) ?? 0;
      }),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Icon(Icons.error_outline, size: 20, color: context.palette.ink),
            Expanded(child: Text(text, style: sheetText(14, weight: FontWeight.w700))),
          ],
        ),
      );
}

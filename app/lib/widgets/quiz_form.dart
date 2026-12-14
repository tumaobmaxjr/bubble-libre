import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/dates.dart';
import '../data/db.dart';
import '../data/quiz_data.dart' show joinNames, plural;
import '../screens/class_lists_screen.dart';
import '../screens/new_class_screen.dart';
import '../screens/sections_editor_screen.dart';
import '../sheet/layout.dart';
import '../sheet/pdf.dart' show SheetInfo, halfNoteFits, halfNoteLimit, topBand;
import '../sheet/template.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'class_dot.dart';
import 'item_scoring_sheet.dart' show PointsStepper, pointsValue;
import 'page.dart';
import 'sheet_preview.dart';

/// The quiz ids of [templates] printed 2 or 4 per page.
Set<int> multiUpIdsOf(Iterable<Template> templates) => {for (final t in templates) if (t.perPage > 1) t.id};

/// The most Student ID columns a sheet can have.

const _oneQuestion = {'numerical', 'matrix', 'ranking'};

/// True / False as a choice of "choices per question"; other values are the number of letters.
const _trueFalse = 0;

const _oldTypes = {
  'options': 'Choose one',
  'true_false': 'True / False',
  'multi_select': 'Select all that apply',
  'numerical': 'Number',
  'matrix': 'Grid',
  'ranking': 'Ranking',
  'ordinal_scale': 'Rating scale',
};

int questionsIn(Map<String, dynamic> section) =>
    _oneQuestion.contains(section['type']) ? 1 : section['count'] as int? ?? 0;

int totalQuestions(List<Map<String, dynamic>> sections) => sections.fold(0, (n, s) => n + questionsIn(s));

/// "True / False", "A to D", or an old section type's name.
String sectionLabel(Map<String, dynamic> s) => switch ((s['type'], s['options'])) {
      ('options', 3) => 'A to C',
      ('options', 4) => 'A to D',
      ('options', 5) => 'A to E',
      (final type, _) => _oldTypes[type] ?? '$type',
    };

/// "10 True / False + 20 A to D".
String sectionsLine(List<Map<String, dynamic>> sections) =>
    sections.map((s) => '${questionsIn(s)} ${sectionLabel(s)}').join(' + ');

/// The fewest right answers that pass: the score's percent must reach the mark, never round up to it.
int toPass(int total, int percent) => (total * percent + 99) ~/ 100;

/// The paper's name as printed in messages. A spec without one is laid out on A4.
String paperName(Map<String, dynamic> base) => base['paper'] == 'letter' ? 'Letter' : 'A4';

bool _fits(List<Map<String, dynamic>> sections, Map<String, dynamic> base) {
  try {
    layoutSheet({...base, 'sections': sections, 'id': 0});
    return true;
  } on TemplateError {
    return false;
  }
}

/// Why these sections cannot make a quiz, or null. [base] is the spec's paper and Student ID digits.
String? sectionsError(List<Map<String, dynamic>> sections, Map<String, dynamic> base) {
  const noRoom = 'These questions do not fit on one page.';
  final total = totalQuestions(sections);
  if (sections.length > 1) {
    if (total > 100) return 'A quiz can have at most 100 questions.';
    if (sections.any((s) => questionsIn(s) < 1)) return 'Each section needs at least one question.';
    return _fits(sections, base) ? null : noRoom;
  }
  final section = sections.single;
  if (!splittable.contains(section['type'])) return _fits(sections, base) ? null : noRoom;
  if (total >= 1 && total <= 100 && _fits(sections, base)) return null;
  var limit = 100;
  while (limit > 1 && !_fits([{...section, 'count': limit}], base)) {
    limit--;
  }
  return total < 1
      ? 'Type any number from 1 to $limit.'
      : '${sectionLabel(section)} fits up to $limit questions on ${paperName(base)}.';
}

/// The same questions, whichever order each section's keys are in.
bool sameSections(List<Map<String, dynamic>> a, List<Map<String, dynamic>> b) {
  String text(List<Map<String, dynamic>> s) => jsonEncode([for (final m in s) SplayTreeMap<String, dynamic>.of(m)]);
  return text(a) == text(b);
}

/// [sameSections] without points and scoring: those change scores, never the printed sheet (spec 2026-12-14).
bool sameLayout(List<Map<String, dynamic>> a, List<Map<String, dynamic>> b) {
  List<Map<String, dynamic>> bare(List<Map<String, dynamic>> s) => [for (final m in s) {...m}..remove('points')..remove('scoring')];
  return sameSections(bare(a), bare(b));
}

/// Something that blocks a save: the field's name for the footer, and the key on its place in the form.
typedef FormProblem = ({String field, GlobalKey key});

const _noName = 'Give the quiz a name.', _badPass = 'Type a number from 1 to 100.';

/// What the teacher has filled in so far. Listen to it to rebuild the page.
class QuizFormValues extends ChangeNotifier {
  QuizFormValues({
    String name = '',
    required Map<String, dynamic> base,
    required List<Map<String, dynamic>> sections,
    this.passPercent = 70,
    Set<int>? classIds,
    this.date,
  })  : name = TextEditingController(text: name),
        instructions = TextEditingController(text: base['instructions'] as String? ?? ''),
        base = {...base},
        _sections = sections,
        classIds = classIds ?? {} {
    _error = sectionsError(sections, _onePerPage);
    _checkNote();
    this.name.addListener(notifyListeners);
    instructions.addListener(() {
      _checkNote();
      notifyListeners();
    });
  }

  final TextEditingController name;

  /// Where each field is on the form, for [problems] to scroll to.
  final _nameKey = GlobalKey(), _countKey = GlobalKey(), _passKey = GlobalKey(), _classesKey = GlobalKey(), _noteKey = GlobalKey();

  /// The summary card: the pass mark, classes and instructions live in its Quiz settings sheet, so their problems
  /// point here.
  final settingsKey = GlobalKey();

  /// What blocks a save, in screen order. [count] is what is wrong with the questions; [classes], that the ticked ones block.
  List<FormProblem> problems({required String? count, required bool classes}) => [
        if (trimmedName.isEmpty) (field: 'Quiz name', key: _nameKey),
        if (count != null) (field: 'Questions', key: _countKey),
        if (passError) (field: 'Pass mark', key: settingsKey),
        if (classes) (field: 'Classes', key: settingsKey),
        if (noteError != null) (field: 'Instructions', key: settingsKey),
      ];

  /// Printed on the sheet beside the ID block, above the MARK legend; kept in the quiz spec, left out when blank.
  final TextEditingController instructions;
  final Map<String, dynamic> base;
  int passPercent;

  /// The Custom pass mark field holds something that is not 1 to 100: nothing may be saved until it is fixed.
  bool passError = false;
  final Set<int> classIds;
  DateTime? date;

  List<Map<String, dynamic>> _sections;
  List<Map<String, dynamic>> get sections => _sections;
  set sections(List<Map<String, dynamic>> s) {
    _sections = s;
    _moveToOne();
    _error = sectionsError(s, _onePerPage);
    _checkNote();
    notifyListeners();
  }

  /// [base] as laid out 1 per page: the count's limits and the error line answer for the quiz, not for the format.
  Map<String, dynamic> get _onePerPage => {...base}..remove('per_page');

  late String? _error;
  String? get error => _error;

  void change(VoidCallback f) {
    f();
    notifyListeners();
  }

  /// One section of a type the count and choices fields can show.
  bool get simple =>
      _sections.length == 1 &&
      switch ((_sections.single['type'], _sections.single['options'])) {
        ('true_false', _) || ('options', 3 || 4 || 5) => true,
        _ => false,
      };

  int get count => _sections.single['count'] as int? ?? 0;

  /// Points each question of the one section is worth; stored only when not 1.
  double get points => (_sections.single['points'] as num?)?.toDouble() ?? 1;
  set points(double p) => sections = [{..._sections.single, 'points': pointsValue(p)}..removeWhere((k, v) => k == 'points' && v == 1)];
  set count(int n) => sections = [{..._sections.single, 'count': n}];

  /// Whether the one section could have [n] questions on this paper (1 per page: a format that no longer fits moves to 1).
  bool fits(int n) => _fits([{..._sections.single, 'count': n}], _onePerPage);

  /// Sheets per A4 page: 1 (full page) or 2 (cut in half). Stored as spec `per_page`, left out when 1.
  int get perPage => base['per_page'] as int? ?? 1;
  set perPage(int n) {
    n == 1 ? base.remove('per_page') : base['per_page'] = n;
    movedNote = null;
    sections = _sections; // checks the note against the new format
  }

  /// Whether this quiz fits [n] sheets per page on its paper.
  bool fitsPerPage(int n) =>
      n == 1 ? _fits(_sections, _onePerPage) : base['paper'] != 'letter' && _fits(_sections, {...base, 'per_page': n});

  /// "Changed to 1 per page: …" after a change made the chosen format not fit; shown under the control until the teacher picks.
  String? movedNote;
  String? _because;

  void _moveToOne() {
    // a quiz that fits no format has its own error line: nothing is moved for it
    if (perPage == 1 || fitsPerPage(perPage) || !fitsPerPage(1)) return;
    final n = totalQuestions(_sections);
    final what = _because == null ? plural(n, 'question') : '$_because with ${plural(n, 'question')}';
    movedNote = "Changed to 1 per page: $what don't fit $perPage per page.";
    base.remove('per_page');
  }

  /// The most questions the one section could have at [n] per page.
  int capacity(int n) {
    var (lo, hi) = (0, 100);
    final b = n == 1 ? _onePerPage : {...base, 'per_page': n};
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      _fits([{..._sections.single, 'count': mid}], b) ? lo = mid : hi = mid - 1;
    }
    return lo;
  }

  /// Why [n] per page is off, or null when it can be picked.
  String? perPageWhyNot(int n) {
    if (n == 1 || fitsPerPage(n)) return null;
    if (base['paper'] == 'letter') return 'Only on A4 paper';
    return simple
        ? 'This quiz has $count, so $n per page is off.'
        : "These questions don't fit $n per page.";
  }

  /// The line under the control: what changed, and what each format holds.
  String perPageNote({required bool locked}) {
    if (locked) return [?movedNote, 'Locked: sheets are out there'].join(' ');
    final why = perPageWhyNot(2);
    return [
      ?movedNote,
      if (base['paper'] == 'letter')
        why!
      else if (simple)
        '1 per page fits up to ${capacity(1)}, 2 up to ${capacity(2)}.${why == null ? '' : ' $why'}'
      else
        ?why,
    ].join(' ');
  }

  /// Whether this full-page quiz lays out with questions beside the ID block, so its panel is the half page's
  /// two-line band (spec 2026-12-06-sheet-100). Asked of the layout once per base and sections.
  bool get besideId {
    if (perPage != 1) return false;
    final key = '${jsonEncode(base)}|${jsonEncode(_sections)}';
    if (key != _besideKey) {
      _besideKey = key;
      try {
        _beside = topBand(Template.fromJson(layoutSheet({...base, 'sections': _sections, 'id': 0})));
      } on TemplateError {
        _beside = false; // the questions have their own error line
      }
    }
    return _beside;
  }

  String? _besideKey;
  var _beside = false;

  /// What the teacher's note may be: a half page, or a sheet with questions beside the ID, has room for less.
  int get noteLimit => perPage > 1 || besideId ? halfNoteLimit : 160;

  /// Why the note cannot be printed 2 per page, or null. A note is checked with the real fonts, so it is not known
  /// until [noteChecking] is false.
  String? noteError;
  bool noteChecking = false;
  bool get noteOk => noteError == null && !noteChecking;
  var _noteSeq = 0, _disposed = false;
  String? _noteChecked;

  void _checkNote() {
    final text = instructions.text.trim();
    final length = instructions.text.characters.length; // as the field's limiter counts
    final key = '$text|$length|${jsonEncode(base)}|${jsonEncode(_sections)}';
    if (key == _noteChecked) return; // the cursor moved, nothing else did
    _noteChecked = key;
    final seq = ++_noteSeq;
    noteChecking = false;
    noteError = null;
    if (text.isEmpty) return;
    if (length > noteLimit) {
      final fit = perPage > 1 ? ' to fit $perPage per page' : besideId ? ' to fit ${totalQuestions(_sections)} questions' : '';
      noteError = 'Shorten it to $noteLimit characters$fit.';
      return;
    }
    final beside = besideId;
    if (perPage < 2 && !beside) return;
    final Template t;
    try {
      t = Template.fromJson(layoutSheet({...base, 'sections': _sections, 'id': 0}));
    } on TemplateError {
      return; // the questions have their own error line
    }
    noteChecking = true;
    final doesNotFit = beside
        ? "This note doesn't fit beside ${totalQuestions(_sections)} questions. Shorten it, or use fewer questions."
        : "This note doesn't fit on a half page. Shorten it, or pick 1 per page.";
    halfNoteFits(t, text).then((ok) {
      if (seq != _noteSeq || _disposed) return;
      noteChecking = false;
      if (!ok) noteError = doesNotFit;
      notifyListeners();
    }, onError: (Object _) {
      if (seq != _noteSeq || _disposed) return;
      noteChecking = false;
      noteError = doesNotFit;
      notifyListeners();
    });
  }

  int get choices => _sections.single['type'] == 'true_false' ? _trueFalse : _sections.single['options'] as int;
  set choices(int c) => sections = [
        c == _trueFalse
            ? ({..._sections.single, 'type': 'true_false'}..remove('options'))
            : {..._sections.single, 'type': 'options', 'options': c}
      ];

  /// How many columns the sheet has for the Student ID.
  int get digits => base['student_id_digits'] as int? ?? 6;
  set digits(int n) {
    raisedNote = null;
    base['student_id_digits'] = n;
    _because = '$n ID digits';
    sections = _sections; // the questions must be checked against the new layout
    _because = null;
  }

  /// "ID digits set to 12 to fit …", until the next change to classes or digits.
  String? raisedNote;

  /// Raises the digits to the longest ID in [added], as far as a sheet goes. Never lowers them.
  void raiseDigits(Iterable<ClassChoice> added) {
    final longest = added.fold(0, (n, c) => max(n, c.longestId));
    if (min(longest, maxIdDigits) <= digits) return;
    digits = min(longest, maxIdDigits);
    if (longest > maxIdDigits) return; // the problem line says why 12 is not enough
    raisedNote = 'ID digits set to $longest to fit ${joinNames([for (final c in added) if (c.longestId == longest) c.name])}.';
    notifyListeners();
  }

  String get trimmedName => name.text.trim();

  Map<String, dynamic> get spec {
    final s = {...base, 'name': trimmedName, 'sections': _sections}..remove('instructions');
    if (instructions.text.trim().isNotEmpty) s['instructions'] = instructions.text.trim();
    return s;
  }

  @override
  void dispose() {
    _disposed = true;
    name.dispose();
    instructions.dispose();
    super.dispose();
  }
}

/// One row of "Classes taking it".
class ClassChoice {
  const ClassChoice({required this.list, required this.detail, this.longestId = 0, this.onQuiz = false, this.locked = false, this.shownFirst = true});
  final ClassList list;
  final String detail;

  int get id => list.id;
  String get name => list.name;

  /// The most digits any ID on the class list has (see [longestId]).
  final int longestId;

  /// Was on the quiz when Edit quiz opened.
  final bool onQuiz;

  /// Has sheets on this quiz: it stays ticked.
  final bool locked;

  /// Listed before the teacher asks to see the others.
  final bool shownFirst;
}

/// One class with its tick and [ClassChoice.detail]; a null [onTap] is a class that stays as it is.
class ClassChoiceRow extends StatelessWidget {
  const ClassChoiceRow(this.choice, {super.key, required this.ticked, required this.onTap, this.top = true});
  final ClassChoice choice;
  final bool ticked, top;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = choice;
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: top ? BoxDecoration(border: Border(top: BorderSide(color: p.hairline))) : null,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(spacing: 12, children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: ticked,
                onChanged: onTap == null ? null : (_) => onTap!(),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(spacing: 8, children: [
                  ClassDot(c.list),
                  Expanded(child: Text(c.name, style: sheetText(15, weight: FontWeight.w700))),
                ]),
                // Large text leaves no room beside the name: the count goes under it.
                if (largeText(context)) Text(c.detail, style: sheetText(12, color: p.muted)),
              ]),
            ),
            if (!largeText(context)) Text(c.detail, style: sheetText(12, color: p.muted)),
          ]),
        ),
      ),
    );
  }
}

/// The one-tap fix under an ID-digits problem.
class UseDigitsButton extends StatelessWidget {
  const UseDigitsButton(this.digits, {super.key, required this.onPressed});
  final int digits;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundColor: context.palette.ink,
            textStyle: sheetText(14, weight: FontWeight.w700)),
        onPressed: onPressed,
        child: Text('Use $digits digits', style: const TextStyle(decoration: TextDecoration.underline)),
      );
}

/// The length of the longest ID in [students] that is in class [classId]; pass only those still on their list.
/// IDs are text, so leading zeros count.
int longestId(Iterable<Student> students, int classId) =>
    students.where((s) => s.classListId == classId).fold(0, (n, s) => max(n, s.studentId.length));

/// Why the sheet's ID columns can't hold the ticked classes' IDs, the digits that would ([use] null: none, from here),
/// and whether it blocks saving. With sheets out, a class already on the quiz only warns: blocking would lock the quiz.
({String text, int? use, bool blocks})? idProblem(QuizFormValues v, List<ClassChoice> classes, {bool locked = false}) {
  var long = [for (final c in classes) if ((v.classIds.contains(c.id) || c.locked) && c.longestId > v.digits) c];
  if (long.isEmpty) return null;
  var blocks = true;
  if (locked) {
    final added = [for (final c in long) if (!c.onQuiz) c];
    blocks = added.isNotEmpty;
    if (blocks) long = added; // the line is about what blocks
  }
  final over = [for (final c in long) if (c.longestId > maxIdDigits) c];
  if (over.isNotEmpty) long = over;
  final one = long.length == 1;
  final n = long.fold(0, (n, c) => max(n, c.longestId));
  final ids = 'IDs in ${joinNames([for (final c in long) c.name])} have ${one ? '' : 'up to '}$n digits.';
  if (over.isNotEmpty) return (text: '$ids An answer sheet holds at most $maxIdDigits. Shorten them in the class list.', use: null, blocks: blocks);
  if (locked) {
    return (text: "$ids The printed sheets hold ${v.digits}, so ${one ? "this class" : "these classes"} can't use this quiz. Make a new quiz for ${one ? 'it' : 'them'}.", use: null, blocks: blocks);
  }
  return (text: '$ids This sheet holds ${v.digits}.', use: n, blocks: blocks);
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.problem, this.size = 14, this.gap = 6});
  final String text;

  /// What is wrong with the field: the label looks as usual (the border and the reason say it) and is read with this.
  final String? problem;
  final double size, gap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = Text(text,
        semanticsLabel: problem == null ? null : '$text, $problem',
        style: sheetText(size, weight: FontWeight.w700, color: p.muted));
    return Padding(padding: EdgeInsets.only(bottom: gap), child: label);
  }
}

/// [child] (a text field) with its label above it, as the boards draw fields; a screen reader still hears the label.
class FieldWithLabel extends StatelessWidget {
  const FieldWithLabel(this.label, {super.key, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [FieldLabel(label), Semantics(label: label, child: child)]);
}

/// A tappable box with a title, a line under it, and a chevron.
class BoxRow extends StatelessWidget {
  const BoxRow({super.key, required this.title, required this.subtitle, this.action, required this.onTap});
  final String title, subtitle;
  final String? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = RoundedRectangleBorder(side: BorderSide(color: p.outline), borderRadius: BorderRadius.circular(12));
    return Material(
      color: Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(spacing: 12, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: sheetText(15, weight: FontWeight.w700)),
                Text(subtitle, style: sheetText(12, color: p.muted).copyWith(height: 1.4)),
              ]),
            ),
            if (action != null) Text(action!, style: sheetText(14, weight: FontWeight.w700)),
            BoardIcons.chevronRight(size: 17, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

/// A square outlined + or -.
class StepButton extends StatelessWidget {
  const StepButton({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          foregroundColor: context.palette.ink,
          fixedSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.padded, // drawn 44, tapped 48
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          side: BorderSide(color: context.palette.outline),
        ),
      );
}

/// Used by New quiz, Edit quiz and Sections: a close or back button with a note beside it, the title, the
/// fields, and a footer with a summary line and two buttons.
class FormPage extends StatefulWidget {
  const FormPage({
    super.key,
    this.closeIcon = Icons.close,
    required this.closeLabel,
    this.centered = false,
    this.note,
    this.eyebrow,
    required this.title,
    required this.children,
    this.summary,
    this.secondary,
    this.onSecondary,
    required this.primary,
    this.primaryIcon,
    required this.onPrimary,
    this.problems = const [],
    this.revealed = false,
    this.onReveal,
    this.secondarySaves = true,
  });

  /// What blocks a save, in screen order. While there is any, the buttons stay on and a tap shows them all instead.
  final List<FormProblem> problems;

  /// A button has been tapped with [problems]: the footer lists them. [onReveal] asks for this.
  final bool revealed;
  final VoidCallback? onReveal;

  /// False when the second button only leaves (Cancel): [problems] don't stop it.
  final bool secondarySaves;

  final IconData closeIcon;

  /// New and Edit quiz: the close button, and the title centred beside it, with no note or eyebrow.
  final bool centered;
  final String closeLabel;
  final String? note, eyebrow, secondary;
  final String title, primary;
  final IconData? primaryIcon;
  final List<Widget> children;
  final Widget? summary;
  final VoidCallback? onSecondary, onPrimary;

  @override
  State<FormPage> createState() => _FormPageState();

  /// For a save that is not a footer button (a field's Done, New class's Import Excel): with problems, shows them as
  /// a footer tap does and returns true, so the caller does not save.
  static bool reveal(BuildContext context) {
    final page = context.findAncestorStateOfType<_FormPageState>();
    if (page == null || page.widget.problems.isEmpty) return false;
    page._reveal();
    return true;
  }
}

class _FormPageState extends State<FormPage> {
  final _scroll = ScrollController();
  final _more = ValueNotifier(false); // the form goes on below what shows

  @override
  void dispose() {
    _scroll.dispose();
    _more.dispose();
    super.dispose();
  }

  bool _measure(ScrollMetrics m, int depth) {
    if (depth == 0) _more.value = m.extentAfter > 8; // a list inside the form has its own end
    return false;
  }

  /// Marks every problem, then shows the first and puts the cursor in its field.
  void _reveal() {
    widget.onReveal?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.problems.isEmpty) return;
      final target = widget.problems.first.key.currentContext;
      if (target == null) return;
      // focused only once there: focusing scrolls just the field into view and would leave its label off screen
      await Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300));
      if (!target.mounted) return;
      FocusNode? field;
      void find(Element e) {
        if (e.widget case final EditableText t) field ??= t.focusNode;
        if (field == null) e.visitChildElements(find);
      }
      (target as Element).visitChildElements(find);
      field?.requestFocus();
    });
  }

  VoidCallback? _gate(VoidCallback? go) => go == null || widget.problems.isEmpty ? go : _reveal;

  /// The fade over the bottom of a form that goes on, with a pill that scrolls most of a screen.
  Widget _moreBelow(Palette p) => Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.paper.withValues(alpha: 0), p.paper], stops: const [0, .7]),
              ),
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 4),
          alignment: Alignment.bottomCenter,
          // a screen reader already hears that the list scrolls
          child: ExcludeSemantics(
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _scroll.animateTo(
                  (_scroll.offset + _scroll.position.viewportDimension * .8).clamp(0, _scroll.position.maxScrollExtent),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 34),
                    padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
                    decoration: ShapeDecoration(color: p.soft, shape: StadiumBorder(side: BorderSide(color: p.outline))),
                    child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                      BoardIcons.arrowDown(size: 16, color: p.ink, stroke: 2.4),
                      Flexible(child: Text('More below', style: sheetText(13, weight: FontWeight.w700, color: p.ink))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final FormPage(:closeIcon, :closeLabel, :centered, :note, :eyebrow, :title, :children, :secondary, :primary, :primaryIcon, :problems) = widget;
    final summary = widget.revealed && problems.isNotEmpty
        ? Text('Fix ${plural(problems.length, 'thing')}.', style: sheetText(14, weight: FontWeight.w700, color: context.palette.red))
        : widget.summary;
    final p = context.palette;
    final stacked = largeText(context);
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SizedBox(width: centered ? 12 : 6),
            IconButton(tooltip: closeLabel, icon: Icon(closeIcon), onPressed: () => Navigator.maybePop(context)),
            if (centered) ...[
              Expanded(child: Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(26, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.52))),
              const SizedBox(width: 60),
            ] else
            Expanded(
              child: note == null
                  ? const SizedBox.shrink()
                  : Padding(padding: const EdgeInsets.only(right: gutter), child: Text(note, textAlign: TextAlign.end, style: sheetText(13, color: p.muted))),
            ),
          ]),
          Expanded(
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) => _measure(n.metrics, n.depth),
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (n) => _measure(n.metrics, n.depth),
                child: Stack(fit: StackFit.expand, children: [
                  ScrollbarTheme(
                    data: ScrollbarThemeData(
                      thickness: const WidgetStatePropertyAll(4),
                      thumbColor: WidgetStatePropertyAll(p.muted.withValues(alpha: .7)),
                      radius: const Radius.circular(2),
                      crossAxisMargin: 3,
                      mainAxisMargin: 6,
                    ),
                    child: Scrollbar(
                      controller: _scroll,
                      thumbVisibility: true,
                      child: ListView(controller: _scroll, padding: const EdgeInsets.only(bottom: 24), children: [
                        // one child, so every field is built and a problem can be scrolled to
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!centered)
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  if (eyebrow != null)
                    Text(eyebrow.toUpperCase(),
                        semanticsLabel: eyebrow,
                        style: sheetText(13, weight: FontWeight.w700, color: p.muted).copyWith(letterSpacing: 0.78)),
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: pageTitle(p.ink)),
                ]),
              ),
              ...children,
                        ]),
                      ]),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _more,
                    builder: (context, more, _) => more ? Positioned(left: 0, right: 0, bottom: 0, child: _moreBelow(p)) : const SizedBox.shrink(),
                  ),
                ]),
              ),
            ),
          ),
          // With the keyboard up the footer would leave the fields no room.
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              ?summary,
              // Side by side, large text leaves the primary button too narrow for its words.
              Flex(
                direction: stacked ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: stacked ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
                spacing: 10,
                children: [
                  if (secondary != null)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56), padding: const EdgeInsets.symmetric(horizontal: 20)),
                      onPressed: widget.secondarySaves ? _gate(widget.onSecondary) : widget.onSecondary,
                      child: Text(secondary),
                    ),
                  Flexible(
                    fit: FlexFit.tight,
                    flex: stacked ? 0 : 1,
                    child: FilledButton(
                      style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                      onPressed: _gate(widget.onPrimary),
                      child: primaryIcon == null
                          ? Text(primary)
                          : Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
                              Icon(primaryIcon, size: 20),
                              Flexible(child: Text(primary, textAlign: TextAlign.center)),
                            ]),
                    ),
                  ),
                ],
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A small line in the footer: what is wrong, in place of the summary.
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key, this.action});
  final String text;

  /// A button under the words that fixes it.
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
        Icon(Icons.error_outline, size: 20, color: context.palette.red),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: sheetText(14, weight: FontWeight.w700, color: context.palette.red)),
            if (action != null) Transform.translate(offset: const Offset(-12, 0), child: action), // its words line up with the line's
          ]),
        ),
      ]);
}

/// A problem's reason under its field: one red line, read out when it first shows.
class FieldProblem extends StatelessWidget {
  const FieldProblem(this.text, {super.key, this.action});
  final String text;

  /// A button under the words that fixes it.
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: sheetText(14, weight: FontWeight.w700, color: context.palette.red)),
            if (action != null) Transform.translate(offset: const Offset(-12, 0), child: action), // its words line up with the line's
          ]),
        ),
      );
}

/// The red box of a field with a problem, in place of the theme's usual one.
InputDecoration withProblem(InputDecoration d, Palette p) {
  OutlineInputBorder side(double width) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.red, width: width));
  return d.copyWith(enabledBorder: side(1), focusedBorder: side(2));
}

/// The fields New quiz and Edit quiz share.
class QuizForm extends StatefulWidget {
  const QuizForm({
    super.key,
    required this.values,
    required this.heading,
    required this.classes,
    required this.editing,
    this.countNote,
    this.countError,
    this.digitsLocked = false,
    this.keepsPrint = false,
    this.perPageLocked = false,
    this.answerKey,
    this.moreExtra,
    this.keyMethod,
    this.keySummary = '',
    this.templateId = 0,
    this.revealed = false,
  });

  /// A save was tapped with problems: an empty name is marked too.
  final bool revealed;

  final QuizFormValues values;

  /// The id the sheet prints with (its corner markers and footer): the quiz's own, or the one New quiz will give.
  final int templateId;

  /// Above the title on Sections, such as "New quiz · Math Quiz 4".
  final String heading;
  final List<ClassChoice> classes;
  final bool editing;
  final String? countNote;

  /// What is wrong with the questions, shown by the count.
  final String? countError;

  /// Sheets are out there: their ID columns are fixed, like the rest of the layout.
  final bool digitsLocked;

  /// Saving keeps the printed sheets, so their ID columns are what a class must fit (see [idProblem]).
  final bool keepsPrint;

  /// Sheets are out there: the sheets per page are fixed too.
  final bool perPageLocked;

  /// Edit quiz's row, below the classes.
  final Widget? answerKey;

  /// A field at the end of More options, such as which retake score counts.
  final Widget? moreExtra;

  /// New quiz's rows, in a box below the classes.
  final Widget? keyMethod;

  /// What the closed Answer key box says about [keyMethod].
  final String keySummary;

  @override
  State<QuizForm> createState() => _QuizFormState();
}

class _QuizFormState extends State<QuizForm> {
  static const _presets = [20, 50, 100];
  static const _customPill = -1;
  static const _passPresets = [50, 60, 70, 80];

  QuizFormValues get _v => widget.values;
  late final _customCount = TextEditingController(text: _v.simple ? '${_v.count}' : '');
  late final _passText = TextEditingController(text: '${_v.passPercent}');
  final _countFocus = FocusNode();
  late var _custom = _v.simple && !_presets.contains(_v.count);

  /// The count field is shown while typing; after that the pill holds the number.
  var _countOpen = false;
  late var _passCustom = !_passPresets.contains(_v.passPercent);
  var _showAllClasses = false;
  var _classesOpen = true;

  /// Bumped on every setState, so the open Quiz settings sheet (another route) rebuilds with the form.
  final _sheetTick = ValueNotifier(0);
  var _sheetOpen = false;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheetTick.value++;
  }

  @override
  void didUpdateWidget(QuizForm old) {
    super.didUpdateWidget(old);
    // the screen rebuilt the form (its key method or retake rule changed): the open sheet shows the new widgets too
    if (_sheetOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sheetTick.value++;
      });
    }
    // Create quiz was tapped with a problem that lives in the sheet: open it there
    if (widget.revealed && !old.revealed && _v.trimmedName.isNotEmpty && _sheetProblem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSettings();
      });
    }
  }

  /// A problem of a field in the Quiz settings sheet, for the card to say.
  String? get _sheetProblem {
    final ids = idProblem(_v, widget.classes, locked: widget.keepsPrint);
    if (ids != null && ids.blocks) return ids.text;
    if (_v.passError) return _badPass;
    return _v.noteError;
  }

  /// A greyed count that was tapped, and the form as it was then: its reason shows until the next change.
  (int, String)? _noFit;

  String get _asFilled => '${jsonEncode(_v.spec)}|${_v.passPercent}|${_v.passError}|${_v.classIds}|${_v.date}';

  void _forgetNoFit() {
    if (_noFit case (_, final was) when was != _asFilled) _noFit = null;
  }

  @override
  void initState() {
    super.initState();
    _v.addListener(_forgetNoFit);
    _countFocus.addListener(() {
      if (!_countFocus.hasFocus && _custom && _countOpen && _v.error == null && _v.count >= 1) setState(() => _countOpen = false);
    });
  }

  @override
  void dispose() {
    _v.removeListener(_forgetNoFit);
    _customCount.dispose();
    _passText.dispose();
    _countFocus.dispose();
    _sheetTick.dispose();
    super.dispose();
  }

  Future<void> _openSections() async {
    final sections = await Navigator.push<List<Map<String, dynamic>>>(
      context,
      MaterialPageRoute(
        builder: (_) => SectionsEditorScreen(
          heading: widget.heading,
          base: _v.base,
          sections: _v.sections,
          passPercent: _v.passPercent,
        ),
      ),
    );
    if (sections == null || !mounted) return;
    setState(() {
      _v.sections = sections;
      if (_v.simple) {
        _customCount.text = '${_v.count}';
        _custom = !_presets.contains(_v.count);
        _countOpen = false;
      }
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context, initialDate: _v.date ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) _v.change(() => _v.date = DateTime(d.year, d.month, d.day));
  }

  static InputDecoration _box(BuildContext context, {bool problem = false}) {
    final p = context.palette;
    OutlineInputBorder side(Color c, [double width = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: width));
    final box = InputDecoration(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      enabledBorder: side(p.outline),
      focusedBorder: side(p.ink, 2),
    );
    return problem ? withProblem(box, p) : box;
  }

  Widget _gap(Widget child, {double top = 10}) =>
      Padding(padding: EdgeInsets.fromLTRB(gutter, top, gutter, 0), child: child);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final noName = widget.revealed && _v.trimmedName.isEmpty ? _noName : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _gap(top: 14, Column(key: _v._nameKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FieldLabel('Quiz name', problem: noName),
        Semantics(
          label: noName == null ? 'Quiz name' : 'Quiz name, $noName',
          child: TextField(
            key: const ValueKey('quiz-name'),
            controller: _v.name,
            textCapitalization: TextCapitalization.sentences,
            style: sheetText(17),
            decoration: _box(context, problem: noName != null).copyWith(hintText: 'For example, Math Quiz 4', hintStyle: sheetText(17, color: p.muted)),
            onSubmitted: (_) => FormPage.reveal(context), // the footer hides under the keyboard
            // the name is printed between the markers: past this it would shrink to nothing
            inputFormatters: [LengthLimitingTextInputFormatter(120)],
          ),
        ),
        if (noName != null) FieldProblem(noName),
      ])),
      if (_v.simple) ...[
        _gap(top: 14, _count(p)),
        _gap(top: 14, _choices(p)),
      ] else ...[
        _gap(top: 14, Column(key: _v._countKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BoxRow(title: 'Edit sections', subtitle: sectionsLine(_v.sections), onTap: _openSections),
          if (widget.countError != null) FieldProblem(widget.countError!),
        ])),
        if (widget.countNote != null) _gap(top: 2, _printNote(p)),
      ],
      _gap(top: 16, _summaryCard(p)),
      if (widget.answerKey != null) _gap(widget.answerKey!),
      _gap(top: 14, _preview()),
    ]);
  }

  /// The last row of More options: opens the sections editor.
  Widget _mixRow(Palette p) => MergeSemantics(
        child: InkWell(
          onTap: _openSections,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(spacing: 12, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Mix question types', style: sheetText(15, weight: FontWeight.w700)),
                  Text('Different choices in one quiz', style: sheetText(12, color: p.muted)),
                ]),
              ),
              BoardIcons.chevronRight(size: 17, color: p.muted),
            ]),
          ),
        ),
      );

  /// The page as it will print, for what is filled in now.
  Widget _preview() {
    final v = _v;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SheetPreview(
        specKey: '${v.noteOk}${widget.templateId}${jsonEncode(v.spec)}',
        // a note the half page may not hold is being checked, or has no room: sheetPdf refuses it, so keep the last page
        template: () => v.noteOk ? Template.fromJson(layoutSheet({...v.spec, 'id': widget.templateId})) : null,
        info: SheetInfo(
          date: v.date,
          classes: [for (final c in widget.classes) if (v.classIds.contains(c.id)) (c.name, classColor(c.list).toARGB32() & 0xFFFFFF)],
          instructions: v.instructions.text.trim(),
        ),
      ),
    );
  }

  /// "Sheets per A4 page", as the New quiz board draws it. An option that does not fit is greyed, and its reason is
  /// read out with it; 4 per page is not offered until it has passed its own gate.
  Widget _perPage(Palette p) {
    final locked = widget.perPageLocked;
    Widget seg(int n, String big, String small) {
      final why = locked ? 'Locked: sheets are out there' : _v.perPageWhyNot(n);
      final on = _v.perPage == n;
      final color = on ? p.paper : p.ink;
      final cue = on ? p.paper : p.passed;
      return Expanded(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          enabled: why == null,
          label: '$n per page, $small${n == 2 ? ', saves paper and trees' : ''}${why == null ? '' : '. $why'}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: why == null && !on ? () => _v.perPage = n : null,
            child: Opacity(
              opacity: why == null || on ? 1 : .4,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6), // clear of the pill's round ends
                alignment: Alignment.center,
                decoration: on ? ShapeDecoration(color: p.ink, shape: const StadiumBorder()) : null,
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 1, children: [
                  Text(big, style: sheetText(16, weight: FontWeight.w800, color: color)),
                  Text(small, textAlign: TextAlign.center, style: sheetText(12, weight: FontWeight.w700, color: color)),
                  if (n == 2)
                    Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, spacing: 4, children: [
                      BoardIcons.tree(size: MediaQuery.textScalerOf(context).scale(14), color: cue),
                      Text('saves paper and trees', textAlign: TextAlign.center, style: sheetText(12, weight: FontWeight.w700, color: cue)),
                    ]),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 14), // the board's box pads 14 under its last row
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FieldLabel('Sheets per ${paperName(_v.base)} page'),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: ShapeDecoration(color: p.soft, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [seg(1, '1', 'full page'), seg(2, '2', 'cut in half')])),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(_v.perPageNote(locked: locked), style: sheetText(12, color: p.muted).copyWith(height: 1.4)),
        ),
      ]),
    );
  }

  /// "Changing this means printing new sheets.", under the count and the choices of a printed quiz.
  Widget _printNote(Palette p) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: BoardIcons.printer(size: 14, color: p.muted)),
          Expanded(child: Text(widget.countNote!, style: sheetText(12, color: p.muted).copyWith(height: 1.4))),
        ]),
      );

  /// A bordered box that opens to show [children] under a hairline: title, a line saying what is inside,
  /// and a chevron.
  Widget _collapsible(Palette p, String title, String summary, bool open, VoidCallback toggle, List<Widget> children, {String? problem}) {
    return Container(
      decoration: BoxDecoration(border: Border.all(color: problem == null ? p.outline : p.red), borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: toggle,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              alignment: Alignment.centerLeft,
              child: Row(spacing: 12, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, semanticsLabel: problem == null ? null : '$title, $problem', style: sheetText(15, weight: FontWeight.w700)),
                    if (summary.isNotEmpty)
                      Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: sheetText(12, color: p.muted)),
                  ]),
                ),
                (open ? BoardIcons.chevronUp : BoardIcons.chevronDown)(size: 17, color: p.muted),
              ]),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
      ]),
    );
  }

  Widget _count(Palette p) => Column(key: _v._countKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FieldLabel('Questions', problem: widget.countError),
        PillChoice<int>(
          options: [
            for (final n in _presets) (n, '$n'),
            (_customPill, _custom && !_countOpen && _v.count >= 1 ? '${_v.count}' : 'Custom'),
          ],
          current: _custom ? _customPill : _v.count,
          disabled: {for (final n in _presets) if (!_v.fits(n)) n},
          // the chosen count has its own red line already
          onDisabled: (n) => setState(() => _noFit = n == _v.count ? null : (n, _asFilled)),
          whyNot: _whyNotText,
          onPick: (n) => setState(() {
            _noFit = null;
            _custom = n == _customPill;
            _countOpen = _custom;
            if (_custom) {
              _customCount.text = '${_v.count}';
            } else {
              _v.count = n;
            }
          }),
        ),
        if (_custom && _countOpen)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(spacing: 12, children: [
              SizedBox(
                width: 96,
                child: Semantics(
                  label: ['Custom number of questions', ?widget.countError].join(', '),
                  child: TextField(
                    key: const ValueKey('custom-count'),
                    controller: _customCount,
                    focusNode: _countFocus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: sheetText(17, weight: FontWeight.w800),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                    decoration: _box(context, problem: widget.countError != null),
                    onSubmitted: (_) => FormPage.reveal(context),
                    onChanged: (text) => _v.count = int.tryParse(text) ?? 0,
                  ),
                ),
              ),
              Expanded(
                child: Text('Type any number that fits. The answer sheet prints with exactly that many rows.',
                    style: sheetText(13, color: p.muted)),
              ),
            ]),
          ),
        if (_noFit case (final n, _)) _whyNot(p, n),
        if (widget.countError != null) FieldProblem(widget.countError!),
        if (widget.countNote != null) _printNote(p),
      ]);

  /// Why a greyed count of [n] can't be picked: information, not a problem.
  String _whyNotText(int n) =>
      "$n won't fit: ${sectionLabel(_v.sections.single)} fits up to ${_v.capacity(1)} on ${paperName(_v.base)}. Pick fewer choices or a custom number.";

  Widget _whyNot(Palette p, int n) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
            BoardIcons.info(size: 18, color: p.muted, stroke: 2),
            Expanded(
              child: Text(_whyNotText(n), style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
            ),
          ]),
        ),
      );

  Widget _passMark(Palette p) {
    final percent = _v.passPercent, total = totalQuestions(_v.sections);
    final right = total < 1 ? '' : '${toPass(total, percent)} of $total to pass';
    // 40 high and 48 to tap: the padded tap target adds the rest.
    ButtonStyle chip() => ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: WidgetStatePropertyAll(sheetText(14, weight: FontWeight.w700)),
        );
    Widget pill(String label, bool on, VoidCallback pick, {int flex = 10, String? say}) => Expanded(
          flex: flex,
          child: Semantics(
            label: say,
            child: on
                ? FilledButton(style: chip(), onPressed: () {}, child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)))
                : OutlinedButton(style: chip(), onPressed: pick, child: FittedBox(fit: BoxFit.scaleDown, child: Text(label))),
          ),
        );
    final bad = _v.passError ? _badPass : null;
    return Column(key: _v._passKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FieldLabel('Pass mark', problem: bad),
      Row(spacing: 6, children: [
        for (final c in _passPresets)
          pill('$c%', !_passCustom && c == percent, () {
            _passCustom = false;
            _v.change(() {
              _v.passError = false;
              _v.passPercent = c;
            });
          }),
        pill('Custom', _passCustom, () {
          _passText.text = '$percent';
          setState(() => _passCustom = true);
        }, flex: 13, say: 'Custom pass mark'),
      ]),
      if (!_passCustom)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(right, style: sheetText(13, color: p.muted)))
      else
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(spacing: 10, children: [
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border.all(color: bad == null ? p.ink : p.red, width: 2), borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                // Drawn 44 high; the field itself is 48 so it can be tapped.
                SizedBox(
                  width: 48,
                  height: 40,
                  child: OverflowBox(
                    minHeight: 48,
                    maxHeight: 48,
                    child: Semantics(
                      label: ['Custom pass mark, percent', ?bad].join(', '),
                      child: TextField(
                        key: const ValueKey('custom-pass'),
                        controller: _passText,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.right,
                        textAlignVertical: TextAlignVertical.center,
                        expands: true,
                        maxLines: null,
                        style: sheetText(20, weight: FontWeight.w800),
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                        decoration: const InputDecoration.collapsed(hintText: null).copyWith(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onSubmitted: (_) => FormPage.reveal(context),
                        onChanged: (text) {
                          final n = int.tryParse(text);
                          final ok = n != null && n >= 1 && n <= 100;
                          _v.change(() {
                            _v.passError = !ok;
                            if (ok) _v.passPercent = n;
                          });
                        },
                      ),
                    ),
                  ),
                ),
                Text('%', style: sheetText(18, weight: FontWeight.w800)),
              ]),
            ),
            // a value that can't be used has no count: the last good one would read as its own
            // the reason says the range, so the helper steps aside while it shows
            Expanded(child: bad != null ? const SizedBox.shrink() : Text([if (right.isNotEmpty) right, 'Any number from 1 to 100'].join('\n'), style: sheetText(13, color: p.muted).copyWith(height: 1.35))),
            ]),
            if (bad != null) FieldProblem(bad),
          ]),
        ),
    ]);
  }

  Widget _digits(Palette p) {
    final n = _v.digits, locked = widget.digitsLocked;
    return Container(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
      child: Row(spacing: 8, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Student ID digits', style: sheetText(15, weight: FontWeight.w700)),
            Text(locked ? 'Locked: sheets are out there' : 'Columns on the sheet', style: sheetText(12, color: p.muted)),
          ]),
        ),
        StepButton(icon: Icons.remove, label: 'Fewer ID digits', onPressed: locked || n <= 4 ? null : () => _v.digits = n - 1),
        Text('$n', style: sheetText(17, weight: FontWeight.w800)),
        StepButton(icon: Icons.add, label: 'More ID digits', onPressed: locked || n >= maxIdDigits ? null : () => _v.digits = n + 1),
      ]),
    );
  }

  Widget _choices(Palette p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const FieldLabel('Choices'),
        PillChoice<int>(
          options: const [(_trueFalse, 'T / F'), (3, 'A to C'), (4, 'A to D'), (5, 'A to E')],
          current: _v.choices,
          onPick: (c) => _v.choices = c,
        ),
        if (widget.countNote != null) _printNote(p),
      ]);


  /// Who the quiz is for, its pass mark and how the key goes in, on one card; Change › opens the rest.
  Widget _summaryCard(Palette p) {
    final names = [for (final c in widget.classes) if (_v.classIds.contains(c.id) || c.locked) c.name];
    final who = names.isEmpty ? 'No class yet' : names.length > 2 ? '${names.length} classes' : names.join(', ');
    final ids = idProblem(_v, widget.classes, locked: widget.keepsPrint);
    // closed, a problem in the sheet is never silent (as under the old closed boxes); open, the sheet says it
    final problem = _sheetOpen ? null : ids?.text ?? _sheetProblem;
    return Column(key: _v.settingsKey, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
      Material(
        color: p.soft,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: BorderSide(color: problem == null ? Colors.transparent : p.red)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _openSettings,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
                  Text('$who · Pass ${_v.passPercent}%', style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                  if (widget.keyMethod != null) Text('Answer key: ${widget.keySummary}', style: sheetText(13, color: p.muted)),
                ]),
              ),
              TextButton(onPressed: _openSettings, child: const Text('Change ›')),
            ]),
          ),
        ),
      ),
      if (problem != null) FieldProblem(problem),
    ]);
  }

  /// Everything the card summarises, and the rest of the quiz's settings, in one sheet.
  Future<void> _openSettings() async {
    if (_sheetOpen) return;
    setState(() => _sheetOpen = true);
    final p = context.palette;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: 0.92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
            child: Row(children: [
              Expanded(child: Text('Quiz settings', style: sheetText(18, weight: FontWeight.w800, color: p.ink))),
              FilledButton(onPressed: () => Navigator.pop(sheet), child: const Text('Done')),
            ]),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([_v, _sheetTick]),
              builder: (context, _) => ListView(
                padding: EdgeInsets.fromLTRB(0, 4, 0, 24 + MediaQuery.viewInsetsOf(context).bottom),
                children: [for (final w in _settingsFields(p)) _gap(w)],
              ),
            ),
          ),
        ]),
      ),
    );
    if (mounted) setState(() => _sheetOpen = false);
  }

  List<Widget> _settingsFields(Palette p) => [
        KeyedSubtree(key: _v._classesKey, child: _classes(p)),
        ?_underClasses(p),
        _passMark(p),
        if (widget.keyMethod != null)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const FieldLabel('Answer key'), widget.keyMethod!]),
        _digits(p),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const FieldLabel('Date'), _date(context)]),
        ),
        _perPage(p),
        if (_v.simple)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              const Expanded(child: FieldLabel('Points each')),
              PointsStepper(points: _v.points, onChanged: (x) => _v.points = x),
            ]),
          ),
        Container(
          key: _v._noteKey,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FieldLabel('Instructions', problem: _v.noteError),
            TextField(
              key: const ValueKey('quiz-instructions'),
              controller: _v.instructions,
              textCapitalization: TextCapitalization.sentences,
              style: sheetText(15),
              decoration: _box(context, problem: _v.noteError != null),
              minLines: 3,
              maxLines: 3,
              // one paragraph: a line break would grow the note down onto the bubbles; 160 is what the panel has room for
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')), _NoteLimit(_v.noteLimit)],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: ListenableBuilder(
                listenable: _v.instructions,
                builder: (context, _) {
                  final length = _v.instructions.text.characters.length;
                  final over = length > _v.noteLimit;
                  return Row(spacing: 8, children: [
                    Expanded(child: Text('Prints on every sheet', style: sheetText(12, color: p.muted))),
                    Text('$length / ${_v.noteLimit}', style: sheetText(12, weight: over ? FontWeight.w800 : FontWeight.w400, color: over ? p.red : p.muted)),
                  ]);
                },
              ),
            ),
            if (_v.noteError != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: FieldProblem(_v.noteError!)),
          ]),
        ),
        if (widget.moreExtra != null) widget.moreExtra!,
        if (_v.simple) _mixRow(p),
      ];

  Widget _classes(Palette p) {
    final rows = [
      for (final c in widget.classes)
        if (_showAllClasses || c.shownFirst || _v.classIds.contains(c.id) || c.locked) c
    ];
    final hidden = rows.length < widget.classes.length;
    final more = hidden && !widget.editing
        ? 'Show all ${widget.classes.length} classes'
        : widget.classes.isEmpty
            ? 'Add a class'
            : 'Add another class';
    final chosen = [for (final c in widget.classes) if (_v.classIds.contains(c.id) || c.locked) c.name];
    final ids = idProblem(_v, widget.classes, locked: widget.keepsPrint);
    return _collapsible(
      problem: ids != null && ids.blocks ? ids.text : null,
      p,
      'Classes',
      _classesOpen ? '${chosen.length} selected' : (chosen.isEmpty ? 'None chosen yet' : chosen.join(', ')),
      _classesOpen,
      () => setState(() => _classesOpen = !_classesOpen),
      [
        for (final c in rows)
          ClassChoiceRow(c, key: ValueKey('class-${c.id}'), ticked: _v.classIds.contains(c.id) || c.locked, onTap: c.locked ? null : () => _toggle(c)),
        InkWell(
          onTap: hidden
              ? () => setState(() => _showAllClasses = true)
              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => widget.classes.isEmpty ? const NewClassScreen() : const ClassListsScreen())),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
            child: Row(children: [
              Expanded(child: Text(more, style: sheetText(14, weight: FontWeight.w700))),
              (hidden && !widget.editing ? BoardIcons.chevronDown : BoardIcons.chevronRight)(size: 17, color: p.muted),
            ]),
          ),
        ),
      ],
    );
  }

  void _toggle(ClassChoice c) {
    _v.change(() {
      _v.raisedNote = null;
      if (!_v.classIds.remove(c.id)) _v.classIds.add(c.id);
    });
    if (_v.classIds.contains(c.id) && !widget.digitsLocked) _v.raiseDigits([c]);
  }

  /// Under the Classes box: IDs the sheet can't hold, or that the digits were raised, or that no class is ticked.
  Widget? _underClasses(Palette p) {
    if (idProblem(_v, widget.classes, locked: widget.keepsPrint) case final problem?) {
      return _gap(
        top: 0,
        FieldProblem(
          problem.text,
          action: problem.use == null ? null : UseDigitsButton(problem.use!, onPressed: () => _v.digits = problem.use!),
        ),
      );
    }
    if (_v.raisedNote case final note?) return _gap(top: 8, Text(note, style: sheetText(13, color: p.muted).copyWith(height: 1.4)));
    if (widget.editing || widget.classes.any((c) => _v.classIds.contains(c.id))) return null;
    return _gap(_noClass(p));
  }

  /// A note, not an error: a quiz can be printed before the class exists.
  Widget _noClass(Palette p) {
    final none = widget.classes.isEmpty;
    return Container(
      padding: EdgeInsets.fromLTRB(14, 12, 14, none ? 2 : 12),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: BoardIcons.info(size: 18, color: p.ink, stroke: 2.2)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("Sheets can't be matched to students until you ${none ? 'add' : 'tick'} a class.", style: sheetText(14).copyWith(height: 1.45)),
            if (none)
              Transform.translate(
                offset: const Offset(-12, 0),
                child: TextButton(
                  key: const ValueKey('no-class-add'),
                  style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      foregroundColor: p.ink,
                      textStyle: sheetText(14, weight: FontWeight.w700)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewClassScreen())),
                  child: const Text('Add a class', style: TextStyle(decoration: TextDecoration.underline)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _date(BuildContext context) {
    final d = _v.date;
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(side: BorderSide(color: context.palette.outline), borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _pickDate,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48), // the board draws 46; tap targets stay 48; a date that wraps at large text grows the field
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          alignment: Alignment.centerLeft,
          child: Text(d == null ? 'No date' : '${dayLabel(d)}, ${d.year}', style: sheetText(16)),
        ),
      ),
    );
  }
}

/// Stops a note at [limit]. One already over it (old data, or more per page) is never cut: the teacher shortens it.
class _NoteLimit extends LengthLimitingTextInputFormatter {
  _NoteLimit(int super.limit);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final was = oldValue.text.characters.length;
    if (was <= maxLength!) return super.formatEditUpdate(oldValue, newValue);
    return newValue.text.characters.length < was ? newValue : oldValue;
  }
}

/// One pill holding a few choices, the chosen one in ink.
class PillChoice<T> extends StatelessWidget {
  const PillChoice({super.key, required this.options, required this.current, required this.onPick, this.disabled = const {}, this.onDisabled, this.whyNot, this.icons = const {}, this.size = 15});

  final List<(T, String)> options;

  /// An icon before a choice's label.
  final Map<T, IconData> icons;
  final T current;
  final ValueChanged<T> onPick;

  /// The labels' type size: 15, and 14 where "True / False" must fit.
  final double size;

  /// Greyed, and not tappable unless [onDisabled] has something to say. One already chosen still looks chosen.
  final Set<T> disabled;

  /// A tap on a greyed choice: it picks nothing.
  final ValueChanged<T>? onDisabled;

  /// Why a greyed choice is greyed, read out with it: a screen reader may not offer a tap on a disabled one.
  final String Function(T)? whyNot;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: ShapeDecoration(color: p.soft, shape: const StadiumBorder()),
      child: Row(children: [
        for (final (value, label) in options)
          Expanded(
            child: Semantics(
              inMutuallyExclusiveGroup: true,
              checked: value == current,
              button: true,
              enabled: !disabled.contains(value),
              hint: disabled.contains(value) ? whyNot?.call(value) : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: !disabled.contains(value) ? () => onPick(value) : onDisabled == null ? null : () => onDisabled!(value),
                // The pill is at least 44 high; its padding makes the tap target 52.
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    decoration: value == current ? ShapeDecoration(color: p.ink, shape: const StadiumBorder()) : null,
                    child: () {
                      final text = Text(label,
                          textAlign: TextAlign.center,
                          style: sheetText(size, weight: FontWeight.w700, color: value == current ? p.paper : disabled.contains(value) ? p.faint : p.ink)
                              .copyWith(height: 1.1));
                      // Several words wrap under large text; one word has nowhere to wrap, so it shrinks to fit.
                      final icon = icons[value];
                      final content = icon == null
                          ? text
                          : Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                              Icon(icon, size: 18, color: text.style!.color),
                              Flexible(child: text),
                            ]);
                      return label.contains(' ') ? content : FittedBox(fit: BoxFit.scaleDown, child: content);
                    }(),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

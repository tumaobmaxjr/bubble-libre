import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import 'import_guide_screen.dart';
import '../data/class_dashboard.dart' show byLastName;
import '../data/quiz_data.dart' show plural;
import '../data/report.dart';
import '../theme.dart';
import '../widgets/search_field.dart';
import '../widgets/class_dot.dart';
import '../widgets/delete_class_sheet.dart';
import '../widgets/edit_student_sheet.dart';
import '../widgets/page.dart';
import 'class_dashboard/students_tab.dart' show numWidth;
import '../widgets/quiz_form.dart';
import 'class_list_screen.dart';
import '../widgets/board_icons.dart';

/// A new class's name, colour and students; with [editing], that class's name and colour.
class NewClassScreen extends ConsumerStatefulWidget {
  const NewClassScreen({super.key, this.editing, this.classCount = 0, this.addStudent = false});

  final ClassList? editing;

  /// Open with Add student showing: where a new class goes after Type names.
  final bool addStudent;

  /// How many classes there are: each new one starts on the next colour, so they differ unless the teacher chooses.
  final int classCount;

  @override
  ConsumerState<NewClassScreen> createState() => _NewClassScreenState();
}

class _NewClassScreenState extends ConsumerState<NewClassScreen> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _hex = TextEditingController(text: _start);
  late var _shown = _start; // the last good colour, kept while the hex is being typed
  late var _hue = HSVColor.fromColor(hexColor(_start)).hue;
  var _busy = false; // a second tap must not make a second class
  var _revealed = false; // save was tapped with something wrong
  final _nameKey = GlobalKey(), _colourKey = GlobalKey();
  var _query = '';
  final _hexFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.addStudent && widget.editing != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showPaperSheet(context, (_) => AddStudentSheet(classListId: widget.editing!.id));
      });
    }
  }

  String get _start {
    final c = widget.editing;
    return c != null ? classHex(c) : classPalette.values.elementAt(widget.classCount % classPalette.length);
  }

  /// The typed colour in the form it is saved, or null if it is not one.
  String? get _typed {
    final text = _hex.text.trim().toUpperCase();
    final hex = text.startsWith('#') ? text : '#$text';
    return isClassColor(hex) ? hex : null;
  }

  /// A context inside the FormPage, for [FormPage.reveal]: the Name section is always built.
  BuildContext get _formContext => _nameKey.currentContext!;

  @override
  void dispose() {
    _name.dispose();
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _pick(String hex) => setState(() {
        _hex.text = _shown = hex;
        _hue = HSVColor.fromColor(hexColor(hex)).hue;
      });

  void _typedHex(String _) => setState(() {
        final hex = _typed;
        if (hex == null) return;
        _shown = hex;
        _hue = HSVColor.fromColor(hexColor(hex)).hue;
      });

  // The saturation and brightness of the canvas's Teal, so every hue stays readable on paper.
  void _slide(double hue) => setState(() {
        _hue = hue;
        final rgb = HSVColor.fromAHSV(1, hue, .78, .56).toColor().toARGB32() & 0xFFFFFF;
        _hex.text = _shown = '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
      });

  /// Runs once at a time. Stays on the form if the write fails, with nothing half written.
  Future<void> _write(Future<void> Function(AppDb db, String name, String color) action) async {
    if (_busy) return;
    _busy = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(ref.read(dbProvider), _name.text.trim(), _typed!);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
    } finally {
      _busy = false;
    }
  }

  Future<void> _save() => _write((db, name, color) async {
        if (widget.editing case final c?) {
          await db.renameClassList(c.id, name, color: color);
        } else {
          await db.addClassList(name, color: color);
        }
        if (mounted) Navigator.pop(context);
      });

  void _openClass(int id) => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: id)));

  // The class is made, then its Edit class opens with Add student showing: the dashboard has no way to add students.
  Future<void> _typeNames() => _write((db, name, color) async {
        final list = await db.getClassList(await db.addClassList(name, color: color));
        if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => NewClassScreen(editing: list, addStudent: true)));
      });

  Future<void> _importExcel() => _write((db, name, color) async {
        // The class is made only once the teacher has confirmed students on the check screen.
        final others = await otherClassIds(db);
        if (!mounted) return;
        final list = await importExcel(context, otherClasses: others);
        if (list == null || !mounted) return;
        final id = await db.addClassList(name, color: color);
        if (!mounted) return;
        await importStudents(context, db, id, const [], list);
        if (mounted) _openClass(id);
      });

  /// A field's label: 14/700 muted, with an optional icon; red with the error glyph on a [problem].
  Widget _label(String text, {BoardIcon? icon, double bottom = 6, bool problem = false}) {
    final color = problem ? context.palette.red : context.palette.muted;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Row(spacing: 6, children: [
        if (problem) Icon(Icons.error_outline, size: 16, color: color) else if (icon != null) icon(size: 16, color: color),
        Expanded(child: Text(text, style: sheetText(14, weight: FontWeight.w700, color: color))),
      ]),
    );
  }

  /// Editing: the class's students, each with Edit and Remove. These write at once; Save changes is for the name and colour.
  Widget _students(ClassList list) => Live(
        load: (db) => classReports(db, list.id),
        builder: (context, List<StudentReport> reports) {
          final p = context.palette;
          final ordered = byLastName(reports), numbers = {for (final (i, r) in ordered.indexed) r.student.id: i + 1};
          final shown = [for (final r in ordered) if (matchesStudent(r.student, _query)) r];
          final head = sheetText(12, weight: FontWeight.w700, color: p.muted);
          // The board's 400, less on a short phone or with the keyboard up, so the page still has room to scroll around the list.
          final view = View.of(context); // the Scaffold has taken the keyboard out of MediaQuery's insets
          final listHeight = (MediaQuery.sizeOf(context).height - view.viewInsets.bottom / view.devicePixelRatio - 240).clamp(200.0, 400.0);
          final scrolls = shown.length * 49 > listHeight;
          return Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _label('Students · ${reports.length} · by last name', bottom: 4),
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Row(spacing: 10, children: [
                  _studentButton(BoardIcons.plus, 'Add student', () => showPaperSheet(context, (_) => AddStudentSheet(classListId: list.id)), height: 48),
                  _studentButton(BoardIcons.export, 'Import Excel',
                      () => importIntoClass(this.context, ref.read(dbProvider), list.id, [for (final r in reports) r.student]), height: 48),
                ]),
              ),
              SearchField(key: const ValueKey('student-search'), hint: 'Name or ID', label: 'Find a student by name or ID', height: 40, onChanged: (v) => setState(() => _query = v)),
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.ink))),
                child: ExcludeSemantics(
                  child: Row(spacing: 8, children: [
                    SizedBox(width: numWidth(context) - 2, child: Text('No.', textAlign: TextAlign.right, style: head)),
                    Expanded(child: Text('Student', style: head)),
                    SizedBox(width: 96, child: Text('Edit · Remove', textAlign: TextAlign.right, style: head)),
                  ]),
                ),
              ),
              // The list scrolls inside its own 400 box, as the board draws it; the page scrolls around it.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: listHeight),
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
                  child: Semantics(
                    label: 'Students in this class, numbered',
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final r = shown[i];
                        return Container(
                          decoration: BoxDecoration(border: Border(top: i == 0 ? BorderSide.none : BorderSide(color: p.hairline))),
                          child: Row(spacing: 8, children: [
                            SizedBox(
                              width: numWidth(context) - 2,
                              child: Text('${numbers[r.student.id]}', textAlign: TextAlign.right, style: sheetText(12, weight: FontWeight.w700, color: p.muted, tabular: true)),
                            ),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(lastFirst(r.student.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                                Text(r.student.studentId, style: sheetText(12, color: p.muted, tabular: true)),
                              ]),
                            ),
                            IconButton(
                              tooltip: 'Edit ${lastFirst(r.student.name)}',
                              icon: BoardIcons.pencil(size: 18),
                              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                              onPressed: () => showPaperSheet(context, (_) => EditStudentSheet(r.student)),
                            ),
                            IconButton(
                              tooltip: 'Remove ${lastFirst(r.student.name)}',
                              icon: BoardIcons.close(size: 18, color: p.muted),
                              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                              onPressed: () => showPaperSheet(context, (_) => RemoveStudentSheet(r)),
                            ),
                          ]),
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (shown.isEmpty) Padding(padding: const EdgeInsets.only(top: 24), child: Text(reports.isEmpty ? 'No students yet.' : 'No student matches.', style: sheetText(15, color: p.muted))),
              if (scrolls)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${plural(reports.length, 'student')} · scroll to see all', style: sheetText(12, color: p.muted)),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Removing a student keeps their past scores in reports.', style: sheetText(12, color: p.muted).copyWith(height: 1.4)),
              ),
              Padding(padding: const EdgeInsets.only(top: 26), child: DangerButton('Delete this class', icon: BoardIcons.trash, onPressed: () => showDeleteClassSheet(context, list.id))),
            ]),
          );
        },
      );

  Widget _section(String label, Widget child, {Key? key, double top = 22, BoardIcon? icon, double bottom = 8, bool problem = false, Widget? after}) => Padding(
        key: key,
        padding: EdgeInsets.fromLTRB(gutter, top, gutter, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_label(label, icon: icon, bottom: bottom, problem: problem), child, ?after]),
      );

  /// Paper or ink, whichever stands out more on the swatch: a paper tick on Cyan would be 2.97:1.
  static Color _tick(Color swatch) {
    const paper = Color(0xFFFBFBF8), ink = Color(0xFF1B1E21);
    final l = swatch.computeLuminance();
    return (paper.computeLuminance() + .05) / (l + .05) >= 3 ? paper : ink; // the board's paper tick, unless it would fall under 3:1
  }

  Widget _swatches(Palette p) {
    Widget swatch(MapEntry<String, String> e) {
      final chosen = _typed == e.value;
      return Expanded(
        child: Semantics(
          label: e.key,
          button: true,
          inMutuallyExclusiveGroup: true,
          checked: chosen,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _pick(e.value),
            child: Padding(
              padding: const EdgeInsets.all(7), // with the 40 circle, the 54 pitch the board draws
              child: Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: hexColor(e.value),
                    shape: BoxShape.circle,
                    boxShadow: chosen
                        ? [BoxShadow(color: p.ink, spreadRadius: 5), BoxShadow(color: p.paper, spreadRadius: 3)]
                        : null,
                  ),
                  child: chosen ? BoardIcons.check(size: 20, color: _tick(hexColor(e.value)), stroke: 2.6) : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final all = classPalette.entries.toList();
    return Column(children: [
      Row(children: [for (final e in all.take(5)) swatch(e)]),
      Row(children: [for (final e in all.skip(5)) swatch(e)]),
    ]);
  }

  Widget _custom(Palette p) => Container(
        margin: const EdgeInsets.only(top: 18),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
          Row(spacing: 8, children: [
            Expanded(child: Text('Custom', style: sheetText(15, weight: FontWeight.w700))),
            ClassDot(ClassList(id: 0, name: '', color: _shown), size: 18),
            // drawn 92 by 36; the field itself is 48 high so the tap target is
            SizedBox(
              width: 92,
              height: 48,
              child: ListenableBuilder(
                listenable: _hexFocus,
                builder: (context, _) => Stack(alignment: Alignment.center, children: [
                  Container(
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _typed == null ? p.red : _hexFocus.hasFocus ? p.ink : p.muted, width: _hexFocus.hasFocus ? 2 : 1),
                    ),
                  ),
                  Semantics(
                    label: _typed == null ? 'Hex colour, $_badColour' : 'Hex colour',
                    child: TextField(
                      key: const ValueKey('class-hex'),
                      controller: _hex,
                      focusNode: _hexFocus,
                      style: sheetText(15),
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')), LengthLimitingTextInputFormatter(7)],
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                      ),
                      onChanged: _typedHex,
                      onSubmitted: (_) => FormPage.reveal(_formContext),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
          SizedBox(
            height: 48,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                height: 14,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: const LinearGradient(colors: _hueStops),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 14,
                  padding: EdgeInsets.zero,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  overlayColor: p.ink.withValues(alpha: .1),
                  thumbShape: _RingThumb(fill: p.paper, ring: p.ink),
                  trackShape: const RectangularSliderTrackShape(),
                ),
                child: Semantics(
                  label: 'Hue',
                  child: Slider(min: 0, max: 360, value: _hue, onChanged: _slide),
                ),
              ),
            ]),
          ),
        ]),
      );

  Widget _studentButton(BoardIcon icon, String label, VoidCallback? onPressed, {double height = 52}) => Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            textStyle: sheetText(15, weight: FontWeight.w700),
            minimumSize: Size(48, height),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: icon(size: 18),
          label: Text(label, textAlign: TextAlign.center),
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final editing = widget.editing != null;
    final noName = _revealed && _name.text.trim().isEmpty;
    const nameBox = InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 15));
    return FormPage(
      closeLabel: editing ? 'Close' : 'Close without saving',
      note: editing ? 'Name and colour change when you save' : null, // student edits are saved at once
      title: editing ? 'Edit class' : 'New class',
      summary: _typed == null ? const FormError(_badColour) : null,
      primary: editing ? 'Save changes' : 'Create class',
      primaryIcon: Icons.check_rounded,
      onPrimary: _save,
      problems: [
        if (_name.text.trim().isEmpty) (field: 'Name', key: _nameKey),
        if (_typed == null) (field: 'Colour', key: _colourKey),
      ],
      revealed: _revealed,
      onReveal: () => setState(() => _revealed = true),
      children: [
        _section(
          'Name',
          key: _nameKey,
          problem: noName,
          top: 20,
          Semantics(
            label: noName ? 'Name, $_noName' : 'Name',
            child: TextField(
              key: const ValueKey('class-name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              style: sheetText(17),
              decoration: noName ? withProblem(nameBox, p) : nameBox,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => FormPage.reveal(_formContext), // the footer hides under the keyboard
            ),
          ),
          after: noName ? const FieldProblem(_noName) : null,
        ),
        _section('Colour', key: _colourKey, problem: _typed == null, icon: BoardIcons.palette, bottom: 12,
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_swatches(p), _custom(p), if (_typed == null) const FieldProblem(_badColour)])),
        _section(
          'Preview',
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
            child: Row(spacing: 12, children: [
              ClassDot(ClassList(id: 0, name: '', color: _shown), size: 12),
              Expanded(child: Text(_name.text.trim(), style: sheetText(17, weight: FontWeight.w700))),
            ]),
          ),
        ),
        if (widget.editing case final c?)
          _students(c)
        else
          _section(
            'Students',
            Row(spacing: 10, children: [
              // they make the class too, so they show what is wrong as Create does
              _studentButton(BoardIcons.export, 'Import Excel', () => FormPage.reveal(_formContext) ? null : _importExcel()),
              _studentButton(BoardIcons.pencil, 'Type names', () => FormPage.reveal(_formContext) ? null : _typeNames()),
            ]),
          ),
      ],
    );
  }
}

const _badColour = 'Type a colour like #1F8F8F.', _noName = 'Give the class a name.';

/// The hue slider's thumb: 26 across, paper inside a 3 ink ring.
class _RingThumb extends SliderComponentShape {
  const _RingThumb({required this.fill, required this.ring});
  final Color fill, ring;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size.square(26);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    context.canvas
      ..drawCircle(center, 13, Paint()..color = ring)
      ..drawCircle(center, 10, Paint()..color = fill);
  }
}

/// The hue slider's track, as the board draws it.
const _hueStops = [
  Color(0xFFD23C3C), Color(0xFFD2A03C), Color(0xFF7AB43C), Color(0xFF3CB48C),
  Color(0xFF3C8CD2), Color(0xFF7A3CD2), Color(0xFFD23C96), Color(0xFFD23C3C),
];

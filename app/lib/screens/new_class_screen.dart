import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/import_csv.dart';
import '../data/report.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/delete_class_sheet.dart';
import '../widgets/edit_student_sheet.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/quiz_form.dart';
import 'class_list_screen.dart';

/// A new class's name, colour and students; with [editing], that class's name and colour.
class NewClassScreen extends ConsumerStatefulWidget {
  const NewClassScreen({super.key, this.editing, this.classCount = 0});

  final ClassList? editing;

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
  var _query = '';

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

  bool get _ready => _name.text.trim().isNotEmpty && _typed != null;

  @override
  void dispose() {
    _name.dispose();
    _hex.dispose();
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

  Future<void> _typeNames() => _write((db, name, color) async {
        final id = await db.addClassList(name, color: color);
        if (mounted) _openClass(id);
      });

  Future<void> _importCsv() => _write((db, name, color) async {
        final text = await ref.read(pickCsvProvider)();
        if (text == null || !mounted) return;
        // A file with no students must leave nothing behind: read it before making the class.
        final (:students, :problems) = parseClassListCsv(text);
        if (students.isEmpty) return showImportResult(context, problems: problems);
        final id = await db.addClassList(name, color: color);
        if (!mounted) return;
        await importStudents(context, db, id, const [], text);
        if (mounted) _openClass(id);
      });

  /// Editing: the class's students, each with Edit and Remove. These write at once; Save changes is for the name and colour.
  Widget _students(ClassList list) => Live(
        load: (db) => classReports(db, list.id),
        builder: (context, List<StudentReport> reports) {
          final p = context.palette;
          final shown = [for (final r in reports) if (matchesStudent(r.student, _query)) r];
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
              FieldLabel('Students · ${reports.length}'),
              TextField(
                key: const ValueKey('student-search'),
                onChanged: (v) => setState(() => _query = v),
                style: sheetText(16, color: p.ink),
                decoration: InputDecoration(
                  hintText: 'Find a student by name or ID',
                  prefixIcon: Icon(Icons.search, size: 20, color: p.muted),
                  constraints: const BoxConstraints(minHeight: 48),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.outline)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.ink)),
                ),
              ),
              RuledList(rows: [
                for (final r in shown)
                  RuledRow(
                    title: Text(r.student.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                    subtitle: Text(r.student.studentId),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Edit ${r.student.name}',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => showPaperSheet(context, (_) => EditStudentSheet(r.student)),
                      ),
                      IconButton(
                        tooltip: 'Remove ${r.student.name}',
                        icon: Icon(Icons.person_remove_outlined, color: p.red),
                        onPressed: () => showPaperSheet(context, (_) => RemoveStudentSheet(r)),
                      ),
                    ]),
                  ),
              ]),
              if (shown.isEmpty) const EmptyNote('No student matches.'),
              Row(spacing: 10, children: [
                _studentButton(
                  Icons.add,
                  'Add student',
                  () => showDialog<void>(
                    context: context,
                    builder: (_) => AddStudentDialog(classListId: list.id, taken: {for (final r in reports) studentIdKey(r.student.studentId)}),
                  ),
                ),
                _studentButton(Icons.upload_outlined, 'Import CSV', () async {
                  final text = await ref.read(pickCsvProvider)();
                  if (text == null || !mounted) return;
                  await importStudents(this.context, ref.read(dbProvider), list.id, [for (final r in reports) r.student], text);
                }),
              ]),
              Text('Removing a student keeps their past scores in reports.', style: sheetText(13, color: p.muted)),
              DangerButton('Delete this class', onPressed: () => showDeleteClassSheet(context, list.id)),
            ]),
          );
        },
      );

  Widget _section(String label, Widget child, {double top = 22}) => Padding(
        padding: EdgeInsets.fromLTRB(18, top, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [FieldLabel(label), child]),
      );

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
              padding: const EdgeInsets.all(6), // with the 40 circle, the 52 tap target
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
                  child: chosen ? const Icon(Icons.check_rounded, size: 20, color: Colors.white) : null,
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
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
          Row(spacing: 8, children: [
            Expanded(child: Text('Custom', style: sheetText(15, weight: FontWeight.w700))),
            ClassDot(ClassList(id: 0, name: '', color: _shown), size: 18),
            SizedBox(
              width: 112,
              child: Semantics(
                label: 'Hex colour',
                child: TextField(
                  key: const ValueKey('class-hex'),
                  controller: _hex,
                  style: sheetText(15),
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')), LengthLimitingTextInputFormatter(7)],
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.outline)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.ink, width: 2)),
                  ),
                  onChanged: _typedHex,
                ),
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
                  gradient: LinearGradient(colors: [for (var h = 0.0; h <= 360; h += 60) HSVColor.fromAHSV(1, h, .78, .78).toColor()]),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 14,
                  padding: EdgeInsets.zero,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  thumbColor: p.ink,
                  overlayColor: p.ink.withValues(alpha: .1),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13),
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

  Widget _studentButton(IconData icon, String label, VoidCallback? onPressed) => Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 52),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: Icon(icon, size: 18),
          label: Text(label, textAlign: TextAlign.center),
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final editing = widget.editing != null;
    return FormPage(
      closeLabel: editing ? 'Close' : 'Close without saving',
      note: editing ? 'Name and colour change when you save' : null, // student edits are saved at once
      title: editing ? 'Edit class' : 'New class',
      summary: _typed == null ? const FormError('Type a colour like #1F8F8F.') : null,
      primary: editing ? 'Save changes' : 'Create class',
      primaryIcon: Icons.check_rounded,
      onPrimary: _ready ? _save : null,
      children: [
        _section(
          'Name',
          top: 20,
          Semantics(
            label: 'Name',
            child: TextField(
              key: const ValueKey('class-name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              style: sheetText(17),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.outline)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.ink, width: 2)),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        _section('Colour', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_swatches(p), _custom(p)])),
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
              _studentButton(Icons.upload_outlined, 'Import CSV', _ready ? _importCsv : null),
              _studentButton(Icons.edit_outlined, 'Type names', _ready ? _typeNames : null),
            ]),
          ),
      ],
    );
  }
}

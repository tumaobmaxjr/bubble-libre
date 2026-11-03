import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../theme.dart';
import '../widgets/camera_pane.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/tally.dart';
import 'check_screen.dart';
import 'class_lists_screen.dart';

/// Asks whether a second sheet for the same student replaces the first. Null (dismissed) keeps it.
Future<bool?> askReplace(BuildContext context, String name) => showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$name is already scanned'),
        content: const Text('Replace or keep the first?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep the first')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
        ],
      ),
    );

/// Exam day: pick the class, then scan the stack one sheet at a time.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, required this.quizId, this.classListId});

  final int quizId;
  final int? classListId;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  late int? _classListId = widget.classListId;
  Future<CaptureSource>? _source;
  var _busy = false;
  String? _banner;

  @override
  void dispose() {
    _source?.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  /// Reads the sheets the camera captures by itself, one after another.
  void _autoScan(CaptureSource source) =>
      autoScan(source, active: () => mounted, busy: () => _busy, scan: _scan);

  /// Reads [photo] and saves the sheet; false, with the reason on the banner, if it was refused.
  Future<bool> _scan(Future<Uint8List> photo) async {
    setState(() {
      _busy = true;
      _banner = null;
    });
    try {
      final db = ref.read(dbProvider);
      final quiz = (await db.getQuiz(widget.quizId))!;
      final outcome = await ref.read(engineProvider).scan(await photo, templateOf(quiz));
      await _save(db, outcome);
      return true;
    } on ScanFailure catch (e) {
      _banner = e.message;
    } catch (_) {
      _banner = 'Could not read this photo. Retake it with the whole sheet in view.'; // never raw exception text
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _scan(_source!.then((s) => s.takeNow()))) (await _source!).rearm();
  }

  /// Matches the sheet to the class list by Student ID and saves it; nothing else is kept of the photo.
  Future<void> _save(AppDb db, ScanOutcome o) async {
    final classId = _classListId!;
    final sid = o.responses['student_id'];
    final idUnclear = o.flags.any((f) => f.questionId == 'student_id');
    final readId = idUnclear || sid is! String || sid.isEmpty ? null : sid;
    final student = readId == null ? null : (await db.studentsIn(classId)).where((s) => s.studentId == readId).firstOrNull;
    // the same sheet again: same student, or (not on the list) the same clearly read ID
    bool same(SheetRow s) => student != null
        ? s.studentRowId == student.id
        : readId != null && s.studentRowId == null && jsonDecode(s.responsesJson)['student_id'] == readId;
    final earlier = (await db.sheetsFor(widget.quizId)).where((s) => s.classListId == classId && same(s)).toList();
    if (earlier.isNotEmpty && (!mounted || await askReplace(context, student?.name ?? 'ID $readId') != true)) return;
    await db.transaction(() async {
      for (final s in earlier) {
        await db.deleteSheet(s.id);
      }
      await db.addSheet(
        quizId: widget.quizId,
        classListId: classId,
        studentRowId: student?.id,
        responsesJson: jsonEncode(o.responses),
        flagsJson: flagsToJson(o.flags, o.flagCropsPng),
        resolvedJson: '{}',
        nameCrop: o.nameCropPng,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final classId = _classListId;
    if (classId == null) return _pickClass();
    _source ??= ref.read(captureProvider)()..then(_autoScan, onError: (_) {});
    return Scaffold(
      backgroundColor: cameraBlack, // shows round the drawer's top corners
      body: Column(
        children: [
          Expanded(child: CameraPane(source: _source!, onShutter: _shutter, busy: _busy, banner: _banner)),
          Live(
            load: (db) async {
              final quiz = (await db.getQuiz(widget.quizId))!;
              return (await db.studentsIn(classId), await sheetViews(db, quiz, classListId: classId));
            },
            builder: (context, (List<Student>, List<SheetView>) data) => _drawer(context, classId, data.$1, data.$2),
          ),
        ],
      ),
    );
  }

  Widget _drawer(BuildContext context, int classId, List<Student> students, List<SheetView> sheets) {
    final matched = sheets.where((s) => s.student != null).length;
    final toCheck = sheets.fold(0, (n, s) => n + s.toCheck);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .42),
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: context.palette.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Tally(done: matched, total: students.length),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 18, right: 6),
            child: Row(
              children: [
                Expanded(child: Text('$matched of ${students.length} scanned', style: sheetText(13, color: context.palette.muted))),
                if (toCheck > 0)
                  TextButton(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: classId))),
                    child: const Text('Check'),
                  ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: RuledList(rows: [
                for (final s in sheets.reversed) // newest first: the sheet just scanned is on top
                  RuledRow(
                    title: Text(s.name),
                    trailing: s.toCheck > 0
                        ? Highlight(child: Text('${s.toCheck} to check'))
                        : s.score == null
                            ? null
                            : Text('${fmtNum(s.score!)}/${fmtNum(s.grade!.maxScore)}',
                                style: sheetText(15, weight: FontWeight.w800)),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickClass() => Live(
        load: (db) => db.allClassLists(),
        builder: (context, List<ClassList> lists) => TitledPage(
          title: 'Scan',
          subtitle: 'Pick a class',
          body: lists.isEmpty
              ? const EmptyNote('Make a class list first, so each sheet is matched to a student.')
              : SingleChildScrollView(
                  child: RuledList(rows: [
                    for (final c in lists) RuledRow(title: Text(c.name), onTap: () => setState(() => _classListId = c.id)),
                  ]),
                ),
          bottom: lists.isEmpty
              ? FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClassListsScreen())),
                  child: const Text('Class lists'),
                )
              : null,
        ),
      );
}

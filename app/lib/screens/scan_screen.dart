import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../feedback.dart';
import '../theme.dart';
import '../widgets/camera_pane.dart';
import '../widgets/charts.dart';
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import 'check_screen.dart';
import 'class_lists_screen.dart';
import 'results_screen.dart';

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
  SheetView? _result; // the latest saved sheet, shown as a card for a moment
  String? _problem; // what is wrong with it, null if it is clean
  var _passPercent = 0; // of the quiz, for the card's percent
  Timer? _cardTimer;
  var _mode = FeedbackMode.both;

  @override
  void initState() {
    super.initState();
    ref.read(scanFeedbackProvider).mode().then((m) {
      if (mounted) setState(() => _mode = m);
    });
  }

  @override
  void dispose() {
    _cardTimer?.cancel();
    _source?.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  /// Reads the sheets the camera captures by itself, one after another.
  void _autoScan(CaptureSource source) =>
      // while the check screen is on top, a captured sheet waits and is read when the teacher comes back
      autoScan(source, active: () => mounted, busy: () => _busy || !(ModalRoute.of(context)?.isCurrent ?? true), scan: _scan);

  /// Reads [photo] and saves the sheet; false, with the reason on the banner, if it was refused.
  Future<bool> _scan(Future<Uint8List> photo) async {
    setState(() {
      _busy = true;
      _banner = null;
    });
    try {
      final db = ref.read(dbProvider);
      final quiz = (await db.getQuiz(widget.quizId))!;
      final outcome = await ref.read(engineProvider).scan(await photo, {quiz.id: templateOf(quiz)});
      final id = await _save(db, outcome);
      if (id != null && mounted) {
        try {
          await _showResult(db, quiz, id);
        } catch (_) {} // the sheet is saved: a failed card must not look like a refused photo
      }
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

  /// Shows the card for sheet [id] (clean ~1.5 s, needs a check ~3 s) and signals; a newer result replaces it.
  Future<void> _showResult(AppDb db, Quiz quiz, int id) async {
    final sheet = (await sheetViews(db, quiz, classListId: _classListId)).where((v) => v.row.id == id).firstOrNull;
    if (sheet == null || !mounted) return;
    final flag = sheet.openFlags.firstOrNull;
    final problem = flag != null
        ? 'Check Q${templateOf(quiz).question(flag.questionId).label}'
        : sheet.student == null
            ? 'Student ID not on the list'
            : null;
    _cardTimer?.cancel();
    setState(() {
      _result = sheet;
      _problem = problem;
      _passPercent = quiz.passPercent;
    });
    _cardTimer = Timer(Duration(milliseconds: problem == null ? 1500 : 3000), () {
      if (mounted) setState(() => _result = null);
    });
    // not awaited: the "check" signal waits between vibrations and must not hold up the next scan
    ref.read(scanFeedbackProvider).signal(problem == null ? ScanSignal.saved : ScanSignal.needsCheck);
  }

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _scan(_source!.then((s) => s.takeNow()))) (await _source!).rearm();
  }

  /// Matches the sheet to the class list by Student ID and saves it with its evidence photo.
  /// Returns the new sheet's id, or null if the first was kept.
  Future<int?> _save(AppDb db, ScanOutcome o) async {
    final classId = _classListId!;
    final sid = o.responses['student_id'];
    final idUnclear = o.flags.any((f) => f.questionId == 'student_id');
    final readId = idUnclear || sid is! String || sid.isEmpty ? null : sid;
    final student = readId == null ? null : studentWithId(await db.studentsIn(classId), readId);
    // the same sheet again: same student, or (not on the list) the same clearly read ID
    bool same(SheetRow s) => student != null
        ? s.studentRowId == student.id
        : readId != null && s.studentRowId == null && jsonDecode(s.responsesJson)['student_id'] == readId;
    final earlier = (await db.sheetsFor(widget.quizId)).where((s) => s.classListId == classId && same(s)).toList();
    if (earlier.isNotEmpty && (!mounted || await askReplace(context, student?.name ?? 'ID $readId') != true)) return null;
    return db.transaction(() async {
      for (final s in earlier) {
        await db.deleteSheet(s.id);
      }
      return db.addSheet(
        quizId: widget.quizId,
        classListId: classId,
        studentRowId: student?.id,
        responsesJson: jsonEncode(o.responses),
        flagsJson: flagsToJson(o.flags, o.flagCropsPng),
        resolvedJson: '{}',
        nameCrop: o.nameCropPng,
        photo: o.photoWebp,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final classId = _classListId;
    if (classId == null) return _pickClass();
    _source ??= ref.read(captureProvider)()..then(_autoScan, onError: (_) {});
    return Scaffold(
      backgroundColor: cameraBlack,
      body: CameraPane(
        source: _source!,
        onShutter: _shutter,
        busy: _busy,
        banner: _banner,
        leading: IconButton(
          tooltip: 'Stop scanning',
          style: IconButton.styleFrom(fixedSize: const Size(48, 48), backgroundColor: cameraScrim),
          color: Colors.white,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.maybePop(context),
        ),
        top: Live(load: (db) => _progress(db, classId), builder: _counter),
        card: _card(context),
        trailing: Live(load: (db) => _progress(db, classId), builder: _toCheckButton),
      ),
    );
  }

  /// The class, its size and its sheets.
  Future<(ClassList, int, List<SheetView>)> _progress(AppDb db, int classId) async => (
        await db.getClassList(classId),
        (await db.studentsIn(classId)).length,
        await sheetViews(db, (await db.getQuiz(widget.quizId))!, classListId: classId),
      );

  Widget _counter(BuildContext context, (ClassList, int, List<SheetView>) data) {
    final (list, size, sheets) = data;
    final matched = sheets.where((s) => s.student != null).length;
    final text = sheetText(13, weight: FontWeight.w700, color: Colors.white);
    final (icon, tip) = switch (_mode) {
      FeedbackMode.both => (const [Icons.volume_up_outlined, Icons.vibration], 'Sound and vibration'),
      FeedbackMode.sound => (const [Icons.volume_up_outlined], 'Sound only'),
      FeedbackMode.vibrate => (const [Icons.vibration], 'Vibrate only'),
      FeedbackMode.off => (const [Icons.notifications_off_outlined], 'No sound or vibration'),
    };
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Semantics(
            label: '$matched of $size sheets scanned',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: cameraScrim, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
                Row(spacing: 8, children: [
                  ClassDot(list),
                  Expanded(child: Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text)),
                  Text('$matched / $size', style: text),
                ]),
                LinearProgressIndicator(
                  value: size == 0 ? 0 : matched / size,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: context.palette.needsYou,
                  backgroundColor: Colors.white30,
                  stopIndicatorColor: Colors.transparent,
                ),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: '$tip, tap to change',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: cameraScrim),
          color: Colors.white,
          icon: Row(mainAxisSize: MainAxisSize.min, children: [for (final i in icon) Icon(i)]),
          onPressed: () {
            final next = FeedbackMode.values[(_mode.index + 1) % FeedbackMode.values.length];
            setState(() => _mode = next);
            ref.read(scanFeedbackProvider).setMode(next);
          },
        ),
      ],
    );
  }

  /// The yellow pill to the class's Results; nothing while no sheet waits for a check.
  Widget _toCheckButton(BuildContext context, (ClassList, int, List<SheetView>) data) {
    final (list, _, sheets) = data;
    final toCheck = sheets.where((s) => s.toCheck > 0).length;
    if (toCheck == 0) return const SizedBox.shrink();
    final p = context.palette;
    final label = '${plural(toCheck, 'sheet')} to check';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          color: p.needsYou,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ResultsScreen(quizId: widget.quizId, classListId: list.id))),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    Icon(Icons.flag_outlined, size: 20, color: p.onNeedsYou),
                    Text('$toCheck', style: sheetText(18, weight: FontWeight.w800, color: p.onNeedsYou)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The latest result above the thumb; null shows the banner or the hint instead.
  Widget? _card(BuildContext context) {
    final classId = _classListId!;
    final s = _result;
    if (s == null || _banner != null) return null;
    final p = context.palette;
    final problem = _problem;
    final fg = problem == null ? p.ink : p.onNeedsYou;
    final score = s.score == null ? null : '${fmtNum(s.score!)}/${fmtNum(s.grade!.maxScore)}';
    final percent = s.percent;
    final card = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: problem == null ? p.paper : p.needsYou, borderRadius: BorderRadius.circular(18)),
      child: Row(
        spacing: 12,
        children: [
          problem == null
              ? Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle),
                  child: Icon(Icons.check, size: 22, color: p.paper),
                )
              : Icon(Icons.warning_amber_outlined, color: fg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: sheetText(17, weight: FontWeight.w800, color: fg)),
                if (problem != null)
                  Text(problem, style: sheetText(15, color: fg))
                else
                  Text('${s.studentId} · Saved',
                      semanticsLabel: 'ID ${s.studentId}, saved. Show the next sheet', style: sheetText(12, color: p.muted)),
                if (problem != null) Text('Tap to fix now', style: sheetText(15, weight: FontWeight.w700, color: fg)),
              ],
            ),
          ),
          if (problem == null && score != null)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(score, style: sheetText(22, weight: FontWeight.w800, color: fg).copyWith(height: 1.1)),
              if (percent != null) Text('${shownPercent(percent, _passPercent)}%', style: sheetText(12, color: p.muted)),
            ]),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      child: problem == null
          ? card
          : InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                _cardTimer?.cancel();
                setState(() => _result = null);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CheckScreen(quizId: widget.quizId, classListId: classId, onlySheetId: s.row.id)));
              },
              child: card,
            ),
    );
  }

  Widget _pickClass() => Live(
        load: (db) async {
          final sheets = await db.sheetsFor(widget.quizId);
          return [
            for (final c in await db.allClassLists())
              (c, (await db.studentsIn(c.id)).length, sheets.where((s) => s.classListId == c.id).length),
          ];
        },
        builder: (context, List<(ClassList, int, int)> lists) => TitledPage(
          title: 'Scan',
          subtitle: 'Pick a class',
          body: lists.isEmpty
              ? const EmptyNote('Make a class list first, so each sheet is matched to a student.')
              // A few classes share the page as big slabs; many scroll.
              : LayoutBuilder(
                  builder: (context, box) {
                    const gap = 8.0, margin = 18.0;
                    final height = ((box.maxHeight - margin - gap * lists.length) / lists.length).clamp(96.0, 300.0);
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(margin, 8, margin, margin),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: [
                        for (final (c, students, scanned) in lists) _classSlab(context, c, students, scanned, height),
                      ]),
                    );
                  },
                ),
          bottom: lists.isEmpty
              ? FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClassListsScreen())),
                  child: const Text('Class lists'),
                )
              : null,
        ),
      );

  Widget _classSlab(BuildContext context, ClassList c, int students, int scanned, double height) {
    final p = context.palette;
    return MergeSemantics(
      child: Material(
        key: ValueKey('class-${c.id}'),
        color: p.soft,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _classListId = c.id),
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.all(18),
            alignment: Alignment.bottomLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(c.name, style: sheetText(32, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1, letterSpacing: -0.3)),
              const SizedBox(height: 4),
              Text('${plural(students, 'student')}, ${scanned == 0 ? 'none scanned yet' : '${plural(scanned, 'sheet')} scanned'}',
                  style: sheetText(15, color: p.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

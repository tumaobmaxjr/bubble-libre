import 'dart:async';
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
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import '../widgets/scan_cards.dart';
import 'check_screen.dart';
import 'class_lists_screen.dart';
import 'moved_sheets_screen.dart';
import 'results_screen.dart';
import 'scan_flow.dart';
import '../widgets/board_icons.dart';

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

/// Exam day: pick the class, then scan the stack one sheet at a time. With no [quizId] it is the any-quiz scanner:
/// every sheet goes to its own quiz and class, and the scanner asks when it can't tell.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, this.quizId, this.classListId});

  final int? quizId;
  final int? classListId;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  late int? _classListId = widget.classListId;
  late final ScanFlow _flow;
  Future<CaptureSource>? _source;
  var _busy = false;
  String? _banner;
  ScanCard? _shown; // the card last signalled and timed
  Timer? _cardTimer;
  var _mode = FeedbackMode.both;

  @override
  void initState() {
    super.initState();
    _flow = ScanFlow(ref.read(dbProvider), quizId: widget.quizId, classId: widget.classListId)..addListener(_onFlow);
    ref.read(scanFeedbackProvider).mode().then((m) {
      if (mounted) setState(() => _mode = m);
    });
  }

  @override
  void dispose() {
    _cardTimer?.cancel();
    _flow.dispose(); // a card still open saves nothing
    _source?.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  /// A new card: signal it, and let one that needs no answer go after its time (clean ~1.5 s, needs a check ~3 s, moved ~4 s).
  void _onFlow() {
    final card = _flow.card;
    if (mounted) setState(() {});
    if (card == null || identical(card, _shown)) return;
    _shown = card;
    _cardTimer?.cancel();
    final (signal, seconds) = switch (card) {
      Saved() => (ScanSignal.saved, 1.5),
      MovedQuiz() || MovedClass() => (ScanSignal.moved, 4.0),
      SavedNoKey() || CheckQuestion() => (ScanSignal.needsCheck, 3.0),
      _ => (ScanSignal.needsCheck, 0.0), // asks and problems stay until answered or closed
    };
    if (seconds > 0 && !card.waits) {
      _cardTimer = Timer(Duration(milliseconds: (seconds * 1000).round()), () => _flow.expire(card));
    }
    // not awaited: the "check" signal waits between vibrations and must not hold up the next scan
    ref.read(scanFeedbackProvider).signal(signal);
  }

  /// Reads the sheets the camera captures by itself, one after another.
  void _autoScan(CaptureSource source) =>
      // while a card waits or the check screen is on top, a captured sheet waits and is read when the teacher comes back
      autoScan(
        source,
        active: () => mounted,
        busy: () => _busy || _flow.waiting || !(ModalRoute.of(context)?.isCurrent ?? true),
        scan: (photo) => _scan(photo, auto: true),
      );

  /// Reads [photo] and hands it to the flow; false, with the reason shown, if it was refused. An [auto] photo that is
  /// refused again, with the sheet never having left, is the gate retaking the same sheet: no second signal.
  Future<bool> _scan(Future<Uint8List> photo, {bool auto = false}) async {
    setState(() {
      _busy = true;
      _banner = null;
    });
    try {
      final db = ref.read(dbProvider);
      final outcome = await ref.read(engineProvider).scan(await photo, await allTemplates(db));
      await _flow.handle(outcome);
      return true;
    } on ScanFailure catch (e) {
      _flow.failed(e, sameSheet: auto && ((await _source)?.sameSheet ?? false)); // never its own message: those are for developers
      return e is QuizNotOnPhone; // a sheet that isn't on this phone won't read better on a retake
    } catch (_) {
      _banner = 'Could not read this photo. Retake it with the whole sheet in view.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _scan(_source!.then((s) => s.takeNow()))) (await _source!).rearm();
  }

  @override
  Widget build(BuildContext context) {
    final classId = _classListId;
    if (widget.quizId != null && classId == null) return _pickClass();
    _source ??= ref.read(captureProvider)()..then(_autoScan, onError: (_) {});
    final quizId = widget.quizId;
    return Scaffold(
      backgroundColor: cameraBlack,
      body: CameraPane(
        source: _source!,
        onShutter: _shutter,
        busy: _busy || _flow.waiting,
        banner: _banner,
        leading: IconButton(
          tooltip: 'Stop scanning',
          style: IconButton.styleFrom(fixedSize: const Size(48, 48), backgroundColor: cameraScrim),
          color: Colors.white,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.maybePop(context),
        ),
        top: Column(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (quizId == null)
              _anyCounter(context)
            else
              Live(load: (db) => _progress(db, quizId, classId!), builder: _counter),
            if (_flow.movedThisVisit.isNotEmpty) _movedButton(context),
          ],
        ),
        card: _card(context),
        trailing: quizId == null ? null : Live(load: (db) => _progress(db, quizId, classId!), builder: _toCheckButton),
      ),
    );
  }

  /// The class, its size and its sheets.
  Future<(ClassList, int, List<SheetView>)> _progress(AppDb db, int quizId, int classId) async => (
    await db.getClassList(classId),
    (await db.studentsIn(classId)).length,
    await sheetViews(db, (await db.getQuiz(quizId))!, classListId: classId),
  );

  Widget _anyCounter(BuildContext context) {
    final text = sheetText(13, weight: FontWeight.w700, color: Colors.white);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: cameraScrim, borderRadius: BorderRadius.circular(14)),
      child: Semantics(
        label: 'Any quiz, any class. ${plural(_flow.savedThisVisit, 'sheet')} saved so far',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Any quiz, any class', style: text),
            Text('${plural(_flow.savedThisVisit, 'sheet')} saved so far', style: sheetText(12, color: Colors.white70)),
          ],
        ),
      ),
    );
  }

  Widget _movedButton(BuildContext context) {
    final label = '${_flow.movedThisVisit.length} moved';
    return Semantics(
      button: true,
      label: '$label, see the moved sheets',
      excludeSemantics: true,
      child: Material(
        color: cameraScrim,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MovedSheetsScreen(flow: _flow))),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: sheetText(13, weight: FontWeight.w700, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _counter(BuildContext context, (ClassList, int, List<SheetView>) data) {
    final (list, size, sheets) = data;
    final matched = sheets.where((s) => s.onList).length;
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
    // while a card waits the teacher answers it first: the check screen would change the sheet the card holds
    if (toCheck == 0 || _flow.waiting) return const SizedBox.shrink();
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
                context, MaterialPageRoute(builder: (_) => ResultsScreen(quizId: widget.quizId!, classListId: list.id))),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    BoardIcons.flag(size: 20, color: p.onNeedsYou),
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

  /// The latest card above the thumb; null shows the banner or the hint instead.
  Widget? _card(BuildContext context) {
    final card = _flow.card;
    if (card == null || _banner != null) return null;
    return ScanCardView(
      card: card,
      flow: _flow,
      db: ref.read(dbProvider),
      onFix: (c) {
        _cardTimer?.cancel();
        _flow.setAside();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CheckScreen(quizId: c.quiz.id, classListId: c.list.id, onlySheetId: c.sheet.row.id),
          ),
        );
      },
    );
  }

  Widget _pickClass() => Live(
        load: (db) async {
          final sheets = await db.sheetsFor(widget.quizId!);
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
          onTap: () => setState(() => _classListId = _flow.classId = c.id),
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.all(gutter),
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

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/tries.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../widgets/quiz_form.dart' show multiUpIdsOf;
import '../feedback.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/camera_pane.dart';
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/saved_flight.dart';
import '../widgets/scan_cards.dart';
import 'class_list_screen.dart';
import 'class_lists_screen.dart';
import 'moved_sheets_screen.dart';
import 'key_screen.dart';
import 'results_screen.dart';
import 'scan_flow.dart';
import 'student_sheet_screen.dart';
import '../widgets/board_icons.dart';

/// Asks what to do with a second sheet for the same student: keep the first, replace the latest try, or save it as a retake.
/// The filled button follows the first sheet's date (the latest try's with 2 or more), as on the scanner's card.
/// Null (dismissed) leaves the sheet unmatched.
/// [newAt] is when the sheet being decided was scanned, [firstAt] and [lastAt] when the earlier tries were.
/// The design gives the dialog's copy for one try only; with more, the content is the scanner card's line.
Future<ScanAnswer?> askReplace(BuildContext context, String name,
    {required DateTime firstAt, required DateTime lastAt, required DateTime newAt, required int tries, int? replaceNo}) {
  final today = isSameDay(tries > 1 ? lastAt : firstAt, newAt); // with 2+ tries the latest decides
  final many = tries > 1;
  return showDialog<ScanAnswer>(
    context: context,
    builder: (context) {
      Widget button(String label, ScanAnswer a, {required bool filled}) => filled
          ? FilledButton(onPressed: () => Navigator.pop(context, a), child: Text(label))
          : TextButton(onPressed: () => Navigator.pop(context, a), child: Text(label));
      return AlertDialog(
        title: Text('$name is already scanned'),
        content: Text(many
            ? '$tries tries saved, the last ${months[lastAt.month - 1]} ${lastAt.day}. Save this as try ${tries + 1}, or keep just those?'
            : 'Replace it, keep the first, or save this as a retake?'),
        actions: [
          button(many ? "Don't save" : 'Keep the first', ScanAnswer.keepFirst, filled: false),
          button(many ? 'Replace try ${replaceNo ?? tries}' : 'Replace', ScanAnswer.replace, filled: today),
          button(many ? 'Save as try ${tries + 1}' : 'Save as retake', ScanAnswer.saveRetake, filled: !today),
        ],
      );
    },
  );
}

/// Exam day: pick the class, then scan the stack one sheet at a time. With no [quizId] it is the any-quiz scanner:
/// every sheet goes to its own quiz and class, and the scanner asks when it can't tell.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, this.quizId, this.classListId});

  final int? quizId;
  final int? classListId;

  /// Scanners alive now; the Scanned sheet hides Rescan while one is, so two never open the camera.
  static int open = 0;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  late int? _classListId = widget.classListId;
  late final ScanFlow _flow;
  Future<CaptureSource>? _source;
  Template? _guide; // the quiz's cut sheet; stays null for scan anywhere, so the guide never changes shape mid-stack
  var _busy = false;
  var _picking = false; // the photo picker is open
  Uint8List? _frozen; // the photo being read, shown over the camera
  var _frozenFit = BoxFit.cover;
  String? _banner;
  ScanCard? _shown; // the card last signalled and timed
  Timer? _cardTimer;
  var _mode = FeedbackMode.both;
  SheetCard? _flightFor; // the saved sheet's card being flown into the count, or ticked under reduced motion
  final _countKey = GlobalKey(); // the counter's number: where the flight lands
  var _bumps = 0; // one more each time a flight lands: the number bumps

  @override
  void initState() {
    super.initState();
    ScanScreen.open++;
    _flow = ScanFlow(ref.read(dbProvider), quizId: widget.quizId, classId: widget.classListId)..addListener(_onFlow);
    if (widget.quizId case final id?) {
      allTemplates(ref.read(dbProvider)).then((all) {
        final t = all[id];
        if (mounted && t != null) setState(() => _guide = t);
      });
    }
    ref.read(scanFeedbackProvider).mode().then((m) {
      if (mounted) setState(() => _mode = m);
    });
  }

  @override
  void dispose() {
    ScanScreen.open--;
    _cardTimer?.cancel();
    _flow.dispose(); // a card still open saves nothing
    _source?.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  /// A new card: signal it, and let one that needs no answer go after its time (clean ~1.5 s, needs a check ~3 s, moved ~4 s).
  void _onFlow() {
    final card = _flow.card;
    if (mounted) setState(() => _flightFor = card is SheetCard ? (identical(card, _shown) ? _flightFor : card) : null);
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

  /// Opens the camera, for the first time or again: the old one is closed and its scanning loop stops.
  void _open() {
    _source?.then((s) => s.dispose(), onError: (_) {});
    final f = _source = ref.read(captureProvider)();
    f.then((s) => _autoScan(s, active: () => mounted && identical(f, _source)), onError: (_) {});
    f.then(_tellGate, onError: (_) {});
  }

  /// The gate says "cut first" only for the quizzes printed 2 or 4 per page.
  Future<void> _tellGate(CaptureSource source) async {
    final all = await allTemplates(ref.read(dbProvider));
    source.multiUpIds = multiUpIdsOf(all.values);
    source.templates = all;
  }

  /// Reads the sheets the camera captures by itself, one after another.
  void _autoScan(CaptureSource source, {required bool Function() active}) =>
      // while a card waits or the check screen is on top, a captured sheet waits and is read when the teacher comes back
      autoScan(
        source,
        active: active,
        busy: () => _busy || _picking || _flow.waiting || !(ModalRoute.of(context)?.isCurrent ?? true),
        scan: (photo) => _scan(photo, auto: true),
      );

  /// Reads [photo] and hands it to the flow; false, with the reason shown, if it was refused. An [auto] photo that is
  /// refused again, with the sheet never having left, is the gate retaking the same sheet: no second signal.
  Future<bool> _scan(Future<Uint8List> photo, {bool auto = false, BoxFit fit = BoxFit.cover}) async {
    setState(() {
      _busy = true;
      _banner = null;
    });
    try {
      final db = ref.read(dbProvider);
      final bytes = await photo;
      if (mounted) {
        setState(() {
          _frozen = bytes;
          _frozenFit = fit;
          _flightFor = null; // the last sheet's paper must not cover this one
        });
      }
      final outcome = await ref.read(engineProvider).scan(bytes, await allTemplates(db));
      await _flow.handle(outcome);
      return true;
    } on ScanFailure catch (e) {
      _flow.failed(e, sameSheet: auto && ((await _source)?.sameSheet ?? false)); // never its own message: those are for developers
      return e is QuizNotOnPhone; // a sheet that isn't on this phone won't read better on a retake
    } catch (_) {
      _banner = 'Could not read this photo. Retake it with the whole sheet in view.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _frozen = null;
        });
      }
    }
    return false;
  }

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _scan(_source!.then((s) => s.takeNow()))) (await _source!).rearm();
  }

  /// Reads a sheet photo already on the phone, as if the shutter took it. While the picker is open the screen is busy,
  /// so the camera takes no sheet of its own and the button can't open a second picker.
  Future<void> _pickPhoto() async {
    setState(() {
      _picking = true;
      _banner = null;
    });
    Uint8List? photo;
    try {
      photo = await ref.read(pickPhotoProvider)();
    } catch (_) {
      _banner = pickFailed;
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    if (photo == null || !mounted) return;
    // a shot the camera took just before the tap is still being read, or its card asks something
    if (_busy || _flow.waiting) return setState(() => _banner = 'Finish the sheet on screen first, then pick the photo again.');
    await _scan(Future.value(photo), fit: BoxFit.contain);
  }

  @override
  Widget build(BuildContext context) {
    final classId = _classListId;
    if (widget.quizId != null && classId == null) return _pickClass();
    if (_source == null) _open();
    final quizId = widget.quizId;
    return Scaffold(
      backgroundColor: cameraBlack,
      body: CameraPane(
        source: _source!,
        guide: _guide,
        onShutter: _shutter,
        onPickPhoto: _pickPhoto,
        frozen: _frozen,
        frozenFit: _frozenFit,
        onRetry: () => setState(_open),
        busy: _busy || _picking || _flow.waiting,
        banner: _banner,
        leading: IconButton(
          tooltip: 'Stop scanning',
          style: IconButton.styleFrom(fixedSize: const Size(48, 48), backgroundColor: cameraScrim),
          color: Colors.white,
          icon: BoardIcons.close(size: 22, stroke: 2.4),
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
        flight: _flightFor == null || MediaQuery.disableAnimationsOf(context) ? null : _flight,
        trailing: quizId == null
            ? Live(
                key: ValueKey(_flow.savedIds.join(',')), // reload when a sheet is added to the visit: the database changes first
                load: _visit,
                builder: (context, v) => v == null ? const SizedBox.shrink() : _resultsButton(v.toCheck, ResultsScreen(quizId: v.quizId, classListId: v.classId, overScanner: true)))
            : Live(load: (db) => _progress(db, quizId, classId!), builder: _toResults),
      ),
    );
  }

  /// The class, its size and its sheets.
  Future<(ClassList, int, List<SheetView>)> _progress(AppDb db, int quizId, int classId) async => (
    await db.getClassList(classId),
    (await db.studentsIn(classId)).length,
    await sheetViews(db, (await db.getQuiz(quizId))!, classListId: classId),
  );

  /// How many sheets this visit saved still have something to check, and where the newest of those is (exam D5);
  /// with none, where the newest saved sheet is. Null before the first.
  Future<({int toCheck, int quizId, int classId})?> _visit(AppDb db) async {
    final ids = _flow.savedIds.toSet();
    if (ids.isEmpty) return null;
    final rows = await (db.select(db.sheets)..where((s) => s.id.isIn(ids))).get();
    var n = 0;
    SheetRow? newest, flagged;
    for (final where in {for (final r in rows) (r.quizId, r.classListId)}) {
      final quiz = await db.getQuiz(where.$1);
      if (quiz == null) continue;
      for (final v in await sheetViews(db, quiz, classListId: where.$2)) {
        if (!ids.contains(v.row.id)) continue;
        if (newest == null || v.row.id > newest.id) newest = v.row;
        if (v.toCheck == 0) continue;
        n++;
        if (flagged == null || v.row.id > flagged.id) flagged = v.row;
      }
    }
    final open = flagged ?? newest;
    return open == null ? null : (toCheck: n, quizId: open.quizId, classId: open.classListId);
  }

  Widget _anyCounter(BuildContext context) {
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(color: cameraScrim, borderRadius: BorderRadius.circular(14)),
            child: Semantics(
              label: 'Any quiz, any class. ${plural(_flow.savedThisVisit, 'sheet')} saved so far',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Any quiz, any class', style: sheetText(15, weight: FontWeight.w800, color: Colors.white)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_tick) const SavedTick(),
                    Flexible(child: _bump(Text('${plural(_flow.savedThisVisit, 'sheet')} saved so far', key: _countKey, style: sheetText(13, color: const Color(0xFFE3E5E1))))),
                  ]),
                ],
              ),
            ),
          ),
        ),
        _soundButton(),
      ],
    );
  }

  /// Reduced motion: no flight, so a tick in the counter for as long as a saved sheet's card shows.
  bool get _tick => _flightFor != null && MediaQuery.disableAnimationsOf(context);

  /// The one-shot bump of the number when a flight lands (1 to 1.15 to 1, 80 ms); none under reduced motion.
  Widget _bump(Widget number) => MediaQuery.disableAnimationsOf(context) || _bumps == 0
      ? number
      : TweenAnimationBuilder<double>(
          key: ValueKey(_bumps),
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 80),
          builder: (context, t, child) => Transform.scale(scale: 1 + .15 * (1 - (2 * t - 1).abs()), child: child),
          child: number,
        );

  Widget _flight(Rect guide, Offset origin) {
    final card = _flightFor!;
    return SavedFlight(
      key: ValueKey(card), // a new Saved restarts it
      photo: card.photo,
      from: guide,
      to: () {
        final box = _countKey.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.attached) return Rect.fromCenter(center: Offset(guide.center.dx, 28), width: 40, height: 20);
        return (box.localToGlobal(Offset.zero) - origin) & box.size;
      },
      onLand: () => setState(() => _bumps++),
      onDone: () => setState(() => _flightFor = null),
    );
  }

  Widget _soundButton() {
    final (icon, tip) = switch (_mode) {
      FeedbackMode.both => (<Widget>[BoardIcons.speaker(size: 22)], 'Sound and vibration'),
      FeedbackMode.sound => (<Widget>[BoardIcons.speaker(size: 22)], 'Sound only'),
      FeedbackMode.vibrate => (const <Widget>[Icon(Icons.vibration)], 'Vibrate only'),
      FeedbackMode.off => (const <Widget>[Icon(Icons.notifications_off_outlined)], 'No sound or vibration'),
    };
    return IconButton(
      tooltip: '$tip, tap to change',
      style: IconButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: cameraScrim),
      color: Colors.white,
      icon: Row(mainAxisSize: MainAxisSize.min, children: icon),
      onPressed: () {
        final next = FeedbackMode.values[(_mode.index + 1) % FeedbackMode.values.length];
        setState(() => _mode = next);
        // the teacher hears or feels the new choice at once
        ref.read(scanFeedbackProvider).setMode(next).then((_) => ref.read(scanFeedbackProvider).signal(ScanSignal.saved));
      },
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
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                  BoardIcons.arrowRight(size: 18, color: Colors.white, stroke: 2.2),
                  Text(label, style: sheetText(14, weight: FontWeight.w800, color: Colors.white)),
                ]),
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
                  if (_tick) const SavedTick(),
                  _bump(Text('$matched / $size', key: _countKey, style: text)),
                ]),
                LinearProgressIndicator(
                  value: size == 0 ? 0 : matched / size,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: Palette.light.paper, // yellow is reserved for "needs you"
                  backgroundColor: Colors.white.withValues(alpha: .28),
                  stopIndicatorColor: Colors.transparent,
                ),
              ]),
            ),
          ),
        ),
        _soundButton(),
      ],
    );
  }

  /// The class's Results; nothing while it has no sheet.
  Widget _toResults(BuildContext context, (ClassList, int, List<SheetView>) data) {
    final (list, _, sheets) = data;
    if (sheets.isEmpty) return const SizedBox.shrink();
    return _resultsButton(sheets.where((s) => s.toCheck > 0).length, ResultsScreen(quizId: widget.quizId!, classListId: list.id, overScanner: true));
  }

  /// Sheets removed there no longer count as saved or moved here.
  Future<void> _openResults(Widget results) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => results));
    if (!mounted) return;
    final db = ref.read(dbProvider);
    final ids = {..._flow.savedIds, ..._flow.movedThisVisit};
    final left = {for (final s in await (db.select(db.sheets)..where((s) => s.id.isIn(ids))).get()) s.id};
    if (mounted) ids.difference(left).forEach(_flow.forget);
  }

  /// Right of the shutter: the yellow pill while sheets wait for a check, else Results. Both open [results].
  Widget _resultsButton(int toCheck, Widget results) => toCheck > 0
      ? _checkPill(toCheck, results)
      : CameraButton(
          icon: BoardIcons.bars,
          label: 'Results',
          tooltip: 'Results',
          onPressed: _busy || _picking || _flow.waiting ? null : () => _openResults(results),
        );

  /// [open] is where the pill goes; [toCheck] sheets wait. While a card waits the teacher answers it first:
  /// the check screen would change the sheet the card holds.
  Widget _checkPill(int toCheck, Widget open) {
    final p = context.palette;
    final label = '${plural(toCheck, 'sheet')} to check';
    final pill = Semantics(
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
            onTap: () => _openResults(open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  widthFactor: 1,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    BoardIcons.flag(size: 20, color: p.onNeedsYou),
                    // the flag and the number only: a full-size pill fits beside the centred shutter (owner, 2026-12-09)
                    Text('$toCheck', style: sheetText(16, weight: FontWeight.w800, color: p.onNeedsYou)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // While a card waits the pill is hidden but keeps its room, so the shutter stays put.
    return _flow.waiting ? Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: pill) : pill;
  }

  /// The latest card above the thumb; null shows the banner or the hint instead.
  Widget? _card(BuildContext context) {
    final card = _flow.card;
    if (card == null || _banner != null) return null;
    return ScanCardView(
      card: card,
      flow: _flow,
      db: ref.read(dbProvider),
      onFix: (c) async {
        _cardTimer?.cancel();
        _flow.setAside();
        final removed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => StudentSheetScreen(quizId: c.quiz.id, sheetId: c.sheet.row.id),
          ),
        );
        if (removed == true) _flow.forget(c.sheet.row.id);
      },
      onKey: (c) {
        _flow.setAside();
        Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: c.quiz.id, scanned: c.outcome, set: c.letter ?? 'A')));
      },
    );
  }

  /// The classes to pick from: the last-scanned one first (on this quiz, else on any), then A to Z, then those with nobody on them.
  /// Scanned counts students over the quiz and its retake quizzes, as the quiz's own "1 / 2" does.
  Future<List<(ClassList, int, int, int)>> _classes(AppDb db) async {
    final sheets = await triesOfQuiz(db, (await db.getQuiz(widget.quizId!))!);
    final last = latestSheet(sheets)?.classListId ?? await db.lastScannedClass();
    final lists = [
      for (final c in await db.allClassLists())
        (c, (await db.studentsIn(c.id)).length, scannedStudents(sheets.where((s) => s.row.classListId == c.id)),
            typedOnly(studentsWithResult(sheets.where((s) => s.row.classListId == c.id)), scannedStudents(sheets.where((s) => s.row.classListId == c.id)))),
    ];
    int rank((ClassList, int, int, int) l) => l.$2 == 0 ? 2 : (l.$1.id == last ? 0 : 1);
    return lists
      ..sort((a, b) {
        final byRank = rank(a) - rank(b);
        return byRank != 0 ? byRank : compareNames(a.$1.name, b.$1.name);
      });
  }

  Widget _pickClass() => Live(
        load: _classes,
        builder: (context, List<(ClassList, int, int, int)> lists) => TitledPage(
          title: 'Scan',
          subtitle: 'Pick a class',
          body: lists.isEmpty
              ? const EmptyNote('Make a class list first, so each sheet is matched to a student.')
              : ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 18),
                  children: [RuledList(rows: [for (final (c, students, scanned, typed) in lists) _classRow(context, c, students, scanned, typed)])],
                ),
          bottom: lists.isEmpty
              ? FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClassListsScreen())),
                  child: const Text('Class lists'),
                )
              : null,
        ),
      );

  /// A class with nobody on it has nothing to scan: it is muted and opens the class, to add them.
  Widget _classRow(BuildContext context, ClassList c, int students, int scanned, int typed) {
    final p = context.palette;
    final empty = students == 0;
    return ConstrainedBox(
      key: ValueKey('class-${c.id}'),
      constraints: const BoxConstraints(minHeight: 72),
      child: RuledRow(
        gap: 12,
        subtitleGap: 2,
        leading: ClassDot(c, size: 12),
        title: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: empty ? p.muted : p.ink)),
        subtitle: Text(
            empty ? 'No students yet' : '${plural(students, 'student')} · ${scanned == 0 ? 'none scanned yet' : '$scanned scanned'}${typedSuffix(typed)}',
            style: sheetText(13, color: p.muted)),
        trailing: BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
        tapHint: empty ? 'Open the class' : null,
        onTap: empty
            ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClassListScreen(classListId: c.id)))
            : () => setState(() => _classListId = _flow.classId = c.id),
      ),
    );
  }
}

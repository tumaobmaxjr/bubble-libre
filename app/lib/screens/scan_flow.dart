import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/routing.dart';
import '../data/dates.dart';
import '../data/tries.dart';
import '../engine/engine.dart';

/// The answers that aren't a class or a student: the rest of `answer(choice)` is a [ClassList] (which class, or
/// the class to add to the quiz), a [Student] (Pick student) or a [NewStudent] (Add to class).
enum ScanAnswer { leaveUnmatched, keepFirst, replace, saveRetake }

/// The teacher says the whole stack is [list], the class being scanned: for the rest of this visit the same ID in two
/// classes no longer asks.
class AllOfStack {
  const AllOfStack(this.list);
  final ClassList list;
}

class NewStudent {
  const NewStudent(this.name);
  final String name;
}

/// What the scanner shows after a sheet. A card that [waits] needs an answer before the camera captures again.
sealed class ScanCard {
  bool get waits => false;
}

/// A sheet that was saved, with where it went.
sealed class SheetCard extends ScanCard {
  SheetCard(this.sheet, this.quiz, this.list);
  final SheetView sheet;
  final Quiz quiz;
  final ClassList list;

  /// The straightened sheet as the engine read it, for the saved flight (every saved sheet flies, owner 2026-12-09);
  /// null when it isn't to hand (not read from the database, so a sheet matched later has none).
  Uint8List? photo;

  /// Set when the sheet was saved next to earlier ones as a retake: "Saved as try 2".
  int? tryNo;
}

class Saved extends SheetCard {
  Saved(super.sheet, super.quiz, super.list, {int? tryNo}) {
    this.tryNo = tryNo;
  }
}

/// Saved to a quiz that has no answer key yet.
class SavedNoKey extends SheetCard {
  SavedNoKey(super.sheet, super.quiz, super.list);
}

class CheckQuestion extends SheetCard {
  CheckQuestion(super.sheet, super.quiz, super.list, this.label);
  final String label; // the first open question, such as "9"
  bool get faded => sheet.openFlags.any((f) => f.reason == 'faded');
}

/// Saved to another quiz than [from], the one being scanned; [unmatched] when no student was found.
class MovedQuiz extends SheetCard {
  MovedQuiz(super.sheet, super.quiz, super.list, this.from, {required this.unmatched});
  final Quiz? from;
  final bool unmatched;
}

/// Saved to another class than [from] on the quiz being scanned.
class MovedClass extends SheetCard {
  MovedClass(super.sheet, super.quiz, super.list, this.from);
  final ClassList? from;
}

/// Saved with no student: the ID was empty or unclear. Pick student or leave it.
class NoStudentId extends SheetCard {
  NoStudentId(super.sheet, super.quiz, super.list);
  @override
  bool get waits => true;
}

/// Saved with no student: the ID is on no class list. Add to class or Pick student.
class UnknownId extends SheetCard {
  UnknownId(super.sheet, super.quiz, super.list);
  @override
  bool get waits => true;
}

/// Not saved yet (or, after Pick student, not moved yet): a sheet for this student is already there.
class AlreadyScanned extends ScanCard {
  AlreadyScanned(this.name, this.firstAt, this.savedAt, this.newAt, this.quiz, this.list,
      {required this.sheetSaved, required this.tries, required this.canRetake, int? replaceNo})
      : replaceNo = replaceNo ?? tries,
        sameDay = isSameDay(tries > 1 ? savedAt : firstAt, newAt); // with 2+ tries the latest decides, so a fast tap can't add a duplicate
  final String name;

  /// When the first and the last of the [tries] sheets were saved, and when the sheet being decided was.
  final DateTime firstAt, savedAt, newAt;
  final int tries;

  /// The try that Replace removes: the latest one on this quiz, which is not always the last of the [tries].
  final int replaceNo;

  /// A sheet with a student can be saved as a retake; one with none can't (no tries to count).
  final bool canRetake;
  final Quiz quiz;
  final ClassList list;

  /// The new sheet is already saved (after Pick student): closing the card leaves it as it is.
  final bool sheetSaved;
  @override
  bool get waits => true;

  /// The filled button follows the first sheet's day against the new sheet's: from an earlier day a second sheet is probably a
  /// retake, from the same day the same paper. Fixed here, so a card left open past midnight keeps its buttons.
  final bool sameDay;
}

/// A typed result is already on this quiz for the student: keep the scan (Replace) or the typed one (Keep first).
class KeepWhich extends ScanCard {
  KeepWhich(this.firstName, this.typed, this.quiz, this.list, {required this.sheetSaved});
  final String firstName;
  final SheetRow typed;
  final Quiz quiz;
  final ClassList list;

  /// The scan is already saved (after Pick student): closing the card leaves it unmatched.
  final bool sheetSaved;
  @override
  bool get waits => true;
}

class WhichClass extends ScanCard {
  WhichClass(this.options, this.readId, this.quiz, {this.stackOf, this.name});
  final List<ClassList> options;

  /// The student's name when every class that has the ID lists the same one: the card then asks "Which class is [name] in?".
  /// Null when the names differ (rule 2: the same ID with another name is another child).
  final String? name;

  /// The class being scanned when this is rule 2's question: the card then offers "All of this stack is [stackOf]".
  final ClassList? stackOf;
  final Quiz quiz;
  final String? readId; // the ID on more than one of them; null when asking where to save an unmatched sheet
  @override
  bool get waits => true;
}

class AddClass extends ScanCard {
  AddClass(this.options, this.quiz);
  final List<(ClassList, Student)> options;
  final Quiz quiz;
  @override
  bool get waits => true;
}

/// The quiz has no class: [options] are all of them, and none at all when the phone has no classes.
class ClassToAdd extends ScanCard {
  ClassToAdd(this.options, this.quiz);
  final List<ClassList> options;
  final Quiz quiz;
  @override
  bool get waits => true;
}

/// The teacher chose Leave unmatched: saved with no student, nothing more to answer.
class LeftUnmatched extends SheetCard {
  LeftUnmatched(super.sheet, super.quiz, super.list);
}

/// Something went wrong that the teacher can do nothing about but be told: [saved] says if the sheet was kept.
class Trouble extends ScanCard {
  Trouble({required this.saved});
  final bool saved;
}

class CantRead extends ScanCard {
  CantRead(this.reason);
  final ScanReason reason;
}

/// An uncut page: two or four copies of the sheet in view. [title] is the engine's own wording ("Cut the sheet in half first").
class CutFirst extends ScanCard {
  CutFirst(this.title);
  final String title;
}

class NotOnPhone extends ScanCard {}

/// The teacher's own key sheet, scanned among the students': nothing is saved until they choose to use it.
class KeySheetRead extends ScanCard {
  KeySheetRead(this.quiz, this.letter, this.outcome);
  final Quiz quiz;
  final String? letter; // the set it is for; null = Set A
  final ScanOutcome outcome;
  @override
  bool get waits => true;
}

/// One scanning visit: turns what the engine read into one card at a time. A sheet is saved only once its quiz and
/// class are known and any duplicate question is answered; until then it is held in memory.
class ScanFlow extends ChangeNotifier {
  ScanFlow(this._db, {this.quizId, int? classId}) : _classId = classId; // ignore: prefer_initializing_formals

  final AppDb _db;

  /// The quiz and class being scanned; null from Home. [classId] may change: later sheets follow it.
  final int? quizId;
  int? _classId, _stackClassId;
  int? get classId => _classId;
  set classId(int? id) {
    if (id != _classId) _stackClassId = null; // "all of this stack" was about the class before
    _classId = id;
  }

  ScanCard? _card;
  ScanCard? get card => _card;

  /// A card needs an answer: the camera doesn't capture.
  bool get waiting => _card?.waits ?? false;

  final _moved = <int>[];
  List<int> get movedThisVisit => List.unmodifiable(_moved);

  final _savedIds = <int>{};

  /// Sheets saved this visit and still there, moved or not.
  int get savedThisVisit => _savedIds.length;

  /// Their ids, for the any-quiz scanner's "to check" pill.
  List<int> get savedIds => List.unmodifiable(_savedIds);

  _Held? _held;
  var _working = false, _disposed = false;
  Future<void> Function()? _keep, _replace, _retake;

  @override
  void dispose() {
    _disposed = true; // a held sheet was never saved, so there is nothing to undo
    super.dispose();
  }

  void _show(ScanCard? card) {
    _card = card;
    if (!(card?.waits ?? false)) _held = _keep = _replace = _retake = null;
    if (!_disposed) notifyListeners();
  }

  /// A photo was read. Ignored while a card waits or another sheet is being handled: the same sheet seen twice.
  Future<void> handle(ScanOutcome outcome) async {
    if (_working || waiting || _disposed) return;
    _working = true;
    // question ids and flag reasons only: no answers, ID digits or names
    debugPrint('SCANLOG read quiz=${outcome.templateId} flags=${outcome.flags.map((f) => '${f.questionId}:${f.reason}').toList()}');
    try {
      final found = await _db.quizOfSheet(outcome.templateId);
      if (found == null) return _show(NotOnPhone());
      final (quiz, letter) = found;
      if (outcome.keySheet) return _show(KeySheetRead(quiz, letter, outcome));
      final sid = outcome.responses['student_id'];
      final unclear = outcome.flags.any((f) => f.questionId == 'student_id');
      // a flagged or missing ID never routes: the sheet stays where it was scanned
      final readId = unclear || sid is! String || sid.isEmpty ? null : sid;
      await _follow(_Held(outcome, readId, quiz, letter), await _route(quiz.id, readId));
    } catch (_) {
      // whatever failed before the save: nothing is kept, and the teacher is told to scan it again
      _show(Trouble(saved: false));
    } finally {
      _working = false;
    }
  }

  /// A photo was refused. [sameSheet]: the gate is retaking the sheet it already refused, so the card stays as it is and
  /// the teacher isn't signalled again; a different sheet or a tap on Retake (which closes the card) gives a new card.
  void failed(ScanFailure e, {bool sameSheet = false}) {
    debugPrint('SCANLOG refused ${e.reason.name}: ${e.message} sameSheet=$sameSheet');
    if (waiting || _disposed) return;
    final card = switch (e) {
      QuizNotOnPhone() => NotOnPhone(),
      UncutSheet() => CutFirst(e.message),
      _ => CantRead(e.reason),
    };
    final last = _card;
    final sameReason = card is! CantRead || (last is CantRead && last.reason == card.reason);
    if (sameSheet && card is! NotOnPhone && last.runtimeType == card.runtimeType && sameReason) return;
    _show(card);
  }

  /// The X on a card: nothing is saved, scanning goes on. A sheet already saved stays as it is.
  void setAside() => _show(null);

  /// A card that went by itself after its time, unless a newer one has taken its place.
  void expire(ScanCard card) {
    if (identical(_card, card) && !card.waits) _show(null);
  }

  /// A sheet this visit saved was removed on its own screen: it no longer counts as saved or moved.
  void forget(int sheetId) {
    _savedIds.remove(sheetId);
    _moved.remove(sheetId);
    if (!_disposed) notifyListeners();
  }

  Future<void> removeMoved(int sheetId) async {
    await _db.deleteSheet(sheetId);
    _moved.remove(sheetId);
    _savedIds.remove(sheetId);
    if (!_disposed) notifyListeners();
  }

  /// The option picked on the card.
  Future<void> answer(Object choice) async {
    final card = _card;
    if (card == null || !card.waits || _working || _disposed) return;
    _working = true;
    try {
      final held = _held;
      switch (card) {
        case AlreadyScanned() || KeepWhich():
          // the card goes only once the answer worked: a failed save keeps the card and the held sheet
          if (choice == ScanAnswer.replace) {
            await _replace?.call();
          } else if (choice == ScanAnswer.saveRetake) {
            await _retake?.call();
          } else {
            await _keep?.call();
            _show(null);
          }
        case WhichClass() when choice is AllOfStack && held != null:
          _stackClassId = choice.list.id;
          await _commit(held, choice.list, await _matchIn(choice.list, held.readId), movedIn(choice.list.id, classId, held.moved));
        case WhichClass() when choice is ClassList && held != null:
          await _commit(held, choice, await _matchIn(choice, held.readId), movedIn(choice.id, classId, held.moved));
        case ClassToAdd() when choice is ClassList && held != null:
          await _linkClass(held.quiz.id, choice.id);
          await _commit(held, choice, await _matchIn(choice, held.readId), movedIn(choice.id, classId, held.moved));
        case AddClass(:final options) when held != null:
          if (choice == ScanAnswer.leaveUnmatched) {
            held.readId = null; // from here on the sheet is not looked up by its ID
            held.left = true;
            await _follow(held, await _route(held.quiz.id, null));
          } else if (choice is ClassList) {
            final student = options.where((o) => o.$1.id == choice.id).firstOrNull?.$2;
            await _linkClass(held.quiz.id, choice.id);
            await _commit(held, choice, student, movedIn(choice.id, classId, held.moved));
          }
        case NoStudentId(:final sheet) || UnknownId(:final sheet):
          // the teacher may have matched or removed this sheet on the check screen since the card came up
          final now = (await _db.sheetsFor(sheet.row.quizId)).where((s) => s.id == sheet.row.id).firstOrNull;
          if (now == null || now.studentRowId != null) return _show(null);
          if (choice is Student) {
            await _assign(sheet, choice);
          } else if (choice is NewStudent && card is UnknownId) {
            final id = await _db.addStudent(
              classListId: sheet.row.classListId,
              studentId: sheet.studentId,
              name: choice.name,
            );
            final student = (await _db.studentsIn(sheet.row.classListId)).firstWhere((s) => s.id == id);
            await _assign(sheet, student);
          } else if (choice == ScanAnswer.leaveUnmatched) {
            _show(null);
          }
        default:
      }
    } finally {
      _working = false;
    }
  }

  Future<SheetRoute> _route(int sheetQuizId, String? readId) async {
    final all = await _db.allClassLists();
    final inQuiz = await _db.classesOf(sheetQuizId);
    // the class picked for this quiz is its own, even before its first sheet links it (addSheet does)
    if (sheetQuizId == quizId && classId != null && !inQuiz.contains(classId)) inQuiz.add(classId!);
    return routeSheet(
      sheetQuizId: sheetQuizId,
      selectedQuizId: quizId,
      selectedClassId: classId,
      stackIsSelected: _stackClassId != null && _stackClassId == classId,
      readId: readId,
      quizClasses: [
        for (final c in all)
          if (inQuiz.contains(c.id)) c,
      ],
      allClasses: all,
      // students taken off a class list don't match: their ID is unknown here
      activeStudents: {for (final c in all) c.id: await _db.studentsIn(c.id)},
    );
  }

  Future<void> _follow(_Held held, SheetRoute route) async {
    switch (route) {
      case SaveSheet():
        await _commit(held, await _db.getClassList(route.classListId), route.student, route.moved);
      case AskWhichClass():
        // the ID is only claimed to be on these lists when it is (rule 4), not for an unmatched sheet
        final names = <Student>[];
        for (final c in route.options) {
          if (await _matchIn(c, held.readId) case final student?) names.add(student);
        }
        final same = names.isNotEmpty && names.every((n) => foldName(n.name) == foldName(names.first.name));
        _ask(held, route.moved,
            WhichClass(route.options, names.isNotEmpty ? held.readId : null, held.quiz, stackOf: route.stackOf, name: same ? names.first.name : null));
      case AskAddClass():
        _ask(held, route.moved, AddClass(route.options, held.quiz));
      case AskClassToAdd():
        _ask(held, route.moved, ClassToAdd(route.options, held.quiz));
    }
  }

  void _ask(_Held held, MovedFrom? moved, ScanCard card) {
    held.moved = moved;
    _show(card);
    _held = held;
  }

  Future<Student?> _matchIn(ClassList list, String? readId) async =>
      readId == null ? null : studentWithId(await _db.studentsIn(list.id), readId);

  Future<void> _linkClass(int sheetQuizId, int classListId) async =>
      _db.setQuizClasses(sheetQuizId, [...await _db.classesOf(sheetQuizId), classListId]);

  /// Saves the held sheet in [list], after the question about a sheet for the same student being there.
  Future<void> _commit(_Held held, ClassList list, Student? student, MovedFrom? moved) async {
    final quizId = held.quiz.id;
    final answers = jsonEncode(held.outcome.responses);
    // The question is about this quiz only: a student scanned on the original is not "already scanned" on its retake quiz.
    final here = inTryOrder([
      for (final s in await _db.sheetsFor(quizId))
        if (s.classListId == list.id &&
            (student != null
                ? s.studentRowId == student.id
                // no student: the same clearly read ID, or with no clear ID the very same answers (the same paper again)
                                // two sets' sheets are two papers, even with the same answers
                : s.studentRowId == null &&
                      s.setLetter == held.letter &&
                      (held.sentId != null
                          ? jsonDecode(s.responsesJson)['student_id'] == held.sentId
                          : s.responsesJson == answers)))
          s,
    ]);
    // The tries are the student's across the original and its retake quizzes, so the numbers and Replace follow the whole record.
    // a typed result is never replaced or hidden by a scan unasked: the teacher picks which to keep
    final typed = student == null ? null : await _db.typedResultFor(quizId, student.id);
    if (typed != null) {
      _show(KeepWhich(firstNameOf(student!.name), typed, held.quiz, list, sheetSaved: false));
      _keep = null;
      _replace = () => _insert(held, list, student, moved, replacing: [typed]);
      _retake = null;
      return;
    }
    final earlier = student == null ? here : await sheetsOfStudent(_db, quizId, student.id);
    // Replace replaces the latest try only; with no student there are no tries, and it replaces what matched
    Future<void> save() => _insert(held, list, student, moved,
        replacing: here.isEmpty ? const [] : student == null ? earlier : [here.last]);
    if (here.isEmpty) return save();
    _show(AlreadyScanned(
      (student == null ? null : lastFirst(student.name)) ?? (held.sentId == null ? 'a sheet with no student ID' : 'ID ${held.sentId}'),
      earlier.first.createdAt,
      earlier.last.createdAt,
      DateTime.now(),
      held.quiz,
      list,
      sheetSaved: false,
      tries: earlier.length,
      canRetake: student != null,
      replaceNo: student == null ? null : earlier.indexWhere((s) => s.id == here.last.id) + 1,
    ));
    _keep = null;
    _replace = save;
    _retake = student == null ? null : () => _insert(held, list, student, moved, replacing: const []);
  }

  /// "Saved as try N": the sheet's place among the student's tries on the quiz and its retake quizzes; null when it is the only one.
  Future<int?> _tryNo(int quizId, Student? student, int sheetId) async {
    if (student == null) return null;
    final all = await sheetsOfStudent(_db, quizId, student.id);
    return all.length > 1 ? all.indexWhere((s) => s.id == sheetId) + 1 : null;
  }

  Future<void> _insert(
    _Held held,
    ClassList list,
    Student? student,
    MovedFrom? moved, {
    required List<SheetRow> replacing,
  }) async {
    final o = held.outcome;
    final id = await _db.transaction(() async {
      for (final s in replacing) {
        await _db.deleteSheet(s.id);
      }
      return _db.addSheet(
        quizId: held.quiz.id,
        setLetter: held.letter,
        classListId: list.id,
        studentRowId: student?.id,
        responsesJson: jsonEncode(o.responses),
        flagsJson: flagsToJson(o.flags, o.flagCropsPng),
        resolvedJson: '{}',
        nameCrop: o.nameCropPng,
        photo: o.photoWebp,
        movedFrom: switch (moved) {
          MovedFrom.quiz => 'quiz',
          MovedFrom.klass => 'class',
          null => null,
        },
      );
    });
    _savedIds.removeAll([for (final s in replacing) s.id]);
    _savedIds.add(id);
    _moved.removeWhere((m) => replacing.any((s) => s.id == m));
    if (moved != null) _moved.add(id); // before the card, so a card that fails can't leave a moved sheet unlisted
    await _finish(id, held.quiz.id, list.id,
        moved: moved, noId: held.sentId == null, left: held.left, tryNo: await _tryNo(held.quiz.id, student, id), photo: o.photoWebp);
  }

  /// Gives the saved [sheet] to [student], moving it to their class, after the duplicate question there.
  /// A class is never added to the quiz here: Pick student lists only classes already on it.
  Future<void> _assign(SheetView sheet, Student student) async {
    final row = sheet.row;
    final earlier = [for (final s in await sheetsOfStudent(_db, row.quizId, student.id)) if (s.id != row.id) s];
    final here = earlier.where((s) => s.quizId == row.quizId).toList(); // the question is about this quiz only
    final typed = await _db.typedResultFor(row.quizId, student.id);
    Future<void> link({bool retake = false}) async {
      final replaced = typed != null ? [typed] : retake || here.isEmpty ? const <SheetRow>[] : [here.last]; // Replace replaces the latest try on this quiz only, never one on another quiz
      await _db.transaction(() async {
        for (final s in replaced) {
          await _db.deleteSheet(s.id);
        }
        if (row.classListId == student.classListId) {
          await _db.setSheetStudent(row.id, student.id);
        } else {
          await _db.setSheetClass(row.id, student.classListId, studentRowId: student.id);
        }
      });
      _moved.removeWhere((m) => replaced.any((s) => s.id == m));
      _savedIds.removeAll([for (final s in replaced) s.id]);
      await _finish(row.id, row.quizId, student.classListId,
          moved: null, noId: false, tryNo: await _tryNo(row.quizId, student, row.id));
    }

    if (typed != null) {
      _show(KeepWhich(firstNameOf(student.name), typed, (await _db.getQuiz(row.quizId))!, await _db.getClassList(student.classListId), sheetSaved: true));
      _keep = null; // Keep the typed: the scan stays unmatched
      _replace = link;
      _retake = null;
      return;
    }
    if (here.isEmpty) return link();
    _show(AlreadyScanned(
      lastFirst(student.name),
      earlier.first.createdAt,
      earlier.last.createdAt,
      row.createdAt,
      (await _db.getQuiz(row.quizId))!,
      await _db.getClassList(student.classListId),
      sheetSaved: true,
      tries: earlier.length,
      canRetake: true,
      replaceNo: earlier.indexWhere((s) => s.id == here.last.id) + 1,
    ));
    _keep = () async {
      await _db.deleteSheet(row.id);
      _moved.remove(row.id);
      _savedIds.remove(row.id);
      if (!_disposed) notifyListeners();
    };
    _replace = link;
    _retake = () => link(retake: true);
  }

  Future<void> _finish(
    int sheetId,
    int sheetQuizId,
    int classListId, {
    required MovedFrom? moved,
    required bool noId,
    bool left = false,
    int? tryNo,
    Uint8List? photo,
  }) async {
    try {
      await _showFor(sheetId, sheetQuizId, classListId, moved: moved, noId: noId, left: left, tryNo: tryNo, photo: photo);
    } catch (_) {
      // the sheet is saved: a card that can't be built must not look like a refused photo
      _show(Trouble(saved: true));
    }
  }

  Future<void> _showFor(
    int sheetId,
    int sheetQuizId,
    int classListId, {
    required MovedFrom? moved,
    required bool noId,
    required bool left,
    int? tryNo,
    Uint8List? photo,
  }) async {
    final quiz = (await _db.getQuiz(sheetQuizId))!;
    final list = await _db.getClassList(classListId);
    final view = (await sheetViews(_db, quiz, classListId: classListId)).firstWhere((v) => v.row.id == sheetId);
    final flag = view.openFlags.firstOrNull;
    final from = quizId == null ? null : await _db.getQuiz(quizId!);
    final fromClass = classId == null ? null : await _db.getClassList(classId!);
    _show((switch (moved) {
      MovedFrom.quiz => MovedQuiz(view, quiz, list, from, unmatched: view.student == null),
      _ when view.student == null && left => LeftUnmatched(view, quiz, list),
      _ when view.student == null => noId ? NoStudentId(view, quiz, list) : UnknownId(view, quiz, list),
      MovedFrom.klass => MovedClass(view, quiz, list, fromClass),
      _ when flag != null => CheckQuestion(view, quiz, list, templateOf(quiz).question(flag.questionId).label),
      _ when view.grade == null => SavedNoKey(view, quiz, list),
      _ => Saved(view, quiz, list),
    })
      ..photo = photo
      ..tryNo = tryNo);
  }
}

/// A sheet read but not saved yet. [readId] is what routing looks up (null after Leave unmatched); [sentId] is
/// the ID clearly read on the sheet, which stays for the duplicate check and for choosing the card.
class _Held {
  _Held(this.outcome, this.readId, this.quiz, this.letter) : sentId = readId;
  final ScanOutcome outcome;
  final Quiz quiz;
  final String? letter; // its set; null = Set A
  var left = false; // the teacher chose Leave unmatched
  final String? sentId;
  String? readId;
  MovedFrom? moved;
}

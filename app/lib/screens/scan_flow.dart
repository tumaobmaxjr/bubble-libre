import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/routing.dart';
import '../engine/engine.dart';

/// The answers that aren't a class or a student: the rest of `answer(choice)` is a [ClassList] (which class, or
/// the class to add to the quiz), a [Student] (Pick student) or a [NewStudent] (Add to class).
enum ScanAnswer { leaveUnmatched, keepFirst, replace }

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
}

class Saved extends SheetCard {
  Saved(super.sheet, super.quiz, super.list);
}

/// Saved to a quiz that has no answer key yet.
class SavedNoKey extends SheetCard {
  SavedNoKey(super.sheet, super.quiz, super.list);
}

class CheckQuestion extends SheetCard {
  CheckQuestion(super.sheet, super.quiz, super.list, this.label);
  final String label; // the first open question, such as "9"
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
  AlreadyScanned(this.name, this.savedAt);
  final String name;
  final DateTime savedAt;
  @override
  bool get waits => true;
}

class WhichClass extends ScanCard {
  WhichClass(this.options, this.readId);
  final List<ClassList> options;
  final String? readId; // the ID on more than one of them; null when asking where to save an unmatched sheet
  @override
  bool get waits => true;
}

class AddClass extends ScanCard {
  AddClass(this.options);
  final List<(ClassList, Student)> options;
  @override
  bool get waits => true;
}

/// The quiz has no class: [options] are all of them, and none at all when the phone has no classes.
class ClassToAdd extends ScanCard {
  ClassToAdd(this.options);
  final List<ClassList> options;
  @override
  bool get waits => true;
}

class CantRead extends ScanCard {}

class NotOnPhone extends ScanCard {}

/// One scanning visit: turns what the engine read into one card at a time. A sheet is saved only once its quiz and
/// class are known and any duplicate question is answered; until then it is held in memory.
class ScanFlow extends ChangeNotifier {
  ScanFlow(this._db, {this.quizId, this.classId});

  final AppDb _db;

  /// The quiz and class being scanned; null from Home. [classId] may change: later sheets follow it.
  final int? quizId;
  int? classId;

  ScanCard? _card;
  ScanCard? get card => _card;

  /// A card needs an answer: the camera doesn't capture.
  bool get waiting => _card?.waits ?? false;

  final _moved = <int>[];
  List<int> get movedThisVisit => List.unmodifiable(_moved);

  var _saved = 0;

  /// Sheets saved this visit, moved or not.
  int get savedThisVisit => _saved;

  _Held? _held;
  var _working = false, _disposed = false;
  Future<void> Function()? _keep, _replace;

  @override
  void dispose() {
    _disposed = true; // a held sheet was never saved, so there is nothing to undo
    super.dispose();
  }

  void _show(ScanCard? card) {
    _card = card;
    if (!(card?.waits ?? false)) _held = _keep = _replace = null;
    if (!_disposed) notifyListeners();
  }

  /// A photo was read. Ignored while a card waits or another sheet is being handled: the same sheet seen twice.
  Future<void> handle(ScanOutcome outcome) async {
    if (_working || waiting || _disposed) return;
    _working = true;
    try {
      if (await _db.getQuiz(outcome.templateId) == null) return _show(NotOnPhone());
      final sid = outcome.responses['student_id'];
      final unclear = outcome.flags.any((f) => f.questionId == 'student_id');
      // a flagged or missing ID never routes: the sheet stays where it was scanned
      final readId = unclear || sid is! String || sid.isEmpty ? null : sid;
      await _follow(_Held(outcome, readId), await _route(outcome.templateId, readId));
    } finally {
      _working = false;
    }
  }

  void failed(ScanFailure e) {
    if (waiting || _disposed) return;
    _show(e is QuizNotOnPhone ? NotOnPhone() : CantRead());
  }

  /// The X on a card: nothing is saved, scanning goes on. A sheet already saved stays as it is.
  void setAside() => _show(null);

  /// A card that went by itself after its time, unless a newer one has taken its place.
  void expire(ScanCard card) {
    if (identical(_card, card) && !card.waits) _show(null);
  }

  Future<void> removeMoved(int sheetId) async {
    await _db.deleteSheet(sheetId);
    _moved.remove(sheetId);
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
        case AlreadyScanned():
          final next = choice == ScanAnswer.replace ? _replace : _keep;
          _show(null);
          await next?.call();
        case WhichClass() when choice is ClassList && held != null:
          await _commit(held, choice, await _matchIn(choice, held.readId), held.moved);
        case ClassToAdd() when choice is ClassList && held != null:
          await _linkClass(held.outcome.templateId, choice.id);
          await _commit(held, choice, await _matchIn(choice, held.readId), held.moved);
        case AddClass(:final options) when held != null:
          if (choice == ScanAnswer.leaveUnmatched) {
            held.readId = null; // from here on the sheet is not looked up by its ID
            await _follow(held, await _route(held.outcome.templateId, null));
          } else if (choice is ClassList) {
            final student = options.where((o) => o.$1.id == choice.id).firstOrNull?.$2;
            await _linkClass(held.outcome.templateId, choice.id);
            await _commit(held, choice, student, held.moved);
          }
        case NoStudentId(:final sheet) || UnknownId(:final sheet):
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
    return routeSheet(
      sheetQuizId: sheetQuizId,
      selectedQuizId: quizId,
      selectedClassId: classId,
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
        _ask(held, route.moved, WhichClass(route.options, held.readId));
      case AskAddClass():
        _ask(held, route.moved, AddClass(route.options));
      case AskClassToAdd():
        _ask(held, route.moved, ClassToAdd(route.options));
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
    final quizId = held.outcome.templateId;
    final earlier = [
      for (final s in await _db.sheetsFor(quizId))
        if (s.classListId == list.id &&
            (student != null
                ? s.studentRowId == student.id
                : held.sentId != null &&
                      s.studentRowId == null &&
                      jsonDecode(s.responsesJson)['student_id'] == held.sentId))
          s,
    ];
    Future<void> save() => _insert(held, list, student, moved, replacing: earlier);
    if (earlier.isEmpty) return save();
    _show(AlreadyScanned(student?.name ?? 'ID ${held.sentId}', earlier.last.createdAt));
    _keep = null;
    _replace = save;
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
        quizId: o.templateId,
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
    _saved++;
    _moved.removeWhere((m) => replacing.any((s) => s.id == m));
    await _finish(id, o.templateId, list.id, moved: moved, noId: held.sentId == null);
  }

  /// Gives the saved [sheet] to [student], moving it to their class, after the duplicate question there.
  /// A class is never added to the quiz here: Pick student lists only classes already on it.
  Future<void> _assign(SheetView sheet, Student student) async {
    final row = sheet.row;
    final earlier = [
      for (final s in await _db.sheetsFor(row.quizId))
        if (s.id != row.id && s.classListId == student.classListId && s.studentRowId == student.id) s,
    ];
    Future<void> link() async {
      await _db.transaction(() async {
        for (final s in earlier) {
          await _db.deleteSheet(s.id);
        }
        if (row.classListId == student.classListId) {
          await _db.setSheetStudent(row.id, student.id);
        } else {
          await _db.setSheetClass(row.id, student.classListId, studentRowId: student.id);
        }
      });
      _moved.removeWhere((m) => earlier.any((s) => s.id == m));
      await _finish(row.id, row.quizId, student.classListId, moved: null, noId: false);
    }

    if (earlier.isEmpty) return link();
    _show(AlreadyScanned(student.name, earlier.last.createdAt));
    _keep = () async {
      await _db.deleteSheet(row.id);
      _moved.remove(row.id);
      if (!_disposed) notifyListeners();
    };
    _replace = link;
  }

  Future<void> _finish(
    int sheetId,
    int sheetQuizId,
    int classListId, {
    required MovedFrom? moved,
    required bool noId,
  }) async {
    final quiz = (await _db.getQuiz(sheetQuizId))!;
    final list = await _db.getClassList(classListId);
    final view = (await sheetViews(_db, quiz, classListId: classListId)).firstWhere((v) => v.row.id == sheetId);
    final flag = view.openFlags.firstOrNull;
    final from = quizId == null ? null : await _db.getQuiz(quizId!);
    final fromClass = classId == null ? null : await _db.getClassList(classId!);
    if (moved != null) _moved.add(sheetId);
    _show(switch (moved) {
      MovedFrom.quiz => MovedQuiz(view, quiz, list, from, unmatched: view.student == null),
      _ when view.student == null => noId ? NoStudentId(view, quiz, list) : UnknownId(view, quiz, list),
      MovedFrom.klass => MovedClass(view, quiz, list, fromClass),
      _ when flag != null => CheckQuestion(view, quiz, list, templateOf(quiz).question(flag.questionId).label),
      _ when quiz.keyJson == null => SavedNoKey(view, quiz, list),
      _ => Saved(view, quiz, list),
    });
  }
}

/// A sheet read but not saved yet. [readId] is what routing looks up (null after Leave unmatched); [sentId] is
/// the ID clearly read on the sheet, which stays for the duplicate check and for choosing the card.
class _Held {
  _Held(this.outcome, this.readId) : sentId = readId;
  final ScanOutcome outcome;
  final String? sentId;
  String? readId;
  MovedFrom? moved;
}

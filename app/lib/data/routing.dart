import 'db.dart';

enum MovedFrom { quiz, klass }

/// Where a scanned sheet goes. See "Finding the class" and "What counts as moved" in the scan-anywhere spec.
sealed class SheetRoute {}

class SaveSheet extends SheetRoute {
  SaveSheet(this.classListId, this.student, this.moved);
  final int classListId;
  final Student? student;
  final MovedFrom? moved;
}

/// Rule 4 and the fallback: which of these classes?
class AskWhichClass extends SheetRoute {
  AskWhichClass(this.options, this.moved);
  final List<ClassList> options;
  final MovedFrom? moved; // the same whichever option is picked
}

/// Rule 5: add one of these classes to the quiz, or leave the sheet unmatched.
class AskAddClass extends SheetRoute {
  AskAddClass(this.options, this.moved);
  final List<(ClassList, Student)> options;
  final MovedFrom? moved; // the same whichever option is picked
}

/// The quiz has no classes: every class is an option, and the pick is added to the quiz.
class AskClassToAdd extends SheetRoute {
  AskClassToAdd(this.options, this.moved);
  final List<ClassList> options;
  final MovedFrom? moved;
}

/// Only scanning from inside a quiz ([selectedQuizId] set) can move a sheet.
MovedFrom? _movedBy(int sheetQuizId, int? selectedQuizId) =>
    selectedQuizId != null && selectedQuizId != sheetQuizId ? MovedFrom.quiz : null;

/// The same words in any order and case, without accents or commas: "Reyes, Ana" is "Ana Reyes".
String _nameWords(String name) => (foldName(name).split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))..removeWhere((w) => w.isEmpty)..sort()).join(' ');

bool _sameName(String a, String b) => _nameWords(a) == _nameWords(b);

SheetRoute routeSheet({
  required int sheetQuizId,
  int? selectedQuizId,
  int? selectedClassId,
  String? readId, // null when missing or flagged unclear
  required List<ClassList> quizClasses,
  required List<ClassList> allClasses,
  required Map<int, List<Student>> activeStudents,
}) {
  Student? match(ClassList c) => readId == null ? null : studentWithId(activeStudents[c.id] ?? const [], readId);
  final byQuiz = _movedBy(sheetQuizId, selectedQuizId);
  // a matched sheet saved outside the selected class moved; from Home nothing did
  final matchedMove = byQuiz ?? (selectedQuizId != null ? MovedFrom.klass : null);
  SaveSheet save(ClassList c, Student s) => SaveSheet(c.id, s, c.id == selectedClassId ? byQuiz : matchedMove);

  SheetRoute fallback() => fallbackClass(
        sheetQuizId: sheetQuizId,
        selectedQuizId: selectedQuizId,
        selectedClassId: selectedClassId,
        readId: readId,
        quizClasses: quizClasses,
        allClasses: allClasses,
        activeStudents: activeStudents,
      ) ??
      (quizClasses.isEmpty ? AskClassToAdd(allClasses, byQuiz) : AskWhichClass(quizClasses, byQuiz));

  if (readId == null) return fallback(); // rule 1
  final inQuiz = [for (final c in quizClasses) if (match(c) != null) c];
  final selected = inQuiz.where((c) => c.id == selectedClassId).firstOrNull;
  if (selected != null) {
    // rule 2: the same person on two lists stays in S; the same ID with another name is another child, so ask (rule 4)
    final mine = match(selected)!.name;
    if (inQuiz.every((c) => _sameName(mine, match(c)!.name))) return save(selected, match(selected)!);
    return AskWhichClass(inQuiz, matchedMove);
  }
  if (inQuiz.length == 1) return save(inQuiz.single, match(inQuiz.single)!); // rule 3
  if (inQuiz.length > 1) return AskWhichClass(inQuiz, matchedMove); // rule 4
  final elsewhere = [for (final c in allClasses) if (!quizClasses.any((q) => q.id == c.id) && match(c) != null) (c, match(c)!)];
  if (elsewhere.isNotEmpty) return AskAddClass(elsewhere, matchedMove); // rule 5
  return fallback(); // rule 6
}

/// Where an unmatched sheet is saved, or null when the teacher must be asked. A sheet from another quiz
/// still counts as moved; one from the selected quiz, or from Home, does not.
SaveSheet? fallbackClass({
  required int sheetQuizId,
  int? selectedQuizId,
  int? selectedClassId,
  String? readId,
  required List<ClassList> quizClasses,
  required List<ClassList> allClasses,
  required Map<int, List<Student>> activeStudents,
}) {
  final selected = quizClasses.where((c) => c.id == selectedClassId).firstOrNull;
  final chosen = selected ?? (quizClasses.length == 1 ? quizClasses.single : null);
  return chosen == null ? null : SaveSheet(chosen.id, null, _movedBy(sheetQuizId, selectedQuizId));
}

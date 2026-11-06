import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/grade.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'check_screen.dart';

/// One student's sheet: the score, its photo, each question right or wrong, and Fix for open checks.
class StudentSheetScreen extends StatelessWidget {
  const StudentSheetScreen({super.key, required this.quizId, required this.sheetId});

  final int quizId;
  final int sheetId;

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(quizId))!;
        final sheets = await sheetViews(db, quiz);
        return (quiz, sheets.where((s) => s.row.id == sheetId).firstOrNull, await db.sheetPhoto(sheetId), await db.nameCrop(sheetId));
      },
      builder: (context, (Quiz, SheetView?, Uint8List?, Uint8List?) data) {
        final (quiz, s, photo, crop) = data;
        // Deleted or replaced by a re-scan.
        if (s == null) return const TitledPage(title: 'Sheet', body: EmptyNote('This sheet is gone.'));
        final p = context.palette;
        final grade = s.grade, score = s.score, percent = s.percent;
        final byId = {for (final q in grade?.questions ?? <QuestionScore>[]) q.questionId: q};
        return TitledPage(
          title: s.name,
          subtitle: s.studentId.isEmpty ? 'No Student ID' : s.studentId,
          body: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
              child: score == null || grade == null
                  ? const Align(alignment: Alignment.centerLeft, child: Highlight(child: Text('needs review')))
                  : Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, children: [
                      Text('${fmtNum(score)}/${fmtNum(grade.maxScore)}', style: sheetText(40, weight: FontWeight.w800)),
                      // Floored below the mark: 69.57 must not read "70%" in red at a 70 mark.
                      if (percent! < quiz.passPercent)
                        Text('${percent.floor()}%', style: sheetText(20, weight: FontWeight.w800, color: p.red))
                      else
                        Text('${percent.round()}%', style: sheetText(20, weight: FontWeight.w800, color: p.ink)),
                    ]),
            ),
            if (photo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                child: Tooltip(
                  message: 'View the photo of this sheet',
                  child: InkWell(
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => _PhotoScreen(name: s.name, photo: photo))),
                    // gaplessPlayback: a reload hands over new bytes of the same photo; it must not blink
                    child: Image.memory(photo, height: 200, cacheHeight: 600, gaplessPlayback: true, errorBuilder: _noPhoto),
                  ),
                ),
              ),
            if (crop != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
                child: Semantics(
                  label: 'Handwritten name',
                  image: true,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _paper(context, Image.memory(crop, width: double.infinity, fit: BoxFit.fitWidth, filterQuality: FilterQuality.medium)),
                  ),
                ),
              ),
            RuledList(rows: [
              for (final q in templateOf(quiz).questions)
                if (byId[q.id] case final r? when r.maxPoints > 0) _row(context, quiz, q.label, r),
            ]),
          ]),
          bottom: s.toCheck == 0
              ? null
              : FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.needsYou,
                    foregroundColor: p.onNeedsYou,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Fix'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CheckScreen(quizId: quizId, classListId: s.row.classListId, onlySheetId: sheetId)),
                  ),
                ),
        );
      },
    );
  }

  /// A photo of white paper glares on the dark page: there it is inverted, light handwriting on dark.
  Widget _paper(BuildContext context, Widget photo) => Theme.of(context).brightness == Brightness.light
      ? photo
      : ColorFiltered(
          colorFilter: const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]),
          child: photo,
        );

  /// A photo that cannot be decoded shows nothing, like a sheet without one.
  static Widget _noPhoto(BuildContext _, Object _, StackTrace? _) => const SizedBox.shrink();

  Widget _row(BuildContext context, Quiz quiz, String label, QuestionScore r) {
    final p = context.palette;
    final resp = r.response;
    final given = resp is List ? resp.join(', ') : '${resp ?? ''}';
    final right = r.points >= r.maxPoints;
    return RuledRow(
      leading: r.needsReview
          ? null
          : Semantics(
              label: right ? 'right' : 'wrong',
              child: ExcludeSemantics(
                child: Icon(right ? Icons.check_circle_outline : Icons.cancel_outlined, color: right ? p.ink : p.red),
              ),
            ),
      title: Row(spacing: 12, children: [
        Text('Q$label'),
        Expanded(child: Text(given.isEmpty ? 'Blank' : given, style: sheetText(15, weight: FontWeight.w800))),
      ]),
      subtitle: r.needsReview
          ? const Align(alignment: Alignment.centerLeft, child: Highlight(child: Text('needs review')))
          : right
              ? null
              : Text('Key: ${keyAnswer(quiz.keyJson, r.questionId)}'),
    );
  }
}

/// The sheet's photo, full screen: pinch to zoom in on a mark.
class _PhotoScreen extends StatelessWidget {
  const _PhotoScreen({required this.name, required this.photo});

  final String name;
  final Uint8List photo;

  @override
  Widget build(BuildContext context) => TitledPage(
        title: name,
        body: InteractiveViewer(
          maxScale: 6,
          child: Image.memory(photo, semanticLabel: 'Photo of the sheet', errorBuilder: StudentSheetScreen._noPhoto),
        ),
      );
}

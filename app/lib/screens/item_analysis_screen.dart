import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';

/// Which questions a class missed most, and the wrong answer picked most for each.
class ItemAnalysisScreen extends ConsumerStatefulWidget {
  const ItemAnalysisScreen({super.key, required this.quizId, required this.classListId});

  final int quizId;
  final int classListId;

  @override
  ConsumerState<ItemAnalysisScreen> createState() => _ItemAnalysisScreenState();
}

class _ItemAnalysisScreenState extends ConsumerState<ItemAnalysisScreen> {
  bool _mostMissed = true;

  Future<void> _save(Quiz quiz, ClassList list, List<ItemStat> items) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}, item analysis'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      await ref.read(shareCsvProvider)(itemAnalysisCsv(items), '$name.csv');
      messenger.showSnackBar(const SnackBar(content: Text('Saved as CSV')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save the CSV: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        final sheets = await sheetViews(db, quiz, classListId: widget.classListId);
        return (quiz, await db.getClassList(widget.classListId), itemAnalysis(sheets, templateOf(quiz)), sheets.any((s) => s.score != null));
      },
      builder: (context, (Quiz, ClassList, List<ItemStat>, bool) data) {
        final (quiz, list, items, any) = data;
        final shown = [...items];
        // sort is not stable, so break ties by question order explicitly.
        if (_mostMissed) shown.sort((a, b) => a.percent != b.percent ? a.percent.compareTo(b.percent) : items.indexOf(a).compareTo(items.indexOf(b)));
        final questions = (jsonDecode(quiz.keyJson ?? '{}')['questions'] as Map?) ?? const {};
        String key(ItemStat i) {
          final a = (questions[i.questionId] as Map?)?['answer'];
          return a is List ? a.join(', ') : '${a ?? ''}';
        }

        return TitledPage(
          title: 'Item analysis',
          subtitle: '${quiz.name}, ${list.name}',
          body: !any
              ? const EmptyNote('No finished sheets yet.')
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: true, label: Text('Most missed')),
                          ButtonSegment(value: false, label: Text('All questions')),
                        ],
                        selected: {_mostMissed},
                        onSelectionChanged: (s) => setState(() => _mostMissed = s.first),
                      ),
                    ),
                    RuledList(rows: [for (final i in shown) _row(context, i, key(i))]),
                  ]),
                ),
          bottom: FilledButton.icon(
            icon: const Icon(Icons.download_outlined),
            label: const Text('Save as CSV'),
            onPressed: any ? () => _save(quiz, list, items) : null,
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, ItemStat i, String answer) {
    final p = context.palette;
    final pct = i.percent.round();
    return RuledRow(
      title: Row(children: [
        Text('Q${i.label}'),
        const SizedBox(width: 12),
        // The percentage text is the bar's alternative.
        Expanded(
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: i.percent / 100,
                minHeight: 8,
                backgroundColor: p.soft,
                color: i.percent < passPercent ? p.red : p.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text('$pct%', style: sheetText(15, weight: FontWeight.w800)),
      ]),
      subtitle: i.topWrong == null ? null : Text('Most picked ${i.topWrong}, the key is $answer'),
    );
  }
}

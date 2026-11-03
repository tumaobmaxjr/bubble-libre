import 'package:flutter/material.dart';

import '../data/quiz_data.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'class_lists_screen.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';

/// Home: every quiz on the phone, with what needs checking.
class QuizzesScreen extends StatelessWidget {
  const QuizzesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live(
      load: quizSummaries,
      builder: (context, List<QuizSummary> quizzes) => TitledPage(
        title: 'Quizzes',
        subtitle: quizzes.isEmpty ? null : '${plural(quizzes.length, 'quiz', 'quizzes')} on this phone',
        actions: [
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClassListsScreen())),
            child: const Text('Class lists'),
          ),
        ],
        body: quizzes.isEmpty
            ? const EmptyNote('No quizzes yet. Make one to print.')
            : SingleChildScrollView(
                child: RuledList(rows: [for (final q in quizzes) _row(context, q)]),
              ),
        bottom: FilledButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
          child: const Text('New quiz'),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, QuizSummary q) {
    final where = switch (q.classNames) {
      [] => 'not scanned yet',
      [final one] => one,
      final many => plural(many.length, 'class', 'classes'),
    };
    final average = q.average;
    return RuledRow(
      title: Text(q.quiz.name),
      subtitle: Text('${plural(q.questions, 'question')}, $where'),
      trailing: q.toCheck > 0
          ? Highlight(child: Text('${q.toCheck} to check'))
          : average == null
              ? null
              : Text('${average.round()}%'),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: q.quiz.id))),
    );
  }
}

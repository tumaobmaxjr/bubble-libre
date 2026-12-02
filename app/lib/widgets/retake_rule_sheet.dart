import 'package:flutter/material.dart';

import '../data/db.dart';
import '../theme.dart';
import 'page.dart';

/// "If a student retakes, which score counts?": asked at the first retake of a quiz, with nothing picked and [action] off until
/// the teacher picks. Returns 'highest' or 'latest'; null on Back or a dismissed sheet, and then nothing is saved.
Future<String?> showRetakeRuleSheet(BuildContext context, {required String quizName, required String action}) =>
    showPaperSheet<String>(context, (_) => _RuleSheet(quizName, action));

/// Makes sure the rule of [quiz] (kept on the original of a retake quiz) is set, asking when it is not. False when the teacher
/// went Back: the caller saves nothing, so there is never a retake without a rule.
Future<bool> ensureRetakeRule(BuildContext context, AppDb db, Quiz quiz, {required String action}) async {
  final fresh = await db.getQuiz(quiz.id) ?? quiz; // the rule may have been set earlier in this visit
  final owner = fresh.retakeOf == null ? fresh : await db.getQuiz(fresh.retakeOf!) ?? fresh;
  if (owner.retakeRule != null) return true;
  if (!context.mounted) return false;
  final rule = await showRetakeRuleSheet(context, quizName: owner.name, action: action);
  if (rule == null) return false;
  await db.setRetakeRule(owner.id, rule);
  return true;
}

class _RuleSheet extends StatefulWidget {
  const _RuleSheet(this.quizName, this.action);
  final String quizName, action;

  @override
  State<_RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<_RuleSheet> {
  String? _rule;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget option(String rule, String title, String note) {
      final on = _rule == rule;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _rule = rule),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: EdgeInsets.symmetric(horizontal: on ? 15 : 16, vertical: on ? 11 : 12), // the thicker border takes no room
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? p.ink : p.outline, width: on ? 2 : 1),
            ),
            child: Row(spacing: 14, children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.ink : p.muted, width: 2)),
                child: on ? Container(width: 10, height: 10, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)) : null,
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                  Text(title, style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
                  Text(note, style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
                ]),
              ),
            ]),
          ),
        ),
      );
    }

    final buttons = [
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56), padding: const EdgeInsets.symmetric(horizontal: 22), textStyle: sheetText(17, weight: FontWeight.w700)),
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 56),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            textStyle: sheetText(17, weight: FontWeight.w700),
            disabledBackgroundColor: p.soft,
            disabledForegroundColor: p.muted),
        onPressed: _rule == null ? null : () => Navigator.pop(context, _rule),
        child: Text(widget.action, textAlign: TextAlign.center),
      ),
    ];
    final stacked = largeText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          Eyebrow('${widget.quizName} · first retake', padding: EdgeInsets.zero),
          Semantics(
            header: true,
            child: Text('If a student retakes, which score counts?',
                style: sheetText(23, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.15, letterSpacing: -0.23)),
          ),
        ]),
        Text('Every try stays on the record. This picks the one used in the average and the class record.',
            style: sheetText(15, color: p.ink).copyWith(height: 1.45)),
        Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          option('highest', 'Highest', 'Their best try counts.'),
          option('latest', 'Latest', 'Their newest try counts, even if it is lower.'),
        ]),
        Text('Applies to ${widget.quizName} and its retake quizzes. You can change it in Edit quiz, under More options.',
            style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
        Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: stacked ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
          spacing: 10,
          children: [buttons[0], stacked ? buttons[1] : Expanded(child: buttons[1])],
        ),
      ]),
    );
  }
}

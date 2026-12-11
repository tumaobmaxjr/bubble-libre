import 'package:flutter/material.dart';

import '../theme.dart';
import '../whats_new.dart';
import 'page.dart';

/// "What's new in `version`" with each section's groups and bullets, or [title] for the whole list from Settings.
Future<void> showWhatsNew(BuildContext context, List<ChangeSection> sections, {String? title}) =>
    showPaperSheet<void>(context, (context) => WhatsNewSheet(sections, title: title ?? "What's new in ${sections.first.version}"));

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet(this.sections, {super.key, required this.title});
  final List<ChangeSection> sections;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = sheetText(16, color: p.ink).copyWith(height: 1.45);
    final showVersions = sections.length > 1 || !title.contains(sections.first.version);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Text(title, style: sheetTitle(p.ink)),
        for (final s in sections) ...[
          if (showVersions) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.version, style: sheetText(17, weight: FontWeight.w800, color: p.ink))),
          if (s.intro.isNotEmpty) Text(s.intro, style: body),
          for (final (heading, bullets) in s.groups) ...[
            Text(heading, style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            for (final b in bullets)
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                ExcludeSemantics(child: Text('•', style: body)),
                Expanded(child: Text(b, style: body)),
              ]),
          ],
        ],
        const SizedBox(height: 4),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 56), textStyle: sheetText(17, weight: FontWeight.w700)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Got it'),
        ),
      ]),
    );
  }
}

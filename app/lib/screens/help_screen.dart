import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_version.dart';
import '../open_link.dart';
import '../theme.dart';
import '../whats_new.dart';
import '../widgets/beta_pill.dart';
import '../widgets/board_icons.dart';
import '../widgets/brand_mark.dart';
import '../widgets/link_row.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/whats_new_sheet.dart';

/// Settings' rows that are opened once in a while: how to use the app, reaching the developer, and what the app is.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    Text small(String t) => Text(t, style: sheetText(13, color: p.muted));
    Widget link(BoardIcon icon, String name, String line, Uri url) =>
        LinkRow(icon: icon, title: name, said: '$name, opens in your browser', subtitle: small(line), onTap: () => openLink(context, url, noBrowser));
    return TitledPage(
      title: 'Help and about',
      body: ListView(children: [
        const SizedBox(height: 16),
        RuledList(rows: [
          link(BoardIcons.book, 'How to use', 'Make, print, scan and check a quiz', guideUrl),
          LinkRow(
            icon: BoardIcons.flag,
            title: 'Report a problem',
            said: 'Report a problem, opens the website\'s form in your browser. $privacyWarning',
            subtitle: const PrivacyWarning(),
            onTap: () => openLink(context, reportUrl(versionQuery(ref.read(appVersionProvider).value ?? pubspecVersion)), noBrowser),
          ),
          const MessageDeveloperRow(),
        ]),
        const Eyebrow('About', padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 8)),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 2, gutter, 14),
          child: Row(spacing: 14, children: [
            const BrandMark(size: 36),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Wrap: at big text the pill goes under the name instead of past the edge
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('BubbleLibre', style: sheetText(17, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.17)),
                  const BetaPill(),
                ]),
                // its own consumer: the version arriving must not rebuild the whole screen
                Consumer(builder: (context, ref, _) => small('Version ${ref.watch(appVersionProvider).value ?? pubspecVersion}')),
                Consumer(builder: (context, ref, _) => watchBeta(ref) ? Padding(padding: const EdgeInsets.only(top: 6), child: small(betaNote)) : const SizedBox.shrink()),
              ]),
            ),
          ]),
        ),
        RuledList(rows: [
          LinkRow(
            icon: BoardIcons.sparkle,
            title: "What's new",
            said: "What's new, what changed in each version",
            subtitle: small('What changed in each version'),
            trailing: BoardIcons.chevronRight(size: 18, color: p.muted),
            onTap: () async {
              final sections = parseChangelog(await rootBundle.loadString('assets/CHANGELOG.md'));
              if (context.mounted && sections.isNotEmpty) await showWhatsNew(context, sections, title: "What's new");
            },
          ),
          link(BoardIcons.info, 'About BubbleLibre', 'What it does and who makes it', aboutUrl),
          link(BoardIcons.shield, 'Privacy', 'What the app keeps, and where', privacyUrl),
          link(BoardIcons.globe, 'Website', 'bubblelibre.vercel.app', websiteUrl),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            BoardIcons.lock(size: 16, color: p.muted),
            Expanded(child: small('These open in your browser. The app itself never goes online.')),
          ]),
        ),
      ]),
    );
  }
}

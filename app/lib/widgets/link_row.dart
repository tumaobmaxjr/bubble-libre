import 'package:flutter/material.dart';

import '../open_link.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'ruled.dart';

const privacyWarning = 'Don\'t send student names or photos of real sheets.';

/// A row that leads somewhere, read to a screen reader as [said] alone. It ends in the open-in-browser glyph
/// unless [trailing] says it stays in the app.
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.icon, required this.title, required this.said, required this.subtitle, this.trailing, required this.onTap});

  final BoardIcon icon;
  final String title, said;
  final Widget subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RuledRow(
      gap: 14,
      leading: IconTile(icon),
      title: Text(title, semanticsLabel: said, style: sheetText(17, color: p.ink)),
      subtitleGap: 2,
      subtitle: ExcludeSemantics(child: subtitle),
      trailing: trailing ?? BoardIcons.external(size: 18, color: p.muted),
      onTap: onTap,
    );
  }
}

/// The owner's rule: on every link that sends a message, in ink, read at the moment of the tap.
class PrivacyWarning extends StatelessWidget {
  const PrivacyWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: BoardIcons.shield(size: 14, color: p.ink)),
      Expanded(child: Text(privacyWarning, style: sheetText(13, color: p.ink).copyWith(height: 1.35))),
    ]);
  }
}

class MessageDeveloperRow extends StatelessWidget {
  const MessageDeveloperRow({super.key});

  @override
  Widget build(BuildContext context) => LinkRow(
        icon: BoardIcons.chat,
        title: 'Message the developer',
        said: 'Message the developer, Max, on Messenger. $privacyWarning',
        subtitle: const PrivacyWarning(),
        onTap: () => openLink(context, messengerUrl, noMessenger),
      );
}

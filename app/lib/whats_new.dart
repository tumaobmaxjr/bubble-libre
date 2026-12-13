import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/db.dart';

/// One `## <version> - <date>` part of CHANGELOG.md: the text before its first `###`, then each `### Added` and the like with its bullets.
class ChangeSection {
  ChangeSection(this.version, this.intro, this.groups);
  final String version, intro;
  final List<(String, List<String>)> groups;
}

/// The sections of CHANGELOG.md, newest first as written, without `## Unreleased`. A bullet's indented lines join it.
List<ChangeSection> parseChangelog(String md) {
  final sections = <ChangeSection>[];
  String? version;
  var intro = <String>[];
  var groups = <(String, List<String>)>[];
  void close() {
    if (version != null && version != 'Unreleased') sections.add(ChangeSection(version, intro.join(' '), groups));
  }

  for (final raw in md.split('\n')) {
    final line = raw.trimRight();
    if (line.startsWith('## ')) {
      close();
      version = line.substring(3).split(' - ').first.trim();
      intro = [];
      groups = [];
    } else if (version == null || line.isEmpty) {
      continue;
    } else if (line.startsWith('### ')) {
      groups.add((line.substring(4).trim(), []));
    } else if (groups.isEmpty) {
      intro.add(line.trim());
    } else if (line.startsWith('- ')) {
      groups.last.$2.add(line.substring(2).trim());
    } else if (groups.last.$2.isNotEmpty) {
      groups.last.$2.last = '${groups.last.$2.last} ${line.trim()}';
    }
  }
  close();
  return sections;
}

/// What to show once after an update to [versionName], and remembers that it was shown.
/// A new install (no quiz, no class) shows nothing; an update from a build that never stored a version shows this one only.
Future<List<ChangeSection>> whatsNewToShow(AppDb db, String versionName, String changelog) async {
  final seen = await db.getPref('whats_new_seen');
  if (seen == versionName) return [];
  await db.setPref('whats_new_seen', versionName);
  final sections = parseChangelog(changelog);
  final now = sections.indexWhere((s) => s.version == versionName);
  if (now < 0) return [];
  if (seen == null) {
    final hasData = (await (db.select(db.quizzes)..limit(1)).get()).isNotEmpty ||
        (await (db.select(db.classLists)..limit(1)).get()).isNotEmpty;
    return hasData ? [sections[now]] : [];
  }
  final was = sections.indexWhere((s) => s.version == seen);
  if (was < 0) return [sections[now]];
  return now < was ? sections.sublist(now, was) : []; // an older build installed over a newer one shows nothing
}

/// The sections main() found for this launch; HomeShell shows them once and clears them.
class WhatsNewPending extends Notifier<List<ChangeSection>> {
  @override
  List<ChangeSection> build() => const [];
  void set(List<ChangeSection> s) => state = s;
}

final whatsNewPendingProvider = NotifierProvider<WhatsNewPending, List<ChangeSection>>(WhatsNewPending.new);

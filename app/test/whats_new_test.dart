import 'dart:io';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/whats_new.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const md = '''
# Changelog

Intro text.

## 1.0.0-beta.3 - 2026-12-11

### Added

- Type the answers or the score for a student with no sheet. It shows as
  Typed everywhere.

### Changed

- Settings opens faster.

## 1.0.0-beta.2 - 2026-12-10

### Added

- A test build says Beta.

## 1.0.0-beta.1 - 2026-12-10

The first build for testers.

### Added

- Print 2 answer sheets per A4 page.
''';

void main() {
  late AppDb db;
  setUp(() => db = AppDb(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('parses sections, groups, joined bullets and intros, newest first', () {
    final s = parseChangelog(md);
    expect([for (final x in s) x.version], ['1.0.0-beta.3', '1.0.0-beta.2', '1.0.0-beta.1']);
    expect(s[0].groups.map((g) => g.$1), ['Added', 'Changed']);
    expect(s[0].groups[0].$2, ['Type the answers or the score for a student with no sheet. It shows as Typed everywhere.']);
    expect(s[0].intro, '');
    expect(s[2].intro, 'The first build for testers.');
  });

  test('the bundled CHANGELOG parses and has the version pubspec names', () {
    final version = RegExp(r'^version: (\S+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    final s = parseChangelog(File('assets/CHANGELOG.md').readAsStringSync());
    expect(s.first.version, version);
    expect(s.every((x) => x.groups.isNotEmpty), isTrue);
  });

  test('the Unreleased part is not shown', () {
    final s = parseChangelog('## Unreleased\n\n### Added\n\n- Soon.\n\n## 1.0.0-beta.1 - 2026-12-01\n\n### Added\n\n- First.\n');
    expect([for (final x in s) x.version], ['1.0.0-beta.1']);
  });

  test('a new install shows nothing and remembers the version', () async {
    expect(await whatsNewToShow(db, '1.0.0-beta.3', md), isEmpty);
    expect(await db.getPref('whats_new_seen'), '1.0.0-beta.3');
  });

  test('an update from a build with no pref, with data, shows only this version', () async {
    await db.addClassList('Grade 8 A');
    expect([for (final x in await whatsNewToShow(db, '1.0.0-beta.3', md)) x.version], ['1.0.0-beta.3']);
    expect(await whatsNewToShow(db, '1.0.0-beta.3', md), isEmpty, reason: 'once only');
  });

  test('skipped versions all show, newest first', () async {
    await db.setPref('whats_new_seen', '1.0.0-beta.1');
    expect([for (final x in await whatsNewToShow(db, '1.0.0-beta.3', md)) x.version], ['1.0.0-beta.3', '1.0.0-beta.2']);
    expect(await db.getPref('whats_new_seen'), '1.0.0-beta.3');
  });

  test('a version with no section shows nothing and is remembered', () async {
    await db.setPref('whats_new_seen', '1.0.0-beta.3');
    expect(await whatsNewToShow(db, '1.0.0-beta.4', md), isEmpty);
    expect(await db.getPref('whats_new_seen'), '1.0.0-beta.4');
  });
}

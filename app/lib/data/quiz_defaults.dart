import 'dart:convert';

import 'db.dart';

/// What New quiz starts from: the settings of the last quiz made on this phone (spec 2026-12-15). [keyMethod] is
/// `typeIn`, `scan` or `later`; [points] is the section's Points each, null for 1; [paper] is null when stored before
/// 1.2.0, and New quiz then starts from Settings' paper.
typedef QuizDefaults = ({List<int> classIds, int passPercent, String keyMethod, int digits, int perPage, num? points, String? paper});

const _pref = 'last_quiz_settings';

/// The last quiz's settings, without classes deleted since; null when none is stored or the stored value is damaged.
Future<QuizDefaults?> loadQuizDefaults(AppDb db) async {
  final raw = await db.getPref(_pref);
  if (raw == null) return null;
  try {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    if (!const {'typeIn', 'scan', 'later'}.contains(m['keyMethod'])) return null;
    final alive = {for (final c in await db.allClassLists()) c.id};
    return (
      classIds: [for (final id in (m['classIds'] as List).cast<int>()) if (alive.contains(id)) id],
      passPercent: m['passPercent'] as int,
      keyMethod: m['keyMethod'] as String,
      digits: m['digits'] as int,
      perPage: m['perPage'] as int,
      points: m['points'] as num?,
      paper: m['paper'] as String?,
    );
  } catch (_) {
    return null; // a damaged value starts New quiz from the plain defaults, never stops it
  }
}

Future<void> saveQuizDefaults(AppDb db, QuizDefaults d) => db.setPref(
    _pref,
    jsonEncode({
      'classIds': d.classIds,
      'passPercent': d.passPercent,
      'keyMethod': d.keyMethod,
      'digits': d.digits,
      'perPage': d.perPage,
      'points': d.points,
      'paper': d.paper,
    }));

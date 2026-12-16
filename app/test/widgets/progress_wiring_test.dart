import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every slow step shows the progress bar (spec 2026-12-15): the bar itself is tested in progress_test.dart; this
/// pins which waits use it, since a real PDF or file read cannot be slowed down in a widget test.
void main() {
  for (final (file, label) in [
    ('lib/screens/quiz_screen.dart', 'Making the sheets…'),
    ('lib/screens/key_screen.dart', 'Making the answer key…'),
    ('lib/screens/student_report_screen.dart', 'Making the report card…'),
    ('lib/screens/import_guide_screen.dart', 'Reading the class list…'),
    ('lib/screens/edit_quiz_screen.dart', 'Saving…'),
    ('lib/screens/new_quiz_screen.dart', 'Making the quiz…'),
    ('lib/screens/new_class_screen.dart', 'Saving the class…'),
  ]) {
    test('$file shows "$label"', () {
      expect(File(file).readAsStringSync(), contains("'$label', ()"));
    });
  }
}

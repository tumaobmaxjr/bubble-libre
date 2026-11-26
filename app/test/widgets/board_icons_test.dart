import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every board icon paints', (tester) async {
    final all = {
      'chevronLeft': BoardIcons.chevronLeft, 'chevronRight': BoardIcons.chevronRight, 'close': BoardIcons.close, 'scan': BoardIcons.scan,
      'key': BoardIcons.key, 'choices': BoardIcons.choices, 'gear': BoardIcons.gear, 'torch': BoardIcons.torch, 'flag': BoardIcons.flag,
      'circleCheck': BoardIcons.circleCheck, 'doc': BoardIcons.doc, 'people': BoardIcons.people, 'list': BoardIcons.list,
      'search': BoardIcons.search, 'pencil': BoardIcons.pencil, 'trash': BoardIcons.trash, 'plus': BoardIcons.plus, 'check': BoardIcons.check,
      'arrowRight': BoardIcons.arrowRight, 'halfCircle': BoardIcons.halfCircle, 'dashedCircle': BoardIcons.dashedCircle,
      'calendar': BoardIcons.calendar, 'bars': BoardIcons.bars, 'more': BoardIcons.more, 'export': BoardIcons.export,
      'eyeOff': BoardIcons.eyeOff, 'printer': BoardIcons.printer,
    };
    for (final e in all.entries) {
      await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: IconTheme(data: const IconThemeData(color: Colors.black), child: e.value())));
      final ex = tester.takeException();
      expect(ex, isNull, reason: e.key);
    }
  });
}

import 'package:flutter/material.dart';

import '../data/quiz_data.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'page.dart';

/// One change the teacher is about to save. [warn] is one that costs them something (red).
typedef ChangeRow = ({String title, String note, bool warn, BoardIcon icon});

/// "Save these changes?" for Edit quiz: a row per change, then Keep editing or Save. True to save.
Future<bool> showSaveChangesSheet(
  BuildContext context, {
  required String quizName,
  required int sheets,
  required List<ChangeRow> rows,
  required String action,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final p = context.palette;
        final stacked = largeText(context);
        Widget row(ChangeRow r, {required bool first}) => Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.hairline), bottom: first && rows.length == 1 || rows.last == r ? BorderSide(color: p.hairline) : BorderSide.none),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                  child: r.icon(size: 20, color: r.warn ? p.red : p.ink),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    // The font has no arrow: it is drawn, so a phone never shows an empty box.
                    Text.rich(
                      TextSpan(children: [
                        for (final (i, part) in r.title.split(' → ').indexed) ...[
                          if (i > 0)
                            WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: BoardIcons.arrowRight(size: 16, color: p.ink))),
                          TextSpan(text: part),
                        ]
                      ]),
                      semanticsLabel: r.title.replaceAll('→', 'to'),
                      style: sheetText(16, weight: FontWeight.w700, color: p.ink),
                    ),
                    Text(r.note, style: sheetText(13, color: r.warn ? p.red : p.muted).copyWith(height: 1.4)),
                  ]),
                ),
              ]),
            );
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: SheetHandle()),
              Text('Save these changes?', style: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24)),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 14),
                child: Text(sheets == 0 ? quizName : '$quizName · ${plural(sheets, 'sheet')} already scanned', style: sheetText(14, color: p.muted)),
              ),
              for (final (i, r) in rows.indexed) row(r, first: i == 0),
              Padding(
                padding: const EdgeInsets.only(top: 20),
                // Side by side as the board draws it; stacked when large text leaves the words too little room.
                child: Flex(
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: stacked ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
                  spacing: 10,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 52), padding: const EdgeInsets.symmetric(horizontal: 18), textStyle: sheetText(16, weight: FontWeight.w700)),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep editing'),
                    ),
                    () {
                      final save = FilledButton(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 52), padding: const EdgeInsets.symmetric(horizontal: 18), textStyle: sheetText(16, weight: FontWeight.w700)),
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(action, textAlign: TextAlign.center),
                      );
                      return stacked ? save : Expanded(child: save);
                    }(),
                ]),
              ),
            ]),
          ),
        );
      },
    ) ??
    false;

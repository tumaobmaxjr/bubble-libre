import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../screens/scan_screen.dart';
import '../theme.dart';
import 'board_icons.dart';

/// Which tab the first screen shows: Quizzes (0) or Classes (1).
class HomeTab extends Notifier<int> {
  @override
  int build() => 0;
  void set(int tab) => state = tab;
}

final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

var _opening = false; // a second tap while the first is still looking must not open a second scanner

/// The any-quiz scanner, which asks for the quiz and class; with no quiz yet, says to make one.
Future<void> openScanner(BuildContext context, AppDb db) async {
  if (_opening) return;
  _opening = true;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    if ((await db.allQuizzes()).isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Make a quiz first, then scan its sheets.')));
      return;
    }
    navigator.push(MaterialPageRoute(builder: (_) => const ScanScreen()));
  } finally {
    _opening = false;
  }
}

/// The bottom bar: Quizzes, Scan (opens the any-quiz scanner) and Classes. On a pushed screen a tab
/// goes back to the first screen and shows that tab. [selected] is the tab that is open (null for none).
class AppBottomBar extends ConsumerStatefulWidget {
  const AppBottomBar({super.key, this.selected});

  final int? selected;

  @override
  ConsumerState<AppBottomBar> createState() => _AppBottomBarState();
}

class _AppBottomBarState extends ConsumerState<AppBottomBar> {
  static final _tabs = [('Quizzes', BoardIcons.doc), ('Classes', BoardIcons.people)];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = max(20.0, MediaQuery.paddingOf(context).bottom);
    // All three labels clamp alike, so they stay on one baseline.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    TextStyle labelStyle(FontWeight weight, Color color) =>
        sheetText(11, weight: weight, color: color).copyWith(height: 1.2);
    return Container(
      key: const Key('tab-bar'),
      // 64, or more when bigger text needs it: border 1, icon slot 48, gap 1, label
      height: max(64.0, 50 + scaler.scale(11) * 1.2) + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
      child: Row(children: [
        for (final (i, (label, icon)) in _tabs.indexed) ...[
          if (i == 1)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 1, children: [
                // 48 tapped, 44 drawn, so the label sits 3 below the disc as on the board
                SizedBox(
                  height: 48,
                  child: Center(
                    child: IconButton.filled(
                      key: const Key('scan-button'),
                      tooltip: 'Scan',
                      style: IconButton.styleFrom(
                          fixedSize: const Size(44, 44),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.padded,
                          backgroundColor: p.ink,
                          foregroundColor: context.scanGlyph),
                      icon: BoardIcons.scan(size: 28, stroke: 2.2),
                      onPressed: () => openScanner(context, ref.read(dbProvider)),
                    ),
                  ),
                ),
                ExcludeSemantics(
                  child: Text('Scan', textScaler: scaler, style: labelStyle(FontWeight.w800, p.ink)),
                ),
              ]),
            ),
          Expanded(
            child: MergeSemantics(
              child: InkWell(
                onTap: () {
                  ref.read(homeTabProvider.notifier).set(i);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                child: Semantics(
                  button: true,
                  selected: i == widget.selected,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 1, children: [
                    // the disc's slot, so the labels line up; 2 below the icon like below the disc
                    Container(
                      height: 48,
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.only(bottom: 2),
                      child: icon(size: 24, color: i == widget.selected ? p.ink : p.muted),
                    ),
                    Text(label,
                        maxLines: 1,
                        textScaler: scaler,
                        style: labelStyle(i == widget.selected ? FontWeight.w800 : FontWeight.w700, i == widget.selected ? p.ink : p.muted)),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

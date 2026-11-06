import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../theme.dart';
import 'class_lists_screen.dart';
import 'quizzes_screen.dart';
import 'scan_screen.dart';

/// The bottom bar: Quizzes, Scan (opens the any-quiz scanner) and Classes. Pushed screens cover the bar.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  var _tab = 0;

  static const _tabs = [
    ('Quizzes', Icons.article_outlined),
    ('Classes', Icons.groups_outlined),
  ];

  var _opening = false; // a second tap while the first is still looking must not open a second scanner

  Future<void> _scan() async {
    if (_opening) return;
    _opening = true;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      if ((await ref.read(dbProvider).allQuizzes()).isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('Make a quiz first, then scan its sheets.')));
        return;
      }
      navigator.push(MaterialPageRoute(builder: (_) => const ScanScreen()));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = max(20.0, MediaQuery.paddingOf(context).bottom);
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [QuizzesScreen(), ClassListsScreen()]),
      bottomNavigationBar: Container(
        key: const Key('tab-bar'),
        height: 64 + bottom,
        padding: EdgeInsets.only(bottom: bottom),
        decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
        child: Row(children: [
          for (final (i, (label, icon)) in _tabs.indexed) ...[
            if (i == 1)
              Expanded(
                child: Center(
                  child: IconButton.filled(
                    key: const Key('scan-button'),
                    tooltip: 'Scan',
                    iconSize: 28,
                    style: IconButton.styleFrom(fixedSize: const Size(56, 56), backgroundColor: p.ink, foregroundColor: p.paper),
                    icon: const Icon(Icons.document_scanner_outlined),
                    onPressed: _scan,
                  ),
                ),
              ),
            Expanded(
              child: MergeSemantics(
                child: InkWell(
                  onTap: () => setState(() => _tab = i),
                  child: Semantics(
                    button: true,
                    selected: i == _tab,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 3, children: [
                      Icon(icon, size: 24, color: i == _tab ? p.ink : p.muted),
                      Text(label,
                          maxLines: 1,
                          style: sheetText(11, weight: i == _tab ? FontWeight.w800 : FontWeight.w700, color: i == _tab ? p.ink : p.muted)),
                    ]),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

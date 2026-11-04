import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'class_lists_screen.dart';
import 'quizzes_screen.dart';
import 'settings_screen.dart';

/// The app's bottom tabs: Quizzes, Classes, Settings. Pushed screens cover the bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _tab = 0;

  static const _tabs = [
    ('Quizzes', Icons.article_outlined),
    ('Classes', Icons.groups_outlined),
    ('Settings', Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = max(20.0, MediaQuery.paddingOf(context).bottom);
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [QuizzesScreen(), ClassListsScreen(), SettingsScreen()]),
      bottomNavigationBar: Container(
        key: const Key('tab-bar'),
        height: 64 + bottom,
        padding: EdgeInsets.only(bottom: bottom),
        decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
        child: Row(children: [
          for (final (i, (label, icon)) in _tabs.indexed)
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
        ]),
      ),
    );
  }
}

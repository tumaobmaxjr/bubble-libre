import 'package:flutter/material.dart';

import '../theme.dart';

/// Set A | Set B | Set C, underlined (owner, 2026-12-18: slim, an asterisk where a key is needed).
class SetTabs extends StatelessWidget {
  const SetTabs({super.key, required this.letters, required this.selected, required this.onChanged, this.needsKey = const {}});
  final List<String> letters;
  final String selected;
  final Set<String> needsKey;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Row(children: [
        for (final l in letters)
          Expanded(
            child: Semantics(
              button: true,
              selected: l == selected,
              label: 'Set $l${needsKey.contains(l) ? ', needs a key' : ''}',
              excludeSemantics: true,
              onTap: () => onChanged(l),
              child: InkWell(
                onTap: () => onChanged(l),
                child: SizedBox(
                  height: 48,
                  child: Column(children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: 'Set $l', style: sheetText(15, weight: l == selected ? FontWeight.w800 : FontWeight.w600, color: l == selected ? p.ink : p.muted)),
                          if (needsKey.contains(l)) TextSpan(text: ' *', style: sheetText(16, weight: FontWeight.w800, color: p.red)),
                        ])),
                      ),
                    ),
                    Container(height: 2.5, margin: const EdgeInsets.symmetric(horizontal: 16), color: l == selected ? p.ink : Colors.transparent),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

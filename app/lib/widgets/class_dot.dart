import 'package:flutter/material.dart';

import '../data/db.dart';
import '../theme.dart';

const classPalette = {
  'Moss': '#3E8E5E',
  'Sky': '#3A7BD5',
  'Violet': '#6E5BD0',
  'Cyan': '#2A9FC0',
  'Plum': '#8E57B5',
  'Teal': '#1F8F8F',
  'Brown': '#7B5A43',
  'Olive': '#7A8B2E',
  'Navy': '#2E4A7A',
  'Slate': '#6B7480',
};

/// The class's colour as #RRGGBB: the stored one, else a pick by id, which never changes. A bad stored
/// value (a backup can hold anything) counts as none.
String classHex(ClassList c) {
  final stored = c.color;
  return stored != null && isClassColor(stored) ? stored : classPalette.values.elementAt(c.id % classPalette.length);
}

Color hexColor(String hex) => Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

Color classColor(ClassList c) => hexColor(classHex(c));

/// Tells classes apart at a glance. Always put the class name beside it: the colour alone means nothing.
class ClassDot extends StatelessWidget {
  const ClassDot(this.c, {super.key, this.size = 10});
  final ClassList c;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = classColor(c);
    // a dark dot on the dark page (Navy, Brown) gets a 1 px ring, so it doesn't vanish
    final ring = Theme.of(context).brightness == Brightness.dark && color.computeLuminance() < .13;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: ring ? Border.all(color: context.palette.outline) : null),
    );
  }
}

/// A class name without its leading "Grade 8 ", for rows where the dot and a short name are enough.
String shortClassName(String name) => name.replaceFirst(RegExp(r'^Grade \d+ '), '');

/// The dots of several classes, overlapping. Decoration only: put the names or a count beside it.
class ClassDots extends StatelessWidget {
  const ClassDots(this.classes, {super.key});
  final List<ClassList> classes;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final c in classes)
            // a 2 px ring in the page colour, each dot 2 over the one before it (8 apart)
            Align(
              widthFactor: 8 / 14,
              alignment: Alignment.centerLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2)),
                child: ClassDot(c),
              ),
            ),
        ]),
      );
}

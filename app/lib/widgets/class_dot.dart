import 'package:flutter/material.dart';

import '../data/db.dart';

const classPalette = {
  'Moss': '#3E8E5E',
  'Sky': '#3A7BD5',
  'Clay': '#D0663B',
  'Amber': '#C99A1E',
  'Plum': '#8E57B5',
  'Teal': '#1F8F8F',
  'Rose': '#CC4F7A',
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
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: classColor(c), shape: BoxShape.circle),
      );
}

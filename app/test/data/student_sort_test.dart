import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _S = ({String? name, num? score});

const List<_S> _students = [
  (name: 'Ana Reyes', score: 90),
  (name: 'Dela Cruz, Ben', score: null), // To check, Not scanned, Excused: no score
  (name: null, score: null), // not on the list
  (name: 'Cy Lim', score: 40),
  (name: 'Ben Abad', score: 40),
  (name: 'Eve Zed', score: 0), // Missed
];

List<String> _order(ColumnSort sort) => [for (final s in sortStudents(_students, sort, (s) => s)) s.name ?? '?'];

void main() {
  test('Student up: by last name, a row with no name last', () {
    expect(_order((scoreOf: null, down: false)), ['Ben Abad', 'Dela Cruz, Ben', 'Cy Lim', 'Ana Reyes', 'Eve Zed', '?']);
  });

  test('Student down: Z to A, a row with no name still last', () {
    expect(_order((scoreOf: null, down: true)), ['Eve Zed', 'Ana Reyes', 'Cy Lim', 'Dela Cruz, Ben', 'Ben Abad', '?']);
  });

  test('a score up: lowest first (Missed is 0), ties by No., rows with no score last in No. order', () {
    expect(_order((scoreOf: 1, down: false)), ['Eve Zed', 'Ben Abad', 'Cy Lim', 'Ana Reyes', 'Dela Cruz, Ben', '?']);
  });

  test('a score down: highest first; ties and rows with no score keep No. order', () {
    expect(_order((scoreOf: 1, down: true)), ['Ana Reyes', 'Ben Abad', 'Cy Lim', 'Eve Zed', 'Dela Cruz, Ben', '?']);
  });
}

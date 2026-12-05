import 'package:bubblelibre/data/class_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _S = ({String? name, String id, num? score});

const List<_S> _students = [
  (name: 'Ana Reyes', id: '004217', score: 90),
  (name: 'Dela Cruz, Ben', id: '4', score: null),
  (name: null, id: '', score: null),
  (name: 'Cy Lim', id: '10', score: 40),
  (name: 'Ben Abad', id: '9', score: 40),
];

List<String> _order(StudentSort sort) => [for (final s in sortStudents(_students, sort, (s) => s)) s.name ?? '?'];

void main() {
  test('by last name; a sheet with no student comes last', () {
    expect(_order(StudentSort.lastName), ['Ben Abad', 'Dela Cruz, Ben', 'Cy Lim', 'Ana Reyes', '?']);
  });

  test('by first name, then last name', () {
    expect(_order(StudentSort.firstName), ['Ana Reyes', 'Ben Abad', 'Dela Cruz, Ben', 'Cy Lim', '?']);
  });

  test('by Student ID, lowest first, as numbers; no ID comes last', () {
    expect(_order(StudentSort.id), ['Dela Cruz, Ben', 'Ben Abad', 'Cy Lim', 'Ana Reyes', '?']);
  });

  test('by score, lowest first; ties by last name; no score comes last', () {
    expect(_order(StudentSort.score), ['Ben Abad', 'Cy Lim', 'Ana Reyes', 'Dela Cruz, Ben', '?']);
  });

  test('the sort sheet names what each sort reads', () {
    expect(surname('Ana Reyes'), 'Reyes');
    expect(givenName('Ana Reyes'), 'Ana');
    expect(givenName('Dela Cruz, Maria Fe'), 'Maria Fe');
    expect(givenName('Prince'), 'Prince');
  });
}

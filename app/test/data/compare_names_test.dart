import 'package:bubblelibre/data/db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('digit runs go by value', () {
    expect(compareNames('Grade 7', 'Grade 10'), isNegative);
    expect(compareNames('Quiz 10', 'Quiz 2'), isPositive);
    expect(compareNames('Grade 7 Rizal', 'Grade 10 Dona Nunez'), isNegative);
    expect(compareNames('10-2', '10-10'), isNegative);
  });

  test('case and accents are folded, as before', () {
    expect(compareNames('a', 'A'), 0);
    expect(compareNames('Nuñez', 'nunez'), 0);
    expect(compareNames('Ángel', 'Zoe'), isNegative);
  });

  test('equal numbers spelled differently still have one order', () {
    expect(compareNames('Grade 07', 'Grade 7'), isNegative);
    expect(compareNames('Grade 7', 'Grade 07'), isPositive);
    expect(compareNames('Grade 07', 'Grade 8'), isNegative);
    expect(compareNames('Grade 07 B', 'Grade 7 A'), isPositive);
  });

  test('empty and long', () {
    expect(compareNames('', ''), 0);
    expect(compareNames('', 'a'), isNegative);
    expect(compareNames('1', ''), isPositive);
    expect(compareNames('9' * 30, '1${'0' * 30}'), isNegative);
  });
}

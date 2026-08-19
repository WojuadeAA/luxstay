import 'package:flutter_test/flutter_test.dart';
import 'package:luxstay/features/search/domain/stay_date.dart';

void main() {
  test('next() rolls over months and leap days', () {
    expect(StayDate(2026, 8, 31).next(), StayDate(2026, 9, 1));
    expect(StayDate(2026, 12, 31).next(), StayDate(2027, 1, 1));
    expect(StayDate(2028, 2, 28).next(), StayDate(2028, 2, 29)); // leap year
    expect(StayDate(2026, 2, 28).next(), StayDate(2026, 3, 1));
  });

  test('range is half-open — checkout day excluded', () {
    expect(
      StayDate.range(StayDate(2026, 8, 21), StayDate(2026, 8, 24)),
      [StayDate(2026, 8, 21), StayDate(2026, 8, 22), StayDate(2026, 8, 23)],
    );
  });

  test('range of a zero-night stay is empty', () {
    expect(
      StayDate.range(StayDate(2026, 8, 21), StayDate(2026, 8, 21)),
      isEmpty,
    );
  });

  test('ordering compares calendar-wise, not lexically', () {
    expect(StayDate(2026, 9, 1) > StayDate(2026, 8, 31), isTrue);
    expect(StayDate(2026, 8, 9) < StayDate(2026, 8, 10), isTrue);
    expect(StayDate(2026, 8, 21) >= StayDate(2026, 8, 21), isTrue);
  });

  test('parses and renders ISO', () {
    expect(StayDate.parse('2026-08-21'), StayDate(2026, 8, 21));
    expect(StayDate(2026, 8, 21).toString(), '2026-08-21');
  });

  test('rejects malformed input loudly', () {
    // Internal data, not page input: fail fast rather than return null.
    expect(() => StayDate.parse('21/08/2026'), throwsFormatException);
  });
}

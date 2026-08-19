import 'package:flutter/foundation.dart';

/// A calendar date in the property's own local sense — not an instant.
///
/// This distinction is the first thing that bites in hospitality. A guest
/// arriving on the 21st arrives on the 21st *in Lagos*, whether they booked
/// from Berlin at 23:00 or from Los Angeles at 06:00. Modelling that as a
/// `DateTime` invites the whole timezone/DST family of bugs: a stay that gains
/// or loses a night depending on where the phone is.
///
/// So: three integers, no clock, no offset, no arithmetic that can drift.
@immutable
class StayDate implements Comparable<StayDate> {
  const StayDate(this.year, this.month, this.day);

  /// Parses `YYYY-MM-DD`. Throws [FormatException] on anything else — this is
  /// internal fixture/API data, not untrusted page input, so failing loudly is
  /// correct here. Contrast with `BridgeEnvelope.tryParse`.
  factory StayDate.parse(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) throw FormatException('not a YYYY-MM-DD date', iso);
    return StayDate(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  final int year;
  final int month;
  final int day;

  /// The next calendar day. `DateTime` does the month/year/leap-day rollover;
  /// it is used and discarded, never stored.
  StayDate next() {
    final d = DateTime(year, month, day + 1);
    return StayDate(d.year, d.month, d.day);
  }

  /// Every date from [from] up to but **not including** [toExclusive].
  ///
  /// Half-open on purpose: it is the same shape as a hotel stay. A 21st→23rd
  /// booking occupies the nights of the 21st and 22nd. Checkout day is not a
  /// night you pay for.
  static List<StayDate> range(StayDate from, StayDate toExclusive) {
    final out = <StayDate>[];
    var cursor = from;
    while (cursor < toExclusive) {
      out.add(cursor);
      cursor = cursor.next();
    }
    return out;
  }

  @override
  int compareTo(StayDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  bool operator <(StayDate other) => compareTo(other) < 0;
  bool operator <=(StayDate other) => compareTo(other) <= 0;
  bool operator >(StayDate other) => compareTo(other) > 0;
  bool operator >=(StayDate other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is StayDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

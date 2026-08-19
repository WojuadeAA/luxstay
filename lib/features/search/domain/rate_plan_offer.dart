import 'package:flutter/foundation.dart';

import 'stay_date.dart';

/// One priced night of a stay.
@immutable
class NightlyRate {
  const NightlyRate({required this.date, required this.amountMinor});

  final StayDate date;
  final int amountMinor;

  @override
  bool operator ==(Object other) =>
      other is NightlyRate &&
      other.date == date &&
      other.amountMinor == amountMinor;

  @override
  int get hashCode => Object.hash(date, amountMinor);

  @override
  String toString() => '$date: $amountMinor';
}

/// A sellable combination of room type and rate plan for a specific stay.
///
/// Carries the per-night breakdown rather than just a total, because that is
/// what the guest is shown and what a rate-change comparison later diffs
/// against. The total is **the sum of the nights**, which is why hotel prices
/// never divide evenly.
///
/// Deliberately carries no `quoteId` or `expiresAt`. Quote identity is about
/// *this lookup at this moment* — a repository concern, stamped in slice 3.
/// Keeping it out means `searchOffers` needs no clock and no id source, and a
/// pure function is easier to defend than an injected clock.
@immutable
class RatePlanOffer {
  const RatePlanOffer({
    required this.roomTypeId,
    required this.ratePlanId,
    required this.nights,
  });

  final String roomTypeId;
  final String ratePlanId;
  final List<NightlyRate> nights;

  int get totalMinor =>
      nights.fold(0, (sum, night) => sum + night.amountMinor);

  int get nightCount => nights.length;

  @override
  bool operator ==(Object other) =>
      other is RatePlanOffer &&
      other.roomTypeId == roomTypeId &&
      other.ratePlanId == ratePlanId &&
      listEquals(other.nights, nights);

  @override
  int get hashCode => Object.hash(roomTypeId, ratePlanId, Object.hashAll(nights));

  @override
  String toString() =>
      'RatePlanOffer($roomTypeId/$ratePlanId, $nightCount nights, $totalMinor)';
}

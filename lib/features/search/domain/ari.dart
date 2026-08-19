import 'package:flutter/foundation.dart';

import 'stay_date.dart';

/// Availability, Rates and Inventory — the grid a CRS actually stores.
///
/// Not "a room has a price". Three independent layers over
/// **room type × rate plan × date**, which is why a stay has to be *evaluated*
/// rather than looked up. DECISIONS.md §7.
///
/// Money is in **minor units** (cents) as `int` throughout. Doubles and money
/// do not belong in the same program.

/// A sellable physical room category.
@immutable
class RoomType {
  const RoomType({
    required this.id,
    required this.name,
    required this.maxOccupancy,
  });

  final String id;
  final String name;

  /// Gates capacity only. Price is flat per room in this build — occupancy-based
  /// pricing is real and deliberately out of scope. DECISIONS.md §7.
  final int maxOccupancy;
}

/// A pricing product. Same physical room, different commercial terms —
/// BAR (Best Available Rate), advance-purchase non-refundable, member, corporate.
@immutable
class RatePlan {
  const RatePlan({
    required this.id,
    required this.name,
    this.refundable = true,
  });

  final String id;
  final String name;
  final bool refundable;
}

/// The amount for one room type, on one rate plan, for one night.
@immutable
class DailyRate {
  const DailyRate({
    required this.roomTypeId,
    required this.ratePlanId,
    required this.date,
    required this.amountMinor,
  });

  final String roomTypeId;
  final String ratePlanId;
  final StayDate date;
  final int amountMinor;
}

/// How many rooms of this type remain sellable that night.
@immutable
class Inventory {
  const Inventory({
    required this.roomTypeId,
    required this.date,
    required this.count,
  });

  final String roomTypeId;
  final StayDate date;
  final int count;
}

/// Selling rules for a night.
///
/// [ratePlanId] is nullable: a null restriction applies to the whole room type
/// (a hotel closing out a room category), a non-null one only to that rate plan.
/// Both can exist for the same night, in which case the stricter wins — see
/// [AriGrid.restrictionFor].
@immutable
class Restriction {
  const Restriction({
    required this.roomTypeId,
    required this.date,
    this.ratePlanId,
    this.stopSell = false,
    this.closedToArrival = false,
    this.closedToDeparture = false,
    this.minLos,
    this.maxLos,
  });

  static const Restriction none = Restriction(roomTypeId: '', date: StayDate(0, 1, 1));

  final String roomTypeId;
  final StayDate date;
  final String? ratePlanId;

  /// Not sellable at all this night.
  final bool stopSell;

  /// A stay may not *begin* on this date. (Common on the night before a
  /// high-demand weekend: the hotel wants the whole weekend, not a one-nighter.)
  final bool closedToArrival;

  /// A stay may not *end* on this date.
  final bool closedToDeparture;

  /// Minimum / maximum length of stay, in nights.
  final int? minLos;
  final int? maxLos;

  /// Stricter of the two, field by field. Used to fold a room-level restriction
  /// together with a rate-plan-level one.
  Restriction mergeWith(Restriction other) => Restriction(
        roomTypeId: roomTypeId,
        date: date,
        ratePlanId: ratePlanId ?? other.ratePlanId,
        stopSell: stopSell || other.stopSell,
        closedToArrival: closedToArrival || other.closedToArrival,
        closedToDeparture: closedToDeparture || other.closedToDeparture,
        minLos: _maxOfNullable(minLos, other.minLos),
        maxLos: _minOfNullable(maxLos, other.maxLos),
      );

  static int? _maxOfNullable(int? a, int? b) =>
      a == null ? b : (b == null ? a : (a > b ? a : b));

  static int? _minOfNullable(int? a, int? b) =>
      a == null ? b : (b == null ? a : (a < b ? a : b));
}

/// An indexed snapshot of one property's ARI.
///
/// Lookups are O(1) so the evaluation in `searchOffers` reads as domain rules
/// rather than as list scanning.
class AriGrid {
  AriGrid({
    required this.propertyId,
    required this.roomTypes,
    required this.ratePlans,
    required List<DailyRate> rates,
    required List<Inventory> inventory,
    List<Restriction> restrictions = const [],
  }) {
    for (final r in rates) {
      _rates['${r.roomTypeId}|${r.ratePlanId}|${r.date}'] = r;
    }
    for (final i in inventory) {
      _inventory['${i.roomTypeId}|${i.date}'] = i;
    }
    for (final r in restrictions) {
      final key = r.ratePlanId == null
          ? '${r.roomTypeId}|${r.date}'
          : '${r.roomTypeId}|${r.ratePlanId}|${r.date}';
      final bucket = r.ratePlanId == null ? _roomRestrictions : _planRestrictions;
      bucket[key] = bucket.containsKey(key) ? bucket[key]!.mergeWith(r) : r;
    }
  }

  final String propertyId;
  final List<RoomType> roomTypes;
  final List<RatePlan> ratePlans;

  final Map<String, DailyRate> _rates = {};
  final Map<String, Inventory> _inventory = {};
  final Map<String, Restriction> _roomRestrictions = {};
  final Map<String, Restriction> _planRestrictions = {};

  /// The nightly amount, or null if the grid has no rate for that night.
  ///
  /// A gap is not free — it means not sellable. There is no price, so there is
  /// no offer.
  int? rateMinor(String roomTypeId, String ratePlanId, StayDate date) =>
      _rates['$roomTypeId|$ratePlanId|$date']?.amountMinor;

  /// Rooms remaining that night. Missing means none.
  int inventoryCount(String roomTypeId, StayDate date) =>
      _inventory['$roomTypeId|$date']?.count ?? 0;

  /// Room-level and rate-plan-level rules folded together, stricter winning.
  /// Always returns something — [Restriction.none] when the night is unrestricted.
  Restriction restrictionFor(String roomTypeId, String ratePlanId, StayDate date) {
    final room = _roomRestrictions['$roomTypeId|$date'];
    final plan = _planRestrictions['$roomTypeId|$ratePlanId|$date'];
    if (room == null && plan == null) return Restriction.none;
    if (room == null) return plan!;
    if (plan == null) return room;
    return room.mergeWith(plan);
  }
}

import 'package:luxstay/features/search/domain/ari.dart';
import 'package:luxstay/features/search/domain/stay_date.dart';

/// August 2026, so cases read as `d(21)` rather than a date literal.
StayDate d(int day) => StayDate(2026, 8, day);

/// Builds ARI grids declaratively, so each test case shows only what it changes.
///
/// The point of a fixture builder here is that these tests are the spec: if a
/// case takes twenty lines of setup, nobody reads it and the edge case may as
/// well not be covered.
class GridBuilder {
  final _roomTypes = <RoomType>[];
  final _ratePlans = <RatePlan>[];
  final _rates = <DailyRate>[];
  final _inventory = <Inventory>[];
  final _restrictions = <Restriction>[];

  GridBuilder roomType(String id, {int maxOccupancy = 2}) {
    _roomTypes.add(RoomType(id: id, name: id, maxOccupancy: maxOccupancy));
    return this;
  }

  GridBuilder ratePlan(String id, {bool refundable = true}) {
    _ratePlans.add(RatePlan(id: id, name: id, refundable: refundable));
    return this;
  }

  /// A flat rate across [nights] consecutive dates starting at [from].
  GridBuilder rate(
    String roomTypeId,
    String ratePlanId, {
    required StayDate from,
    int nights = 1,
    required int amountMinor,
  }) {
    var date = from;
    for (var i = 0; i < nights; i++) {
      _rates.add(DailyRate(
        roomTypeId: roomTypeId,
        ratePlanId: ratePlanId,
        date: date,
        amountMinor: amountMinor,
      ));
      date = date.next();
    }
    return this;
  }

  /// Overrides one night's rate. Later entries win over earlier ranges.
  GridBuilder rateOn(
    String roomTypeId,
    String ratePlanId,
    StayDate date,
    int amountMinor,
  ) =>
      rate(roomTypeId, ratePlanId, from: date, amountMinor: amountMinor);

  GridBuilder inventory(
    String roomTypeId, {
    required StayDate from,
    int nights = 1,
    int count = 5,
  }) {
    var date = from;
    for (var i = 0; i < nights; i++) {
      _inventory.add(
        Inventory(roomTypeId: roomTypeId, date: date, count: count),
      );
      date = date.next();
    }
    return this;
  }

  GridBuilder inventoryOn(String roomTypeId, StayDate date, int count) =>
      inventory(roomTypeId, from: date, count: count);

  /// Removes a night from the rate grid entirely — a hole, not a zero.
  GridBuilder withoutRate(String roomTypeId, String ratePlanId, StayDate date) {
    _rates.removeWhere((r) =>
        r.roomTypeId == roomTypeId &&
        r.ratePlanId == ratePlanId &&
        r.date == date);
    return this;
  }

  GridBuilder withoutInventory(String roomTypeId, StayDate date) {
    _inventory
        .removeWhere((i) => i.roomTypeId == roomTypeId && i.date == date);
    return this;
  }

  /// A restriction. Omit [ratePlanId] for a room-type-wide rule.
  GridBuilder restrict(
    String roomTypeId,
    StayDate date, {
    String? ratePlanId,
    bool stopSell = false,
    bool closedToArrival = false,
    bool closedToDeparture = false,
    int? minLos,
    int? maxLos,
  }) {
    _restrictions.add(Restriction(
      roomTypeId: roomTypeId,
      date: date,
      ratePlanId: ratePlanId,
      stopSell: stopSell,
      closedToArrival: closedToArrival,
      closedToDeparture: closedToDeparture,
      minLos: minLos,
      maxLos: maxLos,
    ));
    return this;
  }

  AriGrid build() => AriGrid(
        propertyId: 'lagos-001',
        roomTypes: List.unmodifiable(_roomTypes),
        ratePlans: List.unmodifiable(_ratePlans),
        rates: List.unmodifiable(_rates),
        inventory: List.unmodifiable(_inventory),
        restrictions: List.unmodifiable(_restrictions),
      );
}

/// One room type, one rate plan, $240 a night, three rooms left, 21–25 August.
/// Every test starts here and changes exactly one thing.
GridBuilder standardGrid() => GridBuilder()
    .roomType('dlx-king', maxOccupancy: 2)
    .ratePlan('BAR-NR')
    .rate('dlx-king', 'BAR-NR', from: d(21), nights: 5, amountMinor: 24000)
    .inventory('dlx-king', from: d(21), nights: 5, count: 3);

import 'package:flutter_test/flutter_test.dart';
import 'package:luxstay/features/search/domain/search_offers.dart';

import '../../../support/ari_fixtures.dart';

void main() {
  group('pricing', () {
    test('a three-night stay is priced and returned', () {
      final offers = searchOffers(
        grid: standardGrid().build(),
        checkIn: d(21),
        checkOut: d(24),
        guests: 2,
      );

      expect(offers, hasLength(1));
      expect(offers.single.roomTypeId, 'dlx-king');
      expect(offers.single.ratePlanId, 'BAR-NR');
      expect(offers.single.nightCount, 3);
      expect(offers.single.totalMinor, 72000);
    });

    test('the total is the sum of the nights, not a multiplication', () {
      // The case that catches `rate * nights`. Real hotel pricing moves by day —
      // weekends, events, demand — which is why totals never divide evenly.
      final grid = standardGrid()
          .rateOn('dlx-king', 'BAR-NR', d(22), 26000)
          .build();

      final offers = searchOffers(
        grid: grid,
        checkIn: d(21),
        checkOut: d(24),
        guests: 2,
      );

      expect(offers.single.totalMinor, 24000 + 26000 + 24000);
    });

    test('the checkout day is not a night anyone pays for', () {
      // 21st → 23rd occupies the nights of the 21st and 22nd. Whatever the grid
      // says about the 23rd's inventory is irrelevant.
      final grid = standardGrid().withoutInventory('dlx-king', d(23)).build();

      final offers = searchOffers(
        grid: grid,
        checkIn: d(21),
        checkOut: d(23),
        guests: 2,
      );

      expect(offers.single.nightCount, 2);
      expect(offers.single.totalMinor, 48000);
    });
  });

  group('every night must independently pass', () {
    test('one sold-out night kills the whole stay', () {
      final grid = standardGrid().inventoryOn('dlx-king', d(22), 0).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('one stop-sold night kills the whole stay', () {
      final grid =
          standardGrid().restrict('dlx-king', d(22), stopSell: true).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('a hole in the rate grid is not free — it is unsellable', () {
      final grid =
          standardGrid().withoutRate('dlx-king', 'BAR-NR', d(22)).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('a room-level stop-sell applies to every rate plan', () {
      final grid = standardGrid()
          .ratePlan('MEMBER')
          .rate('dlx-king', 'MEMBER', from: d(21), nights: 5, amountMinor: 20400)
          .restrict('dlx-king', d(22), stopSell: true) // no ratePlanId
          .build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });
  });

  group('closed to arrival', () {
    test('CTA on the arrival date blocks the stay', () {
      final grid = standardGrid()
          .restrict('dlx-king', d(21), closedToArrival: true)
          .build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('CTA on a later night is irrelevant — the guest is already in residence',
        () {
      final grid = standardGrid()
          .restrict('dlx-king', d(22), closedToArrival: true)
          .build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        hasLength(1),
      );
    });
  });

  group('closed to departure', () {
    test('CTD on the checkout date blocks the stay', () {
      // The checkout date is *not* one of the nights, so this restriction lives
      // outside the loop. Easiest bug in the function.
      final grid = standardGrid()
          .restrict('dlx-king', d(24), closedToDeparture: true)
          .build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('CTD on the arrival date is irrelevant', () {
      final grid = standardGrid()
          .restrict('dlx-king', d(21), closedToDeparture: true)
          .build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        hasLength(1),
      );
    });
  });

  group('length of stay, governed by the arrival night', () {
    test('a two-night stay fails a minLOS of three', () {
      final grid =
          standardGrid().restrict('dlx-king', d(21), minLos: 3).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(23),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('a three-night stay satisfies the same minLOS', () {
      final grid =
          standardGrid().restrict('dlx-king', d(21), minLos: 3).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        hasLength(1),
      );
    });

    test('a three-night stay fails a maxLOS of two', () {
      final grid =
          standardGrid().restrict('dlx-king', d(21), maxLos: 2).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        isEmpty,
      );
    });

    test('minLOS on a later night does not govern', () {
      // Arrival-night convention, chosen deliberately. Some systems apply LOS
      // per night; this build does not, and the test pins that down.
      final grid =
          standardGrid().restrict('dlx-king', d(22), minLos: 5).build();

      expect(
        searchOffers(
          grid: grid,
          checkIn: d(21),
          checkOut: d(24),
          guests: 2,
        ),
        hasLength(1),
      );
    });
  });

  group('occupancy gates capacity, not price', () {
    test('a party larger than the room is excluded', () {
      expect(
        searchOffers(
          grid: standardGrid().build(),
          checkIn: d(21),
          checkOut: d(24),
          guests: 3,
        ),
        isEmpty,
      );
    });

    test('a smaller party pays the same flat room rate', () {
      final two = searchOffers(
        grid: standardGrid().build(),
        checkIn: d(21),
        checkOut: d(24),
        guests: 2,
      );
      final one = searchOffers(
        grid: standardGrid().build(),
        checkIn: d(21),
        checkOut: d(24),
        guests: 1,
      );

      expect(one.single.totalMinor, two.single.totalMinor);
    });
  });

  group('results', () {
    test('multiple rate plans are returned cheapest first', () {
      final grid = standardGrid()
          .ratePlan('MEMBER')
          .rate('dlx-king', 'MEMBER', from: d(21), nights: 5, amountMinor: 20400)
          .build();

      final offers = searchOffers(
        grid: grid,
        checkIn: d(21),
        checkOut: d(24),
        guests: 2,
      );

      expect(offers.map((o) => o.ratePlanId), ['MEMBER', 'BAR-NR']);
      expect(offers.first.totalMinor, 61200);
      expect(offers.last.totalMinor, 72000);
    });

    test('an unsellable combination is absent, not an error', () {
      // MEMBER is stop-sold on one night; BAR-NR still sells.
      final grid = standardGrid()
          .ratePlan('MEMBER')
          .rate('dlx-king', 'MEMBER', from: d(21), nights: 5, amountMinor: 20400)
          .restrict('dlx-king', d(22), ratePlanId: 'MEMBER', stopSell: true)
          .build();

      final offers = searchOffers(
        grid: grid,
        checkIn: d(21),
        checkOut: d(24),
        guests: 2,
      );

      expect(offers.map((o) => o.ratePlanId), ['BAR-NR']);
    });
  });

  group('caller errors are loud', () {
    test('a zero-night stay throws', () {
      // Returning [] would hide the bug behind a plausible-looking empty result.
      expect(
        () => searchOffers(
          grid: standardGrid().build(),
          checkIn: d(21),
          checkOut: d(21),
          guests: 2,
        ),
        throwsArgumentError,
      );
    });

    test('a reversed stay throws', () {
      expect(
        () => searchOffers(
          grid: standardGrid().build(),
          checkIn: d(24),
          checkOut: d(21),
          guests: 2,
        ),
        throwsArgumentError,
      );
    });
  });
}

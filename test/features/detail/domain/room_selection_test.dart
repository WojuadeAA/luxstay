import 'package:flutter_test/flutter_test.dart';
import 'package:luxstay/features/detail/domain/room_selection.dart';

void main() {
  test('reads the two identifiers', () {
    final s = RoomSelection.tryFrom({'roomId': 'dlx-king', 'rateId': 'BAR-NR'});

    expect(s, const RoomSelection(roomId: 'dlx-king', rateId: 'BAR-NR'));
  });

  test('ignores money the page tries to hand us', () {
    // This test encodes a security decision, not a behaviour preference.
    //
    // The page is showing $240/night and it would be so convenient to just read
    // it off the message. But the WebView is untrusted: the page can be stale,
    // tampered with, or running someone else's script. Native takes the ids
    // back to the CRS and re-prices. DECISIONS.md §6.
    final tampered = RoomSelection.tryFrom({
      'roomId': 'dlx-king',
      'rateId': 'BAR-NR',
      'price': 1,
      'currency': 'USD',
      'total': 1,
    });

    final honest = RoomSelection.tryFrom({
      'roomId': 'dlx-king',
      'rateId': 'BAR-NR',
    });

    // Identical. There is no field for a price to land in.
    expect(tampered, honest);
  });

  group('rejects', () {
    const cases = <String, Map<String, Object?>>{
      'missing roomId': {'rateId': 'BAR-NR'},
      'missing rateId': {'roomId': 'dlx-king'},
      'empty roomId': {'roomId': '', 'rateId': 'BAR-NR'},
      'empty rateId': {'roomId': 'dlx-king', 'rateId': ''},
      'roomId as a number': {'roomId': 42, 'rateId': 'BAR-NR'},
      'rateId as a list': {
        'roomId': 'dlx-king',
        'rateId': <String>['BAR-NR'],
      },
      'empty payload': <String, Object?>{},
    };

    cases.forEach((name, payload) {
      test(name, () {
        expect(() => RoomSelection.tryFrom(payload), returnsNormally);
        expect(RoomSelection.tryFrom(payload), isNull, reason: name);
      });
    });
  });
}

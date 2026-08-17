import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luxstay/core/bridge/bridge_envelope.dart';

void main() {
  group('tryParse — well-formed input', () {
    test('parses v, id, type and payload', () {
      final e = BridgeEnvelope.tryParse(jsonEncode({
        'v': 1,
        'id': 'a3f2',
        'type': 'room.selected',
        'payload': {'roomId': 'dlx-king', 'rateId': 'BAR-NR'},
      }));

      expect(e, isNotNull);
      expect(e!.v, 1);
      expect(e.id, 'a3f2');
      expect(e.type, 'room.selected');
      expect(e.payload['roomId'], 'dlx-king');
    });

    test('a missing payload becomes an empty map', () {
      // Strict about what identifies a message; lenient about what it carries.
      final e = BridgeEnvelope.tryParse(
        jsonEncode({'v': 1, 'id': 'a3f2', 'type': 'auth.request'}),
      );

      expect(e, isNotNull);
      expect(e!.payload, isEmpty);
    });

    test('round-trips through toJson', () {
      const original = BridgeEnvelope(
        v: 1,
        id: 'a3f2',
        type: 'bridge.reply',
        payload: {'token': 'sess_abc'},
      );

      final parsed = BridgeEnvelope.tryParse(original.toJson());

      expect(parsed, isNotNull);
      expect(parsed!.v, original.v);
      expect(parsed.id, original.id);
      expect(parsed.type, original.type);
      expect(parsed.payload, original.payload);
    });
  });

  group('tryParse — hostile input returns null and never throws', () {
    // Every one of these is something a page can actually post: a truncated
    // message, a third-party script using the channel for its own purposes, a
    // CMS bug, or someone probing the bridge on purpose.
    const cases = <String, String>{
      'not JSON at all': 'definitely not json',
      'empty string': '',
      'JSON null': 'null',
      'a bare string': '"room.selected"',
      'a JSON array': '[1, 2, 3]',
      'missing v': '{"id":"a","type":"t"}',
      'missing id': '{"v":1,"type":"t"}',
      'missing type': '{"v":1,"id":"a"}',
      'v as a string': '{"v":"1","id":"a","type":"t"}',
      'v as a double': '{"v":1.5,"id":"a","type":"t"}',
      'id as a number': '{"v":1,"id":7,"type":"t"}',
      'type as an object': '{"v":1,"id":"a","type":{}}',
      'empty type': '{"v":1,"id":"a","type":""}',
      'payload as a list': '{"v":1,"id":"a","type":"t","payload":[]}',
      'payload as a string': '{"v":1,"id":"a","type":"t","payload":"nope"}',
    };

    cases.forEach((name, raw) {
      test(name, () {
        expect(() => BridgeEnvelope.tryParse(raw), returnsNormally);
        expect(BridgeEnvelope.tryParse(raw), isNull, reason: name);
      });
    });
  });
}

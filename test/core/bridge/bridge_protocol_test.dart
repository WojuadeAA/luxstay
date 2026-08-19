import 'package:flutter_test/flutter_test.dart';
import 'package:luxstay/core/bridge/bridge_protocol.dart';

import '../../support/fake_transport.dart';

void main() {
  late FakeTransport transport;
  late BridgeProtocol protocol;

  setUp(() {
    transport = FakeTransport();
    protocol = BridgeProtocol(transport: transport, supportedVersions: {1, 2});
  });

  tearDown(() async {
    await protocol.dispose();
    await transport.dispose();
  });

  group('dispatch', () {
    test('routes a registered type to its handler and replies with the same id',
        () async {
      Map<String, Object?>? received;
      protocol.on('auth.request', (msg) {
        received = msg.payload;
        return {'token': 'sess_abc'};
      });

      transport.emitEnvelope(id: 'req-1', type: 'auth.request', payload: {'scope': 'cms'});
      await pumpEventQueue();

      expect(received, {'scope': 'cms'});
      expect(transport.lastSent['id'], 'req-1');
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
      expect(transport.lastSent['payload'], {'token': 'sess_abc'});
    });

    test('a handler returning null still replies, so the page promise resolves',
        () async {
      // Silence is the worst failure mode here: the page awaits forever.
      protocol.on('analytics.track', (_) => null);

      transport.emitEnvelope(id: 'req-2', type: 'analytics.track');
      await pumpEventQueue();

      expect(transport.sent, hasLength(1));
      expect(transport.lastSent['id'], 'req-2');
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
      expect(transport.lastSent['payload'], isEmpty);
    });

    test('an unregistered type gets bridge.error, not an exception', () async {
      // The old-app-meets-new-page case. The CMS shipped a feature this build
      // has never heard of; degrade, do not crash.
      transport.emitEnvelope(id: 'req-3', type: 'concierge.openChat');
      await pumpEventQueue();

      expect(transport.lastSent['id'], 'req-3');
      expect(transport.lastSent['type'], BridgeProtocol.errorType);
      final payload = transport.lastSent['payload']! as Map<String, Object?>;
      expect(payload['code'], 'unsupported_type');
      expect(payload['type'], 'concierge.openChat');
    });

    test('a throwing handler is contained and the protocol keeps running',
        () async {
      protocol.on('boom', (_) => throw StateError('handler blew up'));
      protocol.on('ok', (_) => {'fine': true});

      transport.emitEnvelope(id: 'req-4', type: 'boom');
      await pumpEventQueue();

      expect(transport.lastSent['id'], 'req-4');
      expect(transport.lastSent['type'], BridgeProtocol.errorType);
      expect(
        (transport.lastSent['payload']! as Map<String, Object?>)['code'],
        'handler_failed',
      );

      transport.emitEnvelope(id: 'req-5', type: 'ok');
      await pumpEventQueue();

      expect(transport.lastSent['id'], 'req-5');
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
    });
  });

  group('malformed input', () {
    test('is dropped silently — no id means no one to reply to', () async {
      transport.emit('}{ not json');
      await pumpEventQueue();

      expect(transport.sentRaw, isEmpty);
    });

    test('does not kill the subscription', () async {
      // A single bad message from a third-party script must not deafen the
      // bridge for the rest of the session.
      protocol.on('ok', (_) => {'fine': true});

      transport.emit('}{ not json');
      transport.emit('[1,2,3]');
      await pumpEventQueue();

      transport.emitEnvelope(id: 'req-6', type: 'ok');
      await pumpEventQueue();

      expect(transport.lastSent['id'], 'req-6');
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
    });
  });

  group('version negotiation', () {
    test('bridge.hello settles on the highest mutually supported version',
        () async {
      transport.emitEnvelope(
        id: 'hello-1',
        type: BridgeProtocol.helloType,
        payload: {
          'versions': [1, 2, 3],
        },
      );
      await pumpEventQueue();

      expect(protocol.negotiatedVersion, 2);
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
      expect(
        (transport.lastSent['payload']! as Map<String, Object?>)['version'],
        2,
      );
    });

    test('bridge.hello is exempt from the version check', () async {
      // Hello is how versions get agreed, so it cannot itself require an
      // already-agreed version.
      transport.emitEnvelope(
        v: 99,
        id: 'hello-2',
        type: BridgeProtocol.helloType,
        payload: {
          'versions': [1],
        },
      );
      await pumpEventQueue();

      expect(protocol.negotiatedVersion, 1);
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
    });

    test('no overlap leaves the bridge unnegotiated and reports what we support',
        () async {
      transport.emitEnvelope(
        id: 'hello-3',
        type: BridgeProtocol.helloType,
        payload: {
          'versions': [7, 8],
        },
      );
      await pumpEventQueue();

      expect(protocol.negotiatedVersion, isNull);
      expect(transport.lastSent['type'], BridgeProtocol.errorType);
      final payload = transport.lastSent['payload']! as Map<String, Object?>;
      expect(payload['code'], 'version_unsupported');
      expect(payload['supported'], containsAll(<int>[1, 2]));
    });

    test('a malformed hello payload is an error, not a crash', () async {
      transport.emitEnvelope(
        id: 'hello-4',
        type: BridgeProtocol.helloType,
        payload: {'versions': 'two'},
      );
      await pumpEventQueue();

      expect(protocol.negotiatedVersion, isNull);
      expect(transport.lastSent['type'], BridgeProtocol.errorType);
    });

    test('a non-hello message on an unsupported version never reaches its handler',
        () async {
      var handlerRan = false;
      protocol.on('room.selected', (_) {
        handlerRan = true;
        return null;
      });

      transport.emitEnvelope(v: 9, id: 'req-7', type: 'room.selected');
      await pumpEventQueue();

      expect(handlerRan, isFalse);
      expect(transport.lastSent['type'], BridgeProtocol.errorType);
      expect(
        (transport.lastSent['payload']! as Map<String, Object?>)['code'],
        'version_unsupported',
      );
    });
  });

  group('reserved types', () {
    // bridge.hello is intercepted before handler lookup, so registering one
    // would never fire and nothing would tell you. Reserve all three or none —
    // a partial guard is the confusing case.
    for (final type in BridgeProtocol.reservedTypes) {
      test('on() refuses $type', () {
        expect(
          () => protocol.on(type, (_) => null),
          throwsA(isA<ArgumentError>()),
        );
      });
    }

    test('a normal type still registers', () {
      expect(() => protocol.on('room.selected', (_) => null), returnsNormally);
    });
  });

  group('send failures', () {
    // runJavaScript throws for real when the page has navigated away or the
    // controller is disposed. _onRaw's future is discarded by the subscription,
    // so anything escaping becomes an unhandled async error — invisible, which
    // is worse than loud.
    test('never escape the dispatcher', () async {
      var handlerRan = false;
      protocol.on('ok', (_) {
        handlerRan = true;
        return {'fine': true};
      });

      transport.failSends = true;
      transport.emitEnvelope(id: 'req-8', type: 'ok');
      await pumpEventQueue();

      expect(handlerRan, isTrue);
      expect(transport.sentRaw, isEmpty);
    });

    test('do not deafen the bridge', () async {
      protocol.on('ok', (_) => {'fine': true});

      transport.failSends = true;
      transport.emitEnvelope(id: 'req-9', type: 'ok');
      await pumpEventQueue();

      transport.failSends = false;
      transport.emitEnvelope(id: 'req-10', type: 'ok');
      await pumpEventQueue();

      expect(transport.lastSent['id'], 'req-10');
      expect(transport.lastSent['type'], BridgeProtocol.replyType);
    });
  });
}

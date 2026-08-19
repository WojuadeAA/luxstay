import 'dart:async';
import 'dart:convert';

import 'package:luxstay/core/bridge/bridge_transport.dart';

/// In-memory stand-in for the WebView. Lets every protocol test run as pure
/// Dart in milliseconds, with no platform, no widgets, and no flake.
class FakeTransport implements BridgeTransport {
  final _incoming = StreamController<String>();
  final List<String> sentRaw = [];

  /// Simulates the WebView refusing a send — the page navigated away, or the
  /// controller was disposed. `runJavaScript` really does throw in both cases.
  bool failSends = false;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  Future<void> send(String rawJson) async {
    if (failSends) throw StateError('webview gone');
    sentRaw.add(rawJson);
  }

  @override
  Future<void> dispose() async => _incoming.close();

  /// Simulate the page posting a raw string through the JS channel.
  void emit(String rawJson) => _incoming.add(rawJson);

  /// Simulate the page posting a well-formed envelope.
  void emitEnvelope({
    int v = 1,
    required String id,
    required String type,
    Map<String, Object?> payload = const {},
  }) =>
      emit(jsonEncode({'v': v, 'id': id, 'type': type, 'payload': payload}));

  /// Everything the app sent back, decoded.
  List<Map<String, Object?>> get sent =>
      sentRaw.map((r) => jsonDecode(r) as Map<String, Object?>).toList();

  Map<String, Object?> get lastSent => sent.last;
}

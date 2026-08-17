import 'dart:async';

import 'bridge_envelope.dart';
import 'bridge_transport.dart';

/// Handles one inbound message type. The returned map is sent back to the page
/// as the reply payload, correlated by the original message id. Return `null`
/// for "nothing to say" — the protocol still replies with an empty payload,
/// because a promise left pending in the page is a hang.
typedef BridgeHandler = FutureOr<Map<String, Object?>?> Function(
  BridgeEnvelope message,
);

/// The JS↔Dart protocol. Pure Dart — it never touches a WebView, only a
/// [BridgeTransport]. DECISIONS.md §5, §6, §12.
///
/// ## Contract to implement (slice 1, step 3)
///
/// On construction, subscribe to [BridgeTransport.messages]. For each raw
/// string:
///
/// 1. **Unparseable** → log and ignore. Send nothing: there is no id to
///    correlate a reply to. The subscription must survive — the next valid
///    message still dispatches.
///
/// 2. **`bridge.hello`** → exempt from the version check (it is how versions
///    get agreed in the first place). Payload carries `{"versions": [1, 2]}`.
///    Intersect with [supportedVersions]:
///    - non-empty → set [negotiatedVersion] to the **highest** common version
///      and reply `bridge.reply` with `{"version": n}`;
///    - empty, missing, or malformed → reply `bridge.error` with
///      `{"code": "version_unsupported", "supported": [...]}` and leave
///      [negotiatedVersion] null.
///
/// 3. **Any other type** whose `v` is not in [supportedVersions] → reply
///    `bridge.error` with `{"code": "version_unsupported", "supported": [...]}`.
///    The handler must **not** run. This is the old-app/new-page case: the CMS
///    deploys hourly, the app sits on phones for months.
///
/// 4. **Registered type** → invoke the handler, reply `bridge.reply` with its
///    result (or `{}` if it returned null), same id.
///
/// 5. **Unregistered type** → reply `bridge.error` with
///    `{"code": "unsupported_type", "type": "<the type>"}`. Never throw. An old
///    app must degrade, not crash, when a newer page speaks to it.
///
/// 6. **Handler throws** → reply `bridge.error` with
///    `{"code": "handler_failed"}`. The protocol stays alive for the next
///    message. Never let page input propagate an exception into the app.
///
/// Outgoing envelopes use [negotiatedVersion] if set, otherwise the highest
/// entry in [supportedVersions].
///
/// Note what is deliberately absent: Dart-initiated request/response. Every
/// exchange in slice 1 is page-initiated (the page asks, we answer), so the
/// pending-promise map lives in JS. Add the Dart side when something needs it.
class BridgeProtocol {
  BridgeProtocol({
    required BridgeTransport transport,
    this.supportedVersions = const {1},
    // ignore: prefer_initializing_formals — named params can't be private
  }) : _transport = transport {
    throw UnimplementedError('slice 1 step 3 — implement me');
  }

  static const String helloType = 'bridge.hello';
  static const String replyType = 'bridge.reply';
  static const String errorType = 'bridge.error';

  // ignore: unused_field
  final BridgeTransport _transport;
  final Set<int> supportedVersions;

  /// Highest version both sides support, once `bridge.hello` has been
  /// exchanged. Null before the handshake, or if there was no overlap.
  int? get negotiatedVersion => throw UnimplementedError();

  /// Register a handler for an inbound message [type].
  void on(String type, BridgeHandler handler) =>
      throw UnimplementedError('slice 1 step 3 — implement me');

  Future<void> dispose() async =>
      throw UnimplementedError('slice 1 step 3 — implement me');
}

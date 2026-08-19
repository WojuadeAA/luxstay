import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'bridge_envelope.dart';
import 'bridge_transport.dart';

/// Handles one inbound message type. The returned map is sent back to the page
/// as the reply payload, correlated by the original message id. Return `null`
/// for "nothing to say" — the protocol still replies with an empty payload,
/// because a promise left pending in the page is a hang.
typedef BridgeHandler = FutureOr<Map<String, Object?>?> Function(BridgeEnvelope message);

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
  BridgeProtocol({required this._transport, this.supportedVersions = const {1}}) {
    _sub = _transport.messages.listen(_onRaw);
  }

  static const String helloType = 'bridge.hello';
  static const String replyType = 'bridge.reply';
  static const String errorType = 'bridge.error';

  final BridgeTransport _transport;
  final Set<int> supportedVersions;

  final Map<String, BridgeHandler> _handlers = {};

  /// Held so [dispose] can cancel it. Nullable rather than `late final`: a
  /// protocol constructed and immediately disposed must not throw.
  StreamSubscription<String>? _sub;

  int? _negotiatedVersion;

  /// Highest version both sides support, once `bridge.hello` has been
  /// exchanged. Null before the handshake, or if there was no overlap.
  int? get negotiatedVersion => _negotiatedVersion;

  /// Types the protocol owns. [helloType] is intercepted before handler lookup,
  /// so registering one would be a silent no-op — worse than an error, because
  /// nothing tells you it never fired. [replyType] and [errorType] are outbound
  /// only. Reserve all three or none; a partial guard is the confusing case.
  static const Set<String> reservedTypes = {helloType, replyType, errorType};

  /// Register a handler for an inbound message [type].
  void on(String type, BridgeHandler handler) {
    if (reservedTypes.contains(type)) {
      throw ArgumentError.value(type, 'type', 'reserved by the protocol');
    }
    _handlers[type] = handler;
  }

  // ---------------------------------------------------------------------------
  // Dispatch — yours. The branches below are in the order they must run; the
  // numbering matches the contract in this class's doc comment.
  // ---------------------------------------------------------------------------

  /// Every raw string from the page lands here. This is the trust boundary: it
  /// must never throw, and must never let [_sub] die.
  Future<void> _onRaw(String raw) async {
    // 1. Unparseable → no id, so no one to reply to. Drop it and stay alive.
    //    (Worked example: this is the entire branch.)
    final message = BridgeEnvelope.tryParse(raw);
    if (message == null) return;

    // 2. bridge.hello → negotiate. Exempt from the version check, so it has to
    //    be handled *before* branch 3.
    //    Read `message.payload['versions']`, keep only the ints, intersect with
    //    [supportedVersions].
    //      overlap non-empty → set _negotiatedVersion to the highest, then
    //                          await _reply(message, {'version': n})
    //      empty/missing/malformed → await _versionUnsupported(message), and
    //                          leave _negotiatedVersion null
    if (message.type == helloType) {
      final versions = message.payload['versions'];
      if (versions is! Iterable) {
        await _versionUnsupported(message);
        return;
      }
      final supported = versions.whereType<int>().toSet().intersection(supportedVersions);
      if (supported.isEmpty) {
        await _versionUnsupported(message);
        return;
      }

      _negotiatedVersion = supported.reduce(math.max);
      await _reply(message, {'version': _negotiatedVersion});
      return;
    }

    // 3. Any other type on a version we don't speak → refuse before the handler
    //    runs. The old-app/new-page case.
    if (!supportedVersions.contains(message.v)) {
      return _versionUnsupported(message);
    }

    // 5. Unregistered type → degrade, don't crash.
    //    (Worked example: note it replies with an error rather than throwing.)
    final handler = _handlers[message.type];
    if (handler == null) {
      await _error(message, {'code': 'unsupported_type', 'type': message.type});
      return;
    }

    // 4 + 6. Run the handler.
    //    - a null result still replies, with {} — a pending promise is a hang
    //    - anything it throws becomes {'code': 'handler_failed'}
    //    Nothing escapes this method.
    final Map<String, Object?>? result;
    try {
      result = await handler(message);
    } catch (e) {
      await _replyHandlerFailed(message);
      return;
    }
    await _reply(message, result ?? {});
  }

  // ---------------------------------------------------------------------------
  // Sending — plumbing. Every reply is correlated by the inbound id.
  // ---------------------------------------------------------------------------

  Future<void> _reply(BridgeEnvelope message, Map<String, Object?> payload) => _send(replyType, message.id, payload);

  Future<void> _error(BridgeEnvelope message, Map<String, Object?> payload) => _send(errorType, message.id, payload);

  /// The one error both version paths send. Tells the page what we *do* speak,
  /// so it can decide whether to downgrade or hide the feature.
  Future<void> _versionUnsupported(BridgeEnvelope message) =>
      _error(message, {'code': 'version_unsupported', 'supported': supportedVersions.toList()});

  Future<void> _replyHandlerFailed(BridgeEnvelope message) => _error(message, {'code': 'handler_failed'});

  /// The single exit. Sends must never throw.
  ///
  /// `runJavaScript` genuinely fails in production — the page navigated away,
  /// the controller was disposed — and [_onRaw]'s future is discarded by the
  /// stream subscription, so anything escaping here becomes an *unhandled* async
  /// error rather than something anyone sees. A failed send is also
  /// unrecoverable: there is no page left to tell.
  ///
  /// This is the seam telemetry would hang off. The rate of send failures,
  /// `unsupported_type` and `version_unsupported` is how you'd observe version
  /// skew across a fleet that updates months behind the CMS.
  Future<void> _send(String type, String id, Map<String, Object?> payload) async {
    try {
      await _transport.send(
        BridgeEnvelope(v: _outgoingVersion, id: id, type: type, payload: payload).toJson(),
      );
    } catch (error) {
      debugPrint('[bridge] send failed ($type id=$id): $error');
    }
  }

  /// The negotiated version once agreed; before that, the best we can offer.
  int get _outgoingVersion => _negotiatedVersion ?? supportedVersions.reduce((a, b) => a > b ? a : b);

  /// Cancels the subscription. Does **not** dispose the transport — this object
  /// did not create it, so it does not own it.
  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

import 'bridge_transport.dart';

/// The only part of the bridge that touches a WebView.
///
/// Everything with a decision in it — parsing, version negotiation, dispatch,
/// replies — lives above [BridgeTransport] as pure Dart. This class is
/// deliberately thin and deliberately barely tested, because you cannot drive
/// web page content from `integration_test`. DECISIONS.md §12.
class WebViewBridgeTransport implements BridgeTransport {
  WebViewBridgeTransport(this._controller, {this.channelName = 'LuxStayNative'});

  /// The JS-side global the page posts through: `window.LuxStayNative`.
  final String channelName;

  final WebViewController _controller;
  final _incoming = StreamController<String>();

  bool _attached = false;

  /// Registers the JS channel. **Must be awaited before the page is loaded** —
  /// the platform injects the channel object at document start, and the page's
  /// own scripts run immediately after. Register late and the page finds no
  /// bridge at the exact moment it looks for one.
  Future<void> attach() async {
    if (_attached) return;
    await _controller.addJavaScriptChannel(
      channelName,
      onMessageReceived: (JavaScriptMessage message) {
        // Untrusted. Straight onto the stream; the protocol layer decides.
        if (!_incoming.isClosed) _incoming.add(message.message);
      },
    );
    _attached = true;
  }

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  Future<void> send(String rawJson) {
    // `runJavaScript` evaluates a *source string*, so the payload has to be
    // escaped into a JS string literal — hence encoding an already-encoded
    // JSON string a second time. Never interpolate raw: that is script
    // injection with extra steps.
    final literal = jsonEncode(rawJson);
    return _controller.runJavaScript('window.__luxstay._receive($literal)');
  }

  @override
  Future<void> dispose() async {
    if (!_incoming.isClosed) await _incoming.close();
  }
}

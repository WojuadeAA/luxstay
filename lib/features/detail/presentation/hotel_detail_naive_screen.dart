import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config.dart';

/// SLICE 1, STEP 1 — the deliberately naive version.
///
/// Pushes the session into the page with `runJavaScript` from `onPageFinished`.
/// That callback fires *after* the document has loaded and the page's own
/// scripts have already run, so the page renders anonymous and fires its
/// personalised request before the token exists.
///
/// Run it, watch the on-page timeline, then read DECISIONS.md §4. Step 4
/// replaces this with the page-initiated handshake.
class HotelDetailWebViewScreen extends StatefulWidget {
  const HotelDetailWebViewScreen({super.key, this.propertyId = 'lagos-001'});

  final String propertyId;

  @override
  State<HotelDetailWebViewScreen> createState() =>
      _HotelDetailWebViewScreenState();
}

class _HotelDetailWebViewScreenState extends State<HotelDetailWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  /// Stands in for a short-lived, CMS-read-scoped session (DECISIONS.md §6).
  /// Not an account bearer token — if the page is compromised the blast radius
  /// is "read some hotel copy".
  static const String _sessionToken = 'sess_9f3c41d8b27e_cmsread';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            setState(() => _loading = false);
            _injectSessionNaively();
          },
          onNavigationRequest: _guardNavigation,
        ),
      )
      ..loadRequest(
        Uri.parse('$kCmsBaseUrl/hotel.html?propertyId=${widget.propertyId}'),
      );
  }

  /// Host allowlist. The bridge cannot authenticate individual messages — it
  /// only ever sees a String — so the trust model has to be structural:
  /// shrink who is able to talk to us at all. DECISIONS.md §6.
  NavigationDecision _guardNavigation(NavigationRequest request) {
    final host = Uri.tryParse(request.url)?.host;
    if (host != null && kAllowedWebViewHosts.contains(host)) {
      return NavigationDecision.navigate;
    }
    debugPrint('[bridge] blocked navigation to ${request.url}');
    return NavigationDecision.prevent;
  }

  Future<void> _injectSessionNaively() async {
    // jsonEncode, never string interpolation: runJavaScript evaluates a *source
    // string*, so anything unescaped here is script injection.
    await _controller
        .runJavaScript('window.__luxstaySetSession(${jsonEncode(_sessionToken)})');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hotel detail (CMS)')),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'config.dart';

/// Host allowlist for the WebView.
///
/// The bridge cannot authenticate individual messages — a JS channel hands us a
/// `String` with no origin and no frame identity — so the first half of the
/// trust model has to be *shrinking who is able to talk to us at all*.
/// DECISIONS.md §6.
///
/// Note the limit, and be ready to say it out loud: this gates **navigations**,
/// not subresource loads. A script tag or `fetch` inside an allowed page is not
/// filtered here. That is why the second half of the trust model — identifiers
/// only, never money — has to exist as well.
NavigationDecision guardNavigation(NavigationRequest request) {
  final host = Uri.tryParse(request.url)?.host;
  if (host != null && kAllowedWebViewHosts.contains(host)) {
    return NavigationDecision.navigate;
  }
  debugPrint('[bridge] blocked navigation to ${request.url}');
  return NavigationDecision.prevent;
}

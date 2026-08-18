import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config.dart';
import '../../../../core/webview_guard.dart';

/// The version that doesn't work. Kept on purpose.
///
/// Pushes the session into the page with `runJavaScript` from
/// `onPageFinished` — which fires *after* the document has loaded and the
/// page's own scripts have already run. So the page renders anonymous and
/// fires its personalised request before the token exists.
///
/// Run this, then run [HotelDetailScreen], and read the two timelines side by
/// side. DECISIONS.md §4.
class HotelDetailNaiveScreen extends StatefulWidget {
  const HotelDetailNaiveScreen({super.key, this.propertyId = 'lagos-001'});

  final String propertyId;

  @override
  State<HotelDetailNaiveScreen> createState() => _HotelDetailNaiveScreenState();
}

class _HotelDetailNaiveScreenState extends State<HotelDetailNaiveScreen> {
  late final WebViewController _controller;
  bool _loading = true;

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
          onNavigationRequest: guardNavigation,
        ),
      )
      ..loadRequest(
        Uri.parse('$kCmsBaseUrl/hotel-naive.html?propertyId=${widget.propertyId}'),
      );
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
      appBar: AppBar(title: const Text('Hotel detail (naive)')),
      body: Column(
        children: [
          if (_loading) const LinearProgressIndicator(),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}

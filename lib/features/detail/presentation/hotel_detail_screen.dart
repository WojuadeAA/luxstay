import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/bridge/bridge_protocol.dart';
import '../../../../core/bridge/webview_bridge_transport.dart';
import '../../../../core/config.dart';
import '../../../../core/webview_guard.dart';
import '../domain/room_selection.dart';

/// The CMS hotel-detail page, bridged.
///
/// Native shell, web content, and a page-initiated handshake between them. The
/// page asks for its session when it is ready rather than waiting to be told,
/// so there is no window in which it renders unauthenticated.
/// Compare with `hotel_detail_naive_screen.dart`. DECISIONS.md §4.
class HotelDetailScreen extends StatefulWidget {
  const HotelDetailScreen({super.key, this.propertyId = 'lagos-001'});

  final String propertyId;

  @override
  State<HotelDetailScreen> createState() => _HotelDetailScreenState();
}

class _HotelDetailScreenState extends State<HotelDetailScreen> {
  late final WebViewController _controller;
  late final WebViewBridgeTransport _transport;
  late final BridgeProtocol _protocol;

  RoomSelection? _selection;
  bool _loading = true;

  /// Short-lived and scoped to reading CMS content — not an account bearer
  /// token. If the page is compromised the blast radius is "read some hotel
  /// copy". DECISIONS.md §6.
  ///
  /// TODO(slice 3): move to flutter_secure_storage with a real expiry.
  static const String _sessionToken = 'sess_9f3c41d8b27e_cmsread';

  /// Placeholder for the CRS lookup. Slice 2 replaces this with
  /// `CrsRepository.searchOffers` — the point here is only that the price comes
  /// from *our* side, never from the message.
  static const Map<String, int> _nightlyRateUsd = {
    'dlx-king|BAR-NR': 240,
    'dlx-king|MEMBER': 204,
  };

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => setState(() => _loading = false),
          onNavigationRequest: guardNavigation,
        ),
      );

    _transport = WebViewBridgeTransport(_controller);
    _protocol = BridgeProtocol(transport: _transport, supportedVersions: {1});

    _protocol.on('auth.request', (_) async {
      return {'token': _sessionToken, 'expiresIn': 900};
    });

    _protocol.on('room.selected', (message) {
      // Identifiers only. Whatever else the page put in this payload — a price,
      // a currency, a total — has nowhere to land. DECISIONS.md §6.
      final selection = RoomSelection.tryFrom(message.payload);
      if (selection == null) {
        return {'accepted': false, 'reason': 'invalid_selection'};
      }

      final rate = _nightlyRateUsd['${selection.roomId}|${selection.rateId}'];
      if (rate == null) {
        return {'accepted': false, 'reason': 'rate_not_available'};
      }

      if (mounted) setState(() => _selection = selection);

      // Native hands the authoritative price *back* to the page. Money only
      // ever travels in this direction.
      return {'accepted': true, 'nightlyRate': rate, 'currency': 'USD'};
    });

    _start();
  }

  Future<void> _start() async {
    // Order matters: the channel has to exist before the page's scripts run.
    await _transport.attach();
    await _controller.loadRequest(
      Uri.parse('$kCmsBaseUrl/hotel.html?propertyId=${widget.propertyId}'),
    );
  }

  @override
  void dispose() {
    _protocol.dispose();
    _transport.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selection = _selection;
    final rate = selection == null
        ? null
        : _nightlyRateUsd['${selection.roomId}|${selection.rateId}'];

    return Scaffold(
      appBar: AppBar(title: const Text('Hotel detail (bridged)')),
      body: Column(
        children: [
          if (_loading) const LinearProgressIndicator(),
          Expanded(child: WebViewWidget(controller: _controller)),
          if (selection != null)
            Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_outlined, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${selection.roomId} · ${selection.rateId}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            'Re-priced natively: \$$rate/night '
                            '(the page said \$1)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'features/detail/presentation/hotel_detail_webview_screen.dart';

void main() => runApp(const LuxStayApp());

class LuxStayApp extends StatelessWidget {
  const LuxStayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LuxStay',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F766E)),
      home: const HomeScreen(),
    );
  }
}

/// Deliberately bare. The walking skeleton grows outward from the WebView
/// bridge (slice 1), not from the search UI.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('LuxStay')),
      body: Center(
        child: Builder(
          builder: (context) => FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HotelDetailWebViewScreen(),
              ),
            ),
            child: const Text('View hotel details'),
          ),
        ),
      ),
    );
  }
}

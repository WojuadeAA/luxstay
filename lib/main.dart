import 'package:flutter/material.dart';

import 'features/detail/presentation/hotel_detail_naive_screen.dart';
import 'features/detail/presentation/hotel_detail_screen.dart';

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
/// bridge, not from the search UI.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('LuxStay')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Two versions of the same CMS screen. Read the bridge timeline '
                'at the bottom of each.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => _open(context, const HotelDetailScreen()),
                child: const Text('Hotel detail — handshake'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => _open(context, const HotelDetailNaiveScreen()),
                child: const Text('Hotel detail — naive injection'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));
}

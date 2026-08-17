import 'package:flutter/material.dart';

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
        child: const FilledButton(
          onPressed: null, // wired to the CMS WebView in slice 1
          child: Text('View hotel details'),
        ),
      ),
    );
  }
}

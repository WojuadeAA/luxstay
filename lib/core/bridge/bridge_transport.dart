/// The seam that keeps the bridge testable.
///
/// Everything interesting — envelope parsing, version negotiation, dispatch,
/// replies — lives above this interface as ordinary Dart, driven in tests by a
/// fake. Below it sits a ~40-line `webview_flutter` adapter that we barely test,
/// because you cannot reliably drive web page content from `integration_test`.
/// DECISIONS.md §12.
abstract interface class BridgeTransport {
  /// Raw, untrusted JSON strings arriving from the page.
  ///
  /// A JS channel carries `String` and nothing else — no origin, no frame
  /// identity. Treat every element of this stream as hostile input.
  Stream<String> get messages;

  /// Deliver a raw JSON string to the page.
  Future<void> send(String rawJson);

  Future<void> dispose();
}

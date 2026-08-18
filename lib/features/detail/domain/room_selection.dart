/// What the CMS page is allowed to tell us when the guest picks a room.
///
/// **Identifiers only. Never money.** The page may propose; native decides.
/// Dart takes these two ids back to the CRS and re-prices before anything
/// enters the cart, so a tampered, stale, or compromised page can at worst
/// cause a detectable mismatch, not a $2,000 suite booked for $1.
///
/// The bridge cannot authenticate individual messages: `JavaScriptMessage`
/// carries a `String` and nothing else, with no origin and no frame identity.
/// Any script in the WebView — third-party analytics, an embedded iframe, an
/// XSS payload in a hotel description — speaks with full bridge authority. So
/// the control has to be structural: shrink what talking can *achieve*.
/// DECISIONS.md §6.
class RoomSelection {
  const RoomSelection({required this.roomId, required this.rateId});

  final String roomId;
  final String rateId;

  /// Reads a `room.selected` payload.
  ///
  /// Returns `null` unless both ids are present, non-empty strings. Every other
  /// key in the payload — `price`, `currency`, `total`, anything a future CMS
  /// developer decides to add — is ignored by construction.
  static RoomSelection? tryFrom(Map<String, Object?> payload) {
    final roomId = payload['roomId'];
    final rateId = payload['rateId'];
   

    if (roomId is! String || roomId.isEmpty) return null;
    if (rateId is! String || rateId.isEmpty) return null;
    return RoomSelection(
      roomId: roomId,
      rateId: rateId,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RoomSelection && other.roomId == roomId && other.rateId == rateId;

  @override
  int get hashCode => Object.hash(roomId, rateId);

  @override
  String toString() => 'RoomSelection(roomId: $roomId, rateId: $rateId)';
}

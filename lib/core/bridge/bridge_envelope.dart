import 'dart:convert';

/// The wire format between the CMS page and the app.
///
/// ```json
/// { "v": 1, "id": "a3f2…", "type": "room.selected", "payload": { … } }
/// ```
///
/// One channel, discriminated by [type], so a new message type is a web-side
/// deploy rather than a native registration and an app release. [id] exists so
/// a reply can be correlated back to the promise the page is awaiting.
/// DECISIONS.md §5.
///
/// Hand-written rather than generated: this is a trust boundary, and parsing
/// has to be defensive in ways a generated `fromJson` isn't. A malformed
/// message from the page must produce `null`, never an exception.
class BridgeEnvelope {
  const BridgeEnvelope({
    required this.v,
    required this.id,
    required this.type,
    this.payload = const {},
  });

  final int v;
  final String id;
  final String type;
  final Map<String, Object?> payload;

  /// Parses an untrusted string from the WebView.
  ///
  /// Returns `null` for anything that is not a well-formed envelope. **Never
  /// throws** — a page that posts garbage (or a third-party script that posts
  /// deliberately) must not be able to take the app down.
  ///
  /// Strict about what identifies a message ([v], [id], [type] — all required,
  /// all correctly typed). Lenient about what it carries (a missing [payload]
  /// is an empty map).
  static BridgeEnvelope? tryParse(String raw) {

  Object?  jsonEnvelope;
  try{
    jsonEnvelope = jsonDecode(raw) ;
  }on FormatException {
    return null;
  }

  if(jsonEnvelope is! Map<String, Object?>) return null;


  final v = jsonEnvelope['v'];
  final id = jsonEnvelope['id'];
  final type = jsonEnvelope['type'];
  final payload = jsonEnvelope['payload']?? <String, Object?>{};

  if(v is! int ) return null;
  if(id is! String) return null;
  if(type is! String || type.isEmpty) return null;
  
  if(payload is! Map<String, Object?>) return null;
  
  
   return  BridgeEnvelope(
            v:  v,
            id: id,
            type: type,
            payload: payload,
          );
  }
  
  String toJson() {
    return jsonEncode({
      'v': v,
      'id': id,
      'type': type,
      'payload': payload,
    });
  }

  @override
  String toString() => 'BridgeEnvelope(v: $v, id: $id, type: $type, payload: $payload)';
}

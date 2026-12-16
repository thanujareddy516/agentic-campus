import 'dart:typed_data';

class RollBeacon {
  static const prefix = 'a71c5e20';
  static const maxLen = 12;

  /// The server issues a random 12-byte token. The roll number is never in BLE data.
  static String uuidForToken(String token) {
    if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(token)) {
      throw ArgumentError('Invalid attendance token');
    }
    final h = prefix + token.toLowerCase();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  static String? tokenFromUuid(String uuid) {
    final h = uuid.replaceAll('-', '').toLowerCase();
    return h.length == 32 && h.startsWith(prefix) ? h.substring(8) : null;
  }

  static Uint8List checkInToken(String token) {
    return _encodedToken(token, 0x21);
  }

  /// A BLE GATT write itself proves local radio contact when Windows cannot
  /// advertise a student beacon. The server still validates the random token.
  static Uint8List directCheckInToken(String token) {
    return _encodedToken(token, 0x22);
  }

  static Uint8List _encodedToken(String token, int type) {
    if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(token)) {
      throw ArgumentError('Invalid attendance token');
    }
    return Uint8List.fromList([
      type,
      for (var i = 0; i < token.length; i += 2)
        int.parse(token.substring(i, i + 2), radix: 16),
    ]);
  }

  static String? tokenFromCheckIn(List<int> payload) {
    return _tokenFromPayload(payload, 0x21);
  }

  static String? tokenFromDirectCheckIn(List<int> payload) {
    return _tokenFromPayload(payload, 0x22);
  }

  static String? _tokenFromPayload(List<int> payload, int type) {
    if (payload.length != 13 || payload.first != type) return null;
    return payload
        .skip(1)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Upper-cased, trimmed roll number, or null if it is empty, too long or not printable ASCII.
  static String? normalize(String roll) {
    final r = roll.trim().toUpperCase();
    if (r.isEmpty ||
        r.length > maxLen ||
        !RegExp(r'^[\x21-\x7E]+$').hasMatch(r)) {
      return null;
    }
    return r;
  }
}

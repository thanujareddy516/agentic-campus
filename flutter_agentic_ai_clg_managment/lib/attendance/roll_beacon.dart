import 'dart:convert';
import 'dart:typed_data';

class RollBeacon {
  static const prefix = 'a71c5e20';
  static const maxLen = 12;

  /// Upper-cased, trimmed roll number, or null if it is empty, too long or not printable ASCII.
  static String? normalize(String roll) {
    final r = roll.trim().toUpperCase();
    if (r.isEmpty || r.length > maxLen || !RegExp(r'^[\x21-\x7E]+$').hasMatch(r)) return null;
    return r;
  }

  /// Roll number -> UUID string (8-4-4-4-12). Throws ArgumentError for an invalid roll number.
  static String encode(String roll) {
    final r = normalize(roll) ?? (throw ArgumentError('roll number must be 1-$maxLen ASCII characters'));
    final bytes = [...ascii.encode(r), ...List.filled(maxLen - r.length, 0)];
    final h = prefix + bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// UUID string (any case, dashes optional) -> roll number, or null if it is not a roll beacon.
  static String? decode(String uuid) {
    final h = uuid.replaceAll('-', '').toLowerCase();
    if (h.length != 32 || !h.startsWith(prefix)) return null;
    final bytes = [for (var i = 8; i < 32; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];
    final end = bytes.indexOf(0);
    final roll = bytes.sublist(0, end < 0 ? bytes.length : end);
    if (roll.isEmpty || roll.any((b) => b < 0x21 || b > 0x7E)) return null;
    return ascii.decode(roll);
  }

  /// GATT reconfirm write from student to teacher: 0x20 | ASCII roll number (no padding).
  static Uint8List checkIn(String roll) {
    final r = normalize(roll) ?? (throw ArgumentError('roll number must be 1-$maxLen ASCII characters'));
    return Uint8List.fromList([0x20, ...ascii.encode(r)]);
  }

  /// Teacher side: write payload -> roll number, or null if it is not a valid check-in.
  static String? decodeCheckIn(List<int> p) {
    if (p.length < 2 || p.length > maxLen + 1 || p[0] != 0x20) return null;
    if (p.skip(1).any((b) => b < 0x21 || b > 0x7E)) return null;
    return ascii.decode(p.sublist(1));
  }
}

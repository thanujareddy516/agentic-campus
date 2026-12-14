/// Tracks continuous sightings of a student's Bluetooth beacon.
class AttendancePresenceTracker {
  AttendancePresenceTracker({
    this.maxSignalGap = const Duration(seconds: 10),
    this.minimumRssi = -85,
  });

  final Duration maxSignalGap;
  final int minimumRssi;
  final Map<String, _Presence> _students = {};

  void clear() => _students.clear();

  void observe(String roll, int rssi, Duration elapsed) {
    if (rssi < minimumRssi) return;
    final previous = _students[roll];
    if (previous == null || elapsed - previous.lastSeen > maxSignalGap) {
      _students[roll] = _Presence(elapsed, elapsed);
    } else {
      previous.lastSeen = elapsed;
    }
  }

  Duration? progress(String roll, Duration elapsed) {
    final presence = _students[roll];
    if (presence == null || elapsed - presence.lastSeen > maxSignalGap) {
      return null;
    }
    return elapsed - presence.firstSeen;
  }

  bool qualified(String roll, Duration elapsed, Duration required) {
    final observed = progress(roll, elapsed);
    return observed != null && observed >= required;
  }
}

class _Presence {
  _Presence(this.firstSeen, this.lastSeen);

  final Duration firstSeen;
  Duration lastSeen;
}

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/attendance/attendance_presence_tracker.dart';

void main() {
  test('requires continuous sightings for the selected time', () {
    final tracker = AttendancePresenceTracker();
    for (var seconds = 0; seconds <= 58; seconds += 2) {
      tracker.observe('ROLL1', -70, Duration(seconds: seconds));
    }
    expect(
      tracker.qualified(
        'ROLL1',
        const Duration(seconds: 59),
        const Duration(minutes: 1),
      ),
      isFalse,
    );
    tracker.observe('ROLL1', -70, const Duration(seconds: 60));
    expect(
      tracker.qualified(
        'ROLL1',
        const Duration(seconds: 60),
        const Duration(minutes: 1),
      ),
      isTrue,
    );
  });

  test('signal loss or weak signal does not count as continuous presence', () {
    final tracker = AttendancePresenceTracker();
    tracker.observe('ROLL1', -70, Duration.zero);
    tracker.observe('ROLL1', -70, const Duration(seconds: 8));
    expect(tracker.progress('ROLL1', const Duration(seconds: 19)), isNull);
    tracker.observe('ROLL1', -90, const Duration(seconds: 20));
    expect(tracker.progress('ROLL1', const Duration(seconds: 20)), isNull);
    tracker.observe('ROLL1', -70, const Duration(seconds: 21));
    expect(
      tracker.progress('ROLL1', const Duration(seconds: 21)),
      Duration.zero,
    );
  });
}

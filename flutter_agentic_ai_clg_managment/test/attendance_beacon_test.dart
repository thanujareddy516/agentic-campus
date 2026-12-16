import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/attendance/roll_beacon.dart';

void main() {
  test('random token survives BLE UUID and check-in encoding', () {
    const token = '0123456789abcdef12345678';
    final uuid = RollBeacon.uuidForToken(token);
    expect(uuid, 'a71c5e20-0123-4567-89ab-cdef12345678');
    expect(RollBeacon.tokenFromUuid(uuid), token);
    expect(RollBeacon.tokenFromCheckIn(RollBeacon.checkInToken(token)), token);
    expect(
      RollBeacon.tokenFromDirectCheckIn(RollBeacon.directCheckInToken(token)),
      token,
    );
    expect(
      RollBeacon.tokenFromDirectCheckIn(RollBeacon.checkInToken(token)),
      isNull,
    );
    expect(uuid, isNot(contains('CSE-2026-014')));
  });

  test('rejects malformed attendance tokens', () {
    expect(() => RollBeacon.uuidForToken('CSE-2026-014'), throwsArgumentError);
    expect(
      RollBeacon.tokenFromUuid('00000000-0000-0000-0000-000000000000'),
      isNull,
    );
    expect(RollBeacon.tokenFromCheckIn([0x20, 1, 2]), isNull);
  });
}

import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'roll_beacon.dart';
import 'windows_attendance_ble.dart';
import 'windows_ble_service.dart';

/// Windows student radio. The token format and teacher service match the phones.
class WindowsStudentBle {
  static const _tokenCharacteristic = 'a71c5e01-0000-4000-8000-00805f9b34fb';

  String? _advertisedUuid;
  String? _teacherDeviceId;
  bool scanningOnly = false;

  Future<void> startBeacon(String token) async {
    final uuid = RollBeacon.uuidForToken(token);
    if (_advertisedUuid == uuid) return;
    await stopBeacon();
    final state = await UniversalBle.getBluetoothAvailabilityState();
    if (state != AvailabilityState.poweredOn) {
      throw StateError('Turn on Bluetooth in Windows Settings.');
    }
    final capabilities = await UniversalBlePeripheral.getCapabilities();
    if (!capabilities.supportsPeripheralMode) {
      scanningOnly = true;
      return;
    }
    try {
      await registerWindowsBleService(
        BlePeripheralService(
          uuid: uuid,
          characteristics: [
            BlePeripheralCharacteristic(
              uuid: _tokenCharacteristic,
              properties: [CharacteristicProperty.read],
              permissions: [PeripheralAttributePermission.readable],
              value: Uint8List(0),
            ),
          ],
        ),
      );
      await startWindowsBleAdvertising(uuid);
      _advertisedUuid = uuid;
    } catch (_) {
      await stopBeacon();
      scanningOnly = true;
    }
  }

  Future<void> checkIn(Uint8List payload) async {
    if (_advertisedUuid == null && !scanningOnly) {
      throw StateError('Start broadcasting before check-in.');
    }
    final teacher = await _findTeacher();
    _teacherDeviceId = teacher.deviceId;
    try {
      await UniversalBle.connect(
        teacher.deviceId,
        timeout: const Duration(seconds: 15),
      );
      final services = await UniversalBle.discoverServices(teacher.deviceId);
      if (!services.any(
        (service) =>
            service.uuid.toLowerCase() == WindowsAttendanceBle.teacherService,
      )) {
        throw StateError('Teacher check-in service was not found.');
      }
      await UniversalBle.write(
        teacher.deviceId,
        WindowsAttendanceBle.teacherService,
        WindowsAttendanceBle.checkInCharacteristic,
        payload,
      );
    } finally {
      _teacherDeviceId = null;
      try {
        await UniversalBle.disconnect(teacher.deviceId);
      } catch (_) {
        // The connection may already have closed after the write.
      }
    }
  }

  Future<BleDevice> _findTeacher() async {
    final found = Completer<BleDevice>();
    final subscription = UniversalBle.scanStream.listen((device) {
      if (!found.isCompleted &&
          device.services.any(
            (uuid) => uuid.toLowerCase() == WindowsAttendanceBle.teacherService,
          )) {
        found.complete(device);
      }
    });
    try {
      await UniversalBle.startScan(
        scanFilter: ScanFilter(
          withServices: [WindowsAttendanceBle.teacherService],
        ),
      );
      return await found.future.timeout(const Duration(seconds: 20));
    } finally {
      await subscription.cancel();
      try {
        await UniversalBle.stopScan();
      } catch (_) {
        // Scan startup may have failed.
      }
    }
  }

  Future<void> stopBeacon() async {
    _advertisedUuid = null;
    scanningOnly = false;
    try {
      await UniversalBlePeripheral.stopAdvertising();
    } catch (_) {
      // There may be no active advertisement yet.
    }
    try {
      await UniversalBlePeripheral.clearServices();
    } catch (_) {
      // Service registration may still be in progress.
    }
  }

  Future<void> stop() async {
    try {
      await UniversalBle.stopScan();
    } catch (_) {
      // No scan may be running.
    }
    final deviceId = _teacherDeviceId;
    _teacherDeviceId = null;
    if (deviceId != null) {
      try {
        await UniversalBle.disconnect(deviceId);
      } catch (_) {
        // No active connection may remain.
      }
    }
    await stopBeacon();
  }
}

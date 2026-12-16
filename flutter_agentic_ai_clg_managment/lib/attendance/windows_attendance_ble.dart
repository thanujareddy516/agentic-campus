import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

import 'roll_beacon.dart';
import 'windows_ble_service.dart';

/// Windows teacher radio. The phone apps keep using their existing native BLE code.
class WindowsAttendanceBle {
  WindowsAttendanceBle({
    required this.onRollSeen,
    required this.onCheckIn,
    required this.onStatus,
  });

  static const teacherService = 'a71c5e10-0000-4000-8000-00805f9b34fb';
  static const checkInCharacteristic = 'a71c5e11-0000-4000-8000-00805f9b34fb';

  final Future<void> Function(String uuid) onRollSeen;
  final Future<void> Function(List<int> payload) onCheckIn;
  final void Function(String message) onStatus;

  StreamSubscription<BleDevice>? _scanSubscription;
  bool _running = false;
  bool scanOnly = false;

  Future<void> start() async {
    if (_running) return;
    final adapter = await UniversalBle.getBluetoothAvailabilityState();
    if (adapter != AvailabilityState.poweredOn) {
      throw StateError('Turn on Bluetooth in Windows Settings and try again.');
    }
    try {
      scanOnly = false;
      try {
        final capabilities = await UniversalBlePeripheral.getCapabilities();
        final readiness = await UniversalBlePeripheral.getAvailabilityState();
        if (!capabilities.supportsPeripheralMode ||
            readiness != PeripheralReadinessState.ready) {
          throw StateError('BLE peripheral mode is unavailable.');
        }
        UniversalBlePeripheral.setWriteRequestHandlers((
          deviceId,
          characteristicId,
          offset,
          value,
        ) {
          if (characteristicId.toLowerCase() != checkInCharacteristic ||
              offset != 0 ||
              value == null ||
              (RollBeacon.tokenFromCheckIn(value) == null &&
                  RollBeacon.tokenFromDirectCheckIn(value) == null)) {
            return PeripheralWriteRequestResult();
          }
          unawaited(onCheckIn(value));
          return PeripheralWriteRequestResult();
        });
        await registerWindowsBleService(
          BlePeripheralService(
            uuid: teacherService,
            characteristics: [
              BlePeripheralCharacteristic(
                uuid: checkInCharacteristic,
                properties: [CharacteristicProperty.write],
                permissions: [PeripheralAttributePermission.writeable],
              ),
            ],
          ),
        );
        await startWindowsBleAdvertising(teacherService);
      } catch (_) {
        scanOnly = true;
        try {
          await UniversalBlePeripheral.stopAdvertising();
        } catch (_) {}
        try {
          await UniversalBlePeripheral.clearServices();
        } catch (_) {}
        UniversalBlePeripheral.setWriteRequestHandlers(null);
      }
      _scanSubscription = UniversalBle.scanStream.listen((device) {
        for (final uuid in device.services) {
          if (RollBeacon.tokenFromUuid(uuid) != null) {
            unawaited(onRollSeen(uuid));
          }
        }
      });
      await UniversalBle.startScan();
      _running = true;
      onStatus(
        scanOnly
            ? 'Windows Bluetooth scanning started. Students are confirmed when their beacons are detected.'
            : 'Windows Bluetooth scanning and check-in service started.',
      );
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Future<void> stop() async {
    _running = false;
    scanOnly = false;
    final subscription = _scanSubscription;
    _scanSubscription = null;
    if (subscription != null) await subscription.cancel();
    try {
      await UniversalBle.stopScan();
    } catch (_) {
      // The scan may not have started yet.
    }
    try {
      await UniversalBlePeripheral.stopAdvertising();
    } catch (_) {
      // Advertising may not have started yet.
    }
    try {
      await UniversalBlePeripheral.clearServices();
    } catch (_) {
      // Service setup may have failed.
    }
    UniversalBlePeripheral.setWriteRequestHandlers(null);
  }
}

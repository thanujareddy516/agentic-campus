import 'package:universal_ble/universal_ble.dart';

/// Windows reports service registration asynchronously, after addService returns.
Future<void> registerWindowsBleService(BlePeripheralService service) async {
  // The plugin already waits for the service-added callback and reports its
  // error. A second stream listener can miss that callback and time out.
  await UniversalBlePeripheral.addService(
    service,
    timeout: const Duration(seconds: 15),
  );
}

/// Wait for the Windows radio to confirm the service is actually on air.
Future<void> startWindowsBleAdvertising(String serviceUuid) async {
  await UniversalBlePeripheral.startAdvertising(services: [serviceUuid]);
  final deadline = DateTime.now().add(const Duration(seconds: 15));
  do {
    final state = await UniversalBlePeripheral.getAdvertisingState();
    if (state == PeripheralAdvertisingState.advertising) return;
    if (state == PeripheralAdvertisingState.error) {
      throw StateError('Windows Bluetooth could not start advertising.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  } while (DateTime.now().isBefore(deadline));
  throw StateError(
    'Windows did not start Bluetooth advertising. Check that this laptop supports BLE peripheral mode and Bluetooth is on.',
  );
}

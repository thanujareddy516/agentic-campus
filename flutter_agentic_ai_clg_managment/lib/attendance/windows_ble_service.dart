import 'package:universal_ble/universal_ble.dart';

/// Windows reports service registration asynchronously, after addService returns.
Future<void> registerWindowsBleService(BlePeripheralService service) async {
  final added = UniversalBlePeripheral.serviceAddedStream
      .timeout(const Duration(seconds: 15))
      .firstWhere(
        (event) => event.serviceId.toLowerCase() == service.uuid.toLowerCase(),
      );
  await UniversalBlePeripheral.addService(service);
  final event = await added;
  if (event.error != null) {
    throw StateError(
      'Windows could not register Bluetooth service: ${event.error}',
    );
  }
}

/// Wait for the Windows radio to confirm the service is actually on air.
Future<void> startWindowsBleAdvertising(String serviceUuid) async {
  await UniversalBlePeripheral.startAdvertising(services: [serviceUuid]);
  final state = await UniversalBlePeripheral.getAdvertisingState();
  if (state == PeripheralAdvertisingState.advertising) return;
  final event = await UniversalBlePeripheral.advertisingStateStream
      .timeout(const Duration(seconds: 15))
      .firstWhere(
        (event) =>
            event.state == PeripheralAdvertisingState.advertising ||
            event.state == PeripheralAdvertisingState.error,
      );
  if (event.state != PeripheralAdvertisingState.advertising) {
    throw StateError('Windows Bluetooth advertising failed: ${event.error}');
  }
}

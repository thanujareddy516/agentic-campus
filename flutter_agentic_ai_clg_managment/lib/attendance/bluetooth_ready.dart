import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

/// Checks Bluetooth before starting attendance on Android, iOS, and Windows.
Future<bool> ensureAttendanceBluetooth(BuildContext context) async {
  if (kIsWeb) {
    if (context.mounted) {
      await _showBluetoothMessage(
        context,
        'Bluetooth attendance is available in the Android, iOS, and Windows apps.',
      );
    }
    return false;
  }

  if (defaultTargetPlatform == TargetPlatform.windows) {
    try {
      final state = await UniversalBle.getBluetoothAvailabilityState();
      final capabilities = await UniversalBlePeripheral.getCapabilities();
      if (state == AvailabilityState.poweredOn &&
          capabilities.supportsPeripheralMode) {
        return true;
      }
      if (context.mounted) {
        await _showBluetoothMessage(
          context,
          state != AvailabilityState.poweredOn
              ? 'Turn on Bluetooth in Windows Settings, then try again.'
              : 'This laptop cannot host the Bluetooth check-in service.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        await _showBluetoothMessage(
          context,
          'Windows Bluetooth is unavailable: $error',
        );
      }
    }
    return false;
  }

  try {
    final ready = await const MethodChannel('ble_lab')
        .invokeMethod<bool>('ensureBluetoothReady');
    if (ready == true) return true;
    if (context.mounted) {
      await _showBluetoothMessage(
        context,
        defaultTargetPlatform == TargetPlatform.iOS
            ? 'Turn on Bluetooth in Control Center or Settings, allow Bluetooth access, then try again.'
            : 'Bluetooth is off or its permission was denied. Turn on Bluetooth, allow the requested permission, then try again.',
      );
    }
    return false;
  } on MissingPluginException {
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      if (context.mounted) {
        await _showBluetoothMessage(
          context,
          'Update the app to use Bluetooth attendance.',
        );
      }
      return false;
    }
    return false;
  } on PlatformException catch (error) {
    if (context.mounted) {
      await _showBluetoothMessage(
        context,
        error.message ?? 'Bluetooth is unavailable on this phone.',
      );
    }
    return false;
  }
}

Future<void> _showBluetoothMessage(BuildContext context, String message) =>
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bluetooth needed'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );

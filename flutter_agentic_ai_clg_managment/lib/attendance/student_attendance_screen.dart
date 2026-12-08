import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'roll_beacon.dart';

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({required this.profile, super.key});

  final Map<String, dynamic> profile;

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  static const _channel = MethodChannel('ble_lab');

  bool _broadcasting = false;
  bool _sending = false;
  bool _confirmed = false;
  String _status = '';

  String? get _roll =>
      RollBeacon.normalize(widget.profile['roll_number']?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (!mounted || call.method != 'log') return;

      final message = call.arguments.toString();
      setState(() {
        _status = message;
        if (message.contains('CHECK-IN written')) {
          _confirmed = true;
          _sending = false;
        } else if (message.contains('failed') || message.contains('missing')) {
          _sending = false;
        }
      });
    });
  }

  @override
  void dispose() {
    _channel.invokeMethod('stop');
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
    final roll = _roll;
    if (roll == null) {
      setState(() => _status = 'No valid roll number is assigned to your profile.');
      return;
    }

    try {
      await _channel.invokeMethod('startPeripheral', {
        'tokenUuid': RollBeacon.encode(roll),
        'fixedSvc': false,
        'readValue': Uint8List.fromList(roll.codeUnits),
      });
      if (mounted) {
        setState(() {
          _broadcasting = true;
          _confirmed = false;
          _status = 'Broadcasting $roll. Keep this screen open.';
        });
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth failed.');
    } on MissingPluginException {
      if (mounted) setState(() => _status = 'Bluetooth setup is not added yet.');
    }
  }

  Future<void> _checkIn() async {
    final roll = _roll;
    if (roll == null) return;

    setState(() {
      _sending = true;
      _confirmed = false;
      _status = 'Looking for the teacher’s phone…';
    });

    try {
      await _channel.invokeMethod('checkInToTeacher', {
        'payload': RollBeacon.checkIn(roll),
      });
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _status = e.message ?? 'Could not send confirmation.';
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _sending = false;
          _status = 'Bluetooth setup is not added yet.';
        });
      }
    }
  }

  Future<void> _stop() async {
    await _channel.invokeMethod('stop');
    if (mounted) {
      setState(() {
        _broadcasting = false;
        _sending = false;
        _confirmed = false;
        _status = 'Broadcast stopped.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roll = _roll;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Your roll number: ${roll ?? 'Not assigned'}'),
        const SizedBox(height: 16),
        if (!_broadcasting)
          FilledButton(
            onPressed: roll == null ? null : _start,
            child: const Text('Start broadcasting'),
          )
        else ...[
          OutlinedButton(onPressed: _stop, child: const Text('Stop broadcasting')),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending ? null : _checkIn,
            child: Text(_sending ? 'Sending…' : 'Send confirmation to teacher'),
          ),
        ],
        const SizedBox(height: 16),
        if (_confirmed) const Text('Confirmation sent to teacher'),
        Text(_status),
      ],
    );
  }
}
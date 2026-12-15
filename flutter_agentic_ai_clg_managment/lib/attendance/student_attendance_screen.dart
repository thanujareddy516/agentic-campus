import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/unisphere_service.dart';
import 'bluetooth_ready.dart';
import 'roll_beacon.dart';

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({
    required this.profile,
    required this.service,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  static const _channel = MethodChannel('ble_lab');

  bool _broadcasting = false;
  bool _sending = false;
  bool _requestDelivered = false;
  bool _preparingBluetooth = false;
  String _status = '';
  late Future<List<Map<String, dynamic>>> _records;

  String? get _roll =>
      RollBeacon.normalize(widget.profile['roll_number']?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    _records = widget.service.loadMyAttendance();
    _channel.setMethodCallHandler((call) async {
      if (!mounted || call.method != 'log') return;

      final message = call.arguments.toString();
      setState(() {
        _status = message;
        if (message.contains('CHECK-IN written')) {
          _requestDelivered = true;
          _sending = false;
          _status = 'Bluetooth check-in sent to the teacher. Tap Refresh to see your attendance.';
          _records = widget.service.loadMyAttendance();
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
      setState(
        () => _status = 'No valid roll number is assigned to your profile.',
      );
      return;
    }

    if (_preparingBluetooth) return;
    setState(() => _preparingBluetooth = true);
    final ready = await ensureAttendanceBluetooth(context);
    if (!mounted) return;
    setState(() => _preparingBluetooth = false);
    if (!ready) {
      setState(() => _status = 'Turn on Bluetooth to broadcast attendance.');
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
          _requestDelivered = false;
          _status = 'Broadcasting $roll. Keep this screen open.';
        });
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth failed.');
    } on MissingPluginException {
      if (mounted) {
        setState(() => _status = 'Bluetooth setup is not added yet.');
      }
    }
  }

  Future<void> _checkIn() async {
    final roll = _roll;
    if (roll == null || _preparingBluetooth) return;

    setState(() => _preparingBluetooth = true);
    final ready = await ensureAttendanceBluetooth(context);
    if (!mounted) return;
    setState(() => _preparingBluetooth = false);
    if (!ready) {
      setState(() => _status = 'Turn on Bluetooth to send your check-in.');
      return;
    }

    setState(() {
      _sending = true;
      _requestDelivered = false;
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
        _requestDelivered = false;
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
            onPressed: roll == null || _preparingBluetooth ? null : _start,
            child: const Text('Start broadcasting'),
          )
        else ...[
          OutlinedButton(
            onPressed: _stop,
            child: const Text('Stop broadcasting'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending || _preparingBluetooth ? null : _checkIn,
            child: Text(_sending ? 'Sending…' : 'Send confirmation to teacher'),
          ),
        ],
        const SizedBox(height: 16),
        if (_requestDelivered)
          const Text(
            'Check-in delivered to the teacher. Your attendance will appear when it is saved.',
          ),
        Text(_status),
        const Divider(height: 32),
        Row(
          children: [
            const Expanded(
              child: Text(
                'My attendance history',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: 'Refresh attendance',
              onPressed: () =>
                  setState(() => _records = widget.service.loadMyAttendance()),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _records,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Text('Could not load your attendance: ${snapshot.error}');
            }
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return const Text('No attendance has been recorded yet.');
            }
            return Column(
              children: [for (final row in rows) _attendanceRow(row)],
            );
          },
        ),
      ],
    );
  }

  Widget _attendanceRow(Map<String, dynamic> row) {
    final session = row['attendance_sessions'];
    final course = session is Map ? session['courses'] : null;
    final courseName = course is Map
        ? '${course['code'] ?? ''}  ${course['name'] ?? ''}'
        : 'Class';
    final present = row['status'] == 'present';
    final pending = !present && session is Map && session['closed_at'] == null;
    return Card(
      child: ListTile(
        leading: Icon(
          present
              ? Icons.check_circle
              : pending
              ? Icons.hourglass_empty
              : Icons.cancel_outlined,
          color: present
              ? Colors.green
              : pending
              ? Colors.orange
              : Colors.redAccent,
        ),
        title: Text(courseName),
        subtitle: Text(
          '${session is Map ? session['session_date'] ?? '' : ''}  •  ${present
              ? 'Present'
              : pending
              ? 'Pending'
              : 'Absent'}',
        ),
      ),
    );
  }
}

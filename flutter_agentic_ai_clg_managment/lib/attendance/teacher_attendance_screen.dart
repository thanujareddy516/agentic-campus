import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/unisphere_service.dart';
import 'roll_beacon.dart';

class TeacherAttendanceScreen extends StatefulWidget {
  const TeacherAttendanceScreen({required this.service, super.key});

  final UniSphereService service;

  @override
  State<TeacherAttendanceScreen> createState() =>
      _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen> {
  static const _channel = MethodChannel('ble_lab');

  late final Future<List<Map<String, dynamic>>> _courses;
  final Set<String> _seen = {};
  final Set<String> _confirmed = {};

  String? _courseId;
  String _status = '';
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _courses = widget.service.loadMyCourses('teacher');

    _channel.setMethodCallHandler((call) async {
      if (!mounted) return;

      if (call.method == 'log') {
        setState(() => _status = call.arguments.toString());
      } else if (call.method == 'rollSeen') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        final roll = RollBeacon.decode(data['uuid'].toString());
        if (roll != null) setState(() => _seen.add(roll));
      } else if (call.method == 'checkIn') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        final roll = RollBeacon.decodeCheckIn(data['payload'] as List<int>);
        if (roll != null) {
          setState(() {
            _seen.add(roll);
            _confirmed.add(roll);
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _channel.invokeMethod('stop');
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
    if (_courseId == null) return;

    try {
      await _channel.invokeMethod('startTeacherServer');
      await _channel.invokeMethod('startRollScan');
      if (mounted) {
        setState(() {
          _seen.clear();
          _confirmed.clear();
          _scanning = true;
          _status = 'Scanning for students…';
        });
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth failed.');
    } on MissingPluginException {
      if (mounted) setState(() => _status = 'Bluetooth setup is not added yet.');
    }
  }

  Future<void> _stop() async {
    await _channel.invokeMethod('stop');
    if (mounted) {
      setState(() {
        _scanning = false;
        _status = 'Scan stopped.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rolls = _seen.toList()..sort();

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _courses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Could not load courses: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final courses = snapshot.data!;
        if (courses.isEmpty) {
          return const Center(child: Text('No courses are assigned to this teacher.'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              value: _courseId,
              decoration: const InputDecoration(labelText: 'Course'),
              items: [
                for (final course in courses)
                  DropdownMenuItem(
                    value: course['id'].toString(),
                    child: Text('${course['code']} — ${course['name']}'),
                  ),
              ],
              onChanged: _scanning
                  ? null
                  : (value) => setState(() => _courseId = value),
            ),
            const SizedBox(height: 16),
            if (_scanning)
              OutlinedButton(
                onPressed: _stop,
                child: const Text('Stop recording'),
              )
            else
              FilledButton(
                onPressed: _courseId == null ? null : _start,
                child: const Text('Record attendance'),
              ),
            const SizedBox(height: 16),
            Text('Detected: ${rolls.length} • Confirmed: ${_confirmed.length}'),
            Text(_status),
            const Divider(),
            for (final roll in rolls)
              ListTile(
                leading: Icon(
                  _confirmed.contains(roll)
                      ? Icons.verified
                      : Icons.bluetooth_searching,
                  color: _confirmed.contains(roll)
                      ? Colors.green
                      : Colors.orange,
                ),
                title: Text(roll),
                subtitle: Text(
                  _confirmed.contains(roll)
                      ? 'Confirmation received'
                      : 'Bluetooth signal detected',
                ),
              ),
          ],
        );
      },
    );
  }
}
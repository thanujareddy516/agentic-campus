import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/unisphere_service.dart';
import 'attendance_presence_tracker.dart';
import '../widgets/attendance_signal.dart';
import '../widgets/motion.dart';
import 'roll_beacon.dart';

class TeacherAttendanceScreen extends StatefulWidget {
  const TeacherAttendanceScreen({
    required this.service,
    this.actionTourKey,
    super.key,
  });

  final UniSphereService service;
  final GlobalKey? actionTourKey;

  @override
  State<TeacherAttendanceScreen> createState() =>
      _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen> {
  static const _channel = MethodChannel('ble_lab');

  late final Future<List<Map<String, dynamic>>> _courses;
  final Set<String> _seen = {};
  final Set<String> _confirmed = {};
  final Set<String> _pending = {};
  final Set<String> _saving = {};
  final _presence = AttendancePresenceTracker();
  final _clock = Stopwatch();
  Timer? _ticker;
  int _minimumMinutes = 5;

  String? _courseId;
  String? _sessionId;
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
        final rssi = (data['rssi'] as num?)?.toInt();
        if (_scanning &&
            roll != null &&
            rssi != null &&
            rssi >= _presence.minimumRssi) {
          _presence.observe(roll, rssi, _clock.elapsed);
          setState(() => _seen.add(roll));
          unawaited(_maybeConfirm(roll));
        }
      } else if (call.method == 'checkIn') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        final roll = RollBeacon.decodeCheckIn(data['payload'] as List<int>);
        if (_scanning && roll != null) {
          setState(() {
            _seen.add(roll);
            _pending.add(roll);
            _status = 'Check-in received for $roll. Waiting for nearby time.';
          });
          unawaited(_maybeConfirm(roll));
        }
      }
    });
  }

  Future<void> _maybeConfirm(String roll) async {
    final sessionId = _sessionId;
    if (sessionId == null ||
        !_scanning ||
        !_pending.contains(roll) ||
        _confirmed.contains(roll) ||
        _saving.contains(roll)) {
      return;
    }
    if (!_presence.qualified(
      roll,
      _clock.elapsed,
      Duration(minutes: _minimumMinutes),
    )) {
      return;
    }

    _saving.add(roll);
    try {
      await widget.service.recordAttendanceCheckIn(
        sessionId: sessionId,
        rollNumber: roll,
      );
      if (mounted && _sessionId == sessionId) {
        setState(() {
          _confirmed.add(roll);
          _pending.remove(roll);
          _status =
              'Attendance saved for $roll after $_minimumMinutes minutes nearby.';
        });
      }
    } catch (error) {
      if (mounted && _sessionId == sessionId) {
        setState(() {
          _pending.remove(roll);
          _status = 'Could not save attendance for $roll: $error';
        });
      }
    } finally {
      _saving.remove(roll);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _clock.stop();
    _channel.invokeMethod('stop');
    if (_sessionId != null) {
      widget.service.closeAttendanceSession(_sessionId!).catchError((_) {});
    }
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
    if (_courseId == null) return;

    try {
      await _channel.invokeMethod('startTeacherServer');
      _sessionId = await widget.service.startAttendanceSession(_courseId!);
      await _channel.invokeMethod('startRollScan');
      _presence.clear();
      _clock
        ..reset()
        ..start();
      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _scanning) setState(() {});
      });
      if (mounted) {
        setState(() {
          _seen.clear();
          _confirmed.clear();
          _pending.clear();
          _saving.clear();
          _scanning = true;
          _status = 'Scanning for students. Keep this screen open.';
        });
      }
    } on PlatformException catch (e) {
      if (_sessionId != null) {
        await widget.service.closeAttendanceSession(_sessionId!);
      }
      _sessionId = null;
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth failed.');
    } on MissingPluginException {
      if (_sessionId != null) {
        await widget.service.closeAttendanceSession(_sessionId!);
      }
      _sessionId = null;
      if (mounted) {
        setState(() => _status = 'Bluetooth setup is not added yet.');
      }
    } catch (error) {
      if (_sessionId != null) {
        await widget.service.closeAttendanceSession(_sessionId!);
      }
      _sessionId = null;
      if (mounted) {
        setState(() => _status = 'Could not start attendance: $error');
      }
    }
  }

  Future<void> _stop() async {
    final sessionId = _sessionId;
    _sessionId = null;
    if (mounted) setState(() => _scanning = false);
    _ticker?.cancel();
    _ticker = null;
    _clock.stop();
    var stopError = false;
    try {
      await _channel.invokeMethod('stop');
    } catch (error) {
      stopError = true;
      if (mounted) setState(() => _status = 'Bluetooth could not stop: $error');
    }
    var closeError = false;
    if (sessionId != null) {
      try {
        await widget.service.closeAttendanceSession(sessionId);
      } catch (error) {
        closeError = true;
        if (mounted) {
          setState(
            () => _status = 'Attendance session could not close: $error',
          );
        }
      }
    }
    if (mounted && !closeError && !stopError) {
      setState(() => _status = 'Scan stopped.');
    }
  }

  String _presenceStatus(String roll) {
    if (_confirmed.contains(roll)) return 'Present: minimum time completed';
    final progress = _presence.progress(roll, _clock.elapsed);
    if (progress == null) return 'Signal lost; timer restarts when nearby';
    final remaining = Duration(minutes: _minimumMinutes) - progress;
    final seconds = remaining.inSeconds.clamp(0, 600);
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final prefix = _pending.contains(roll)
        ? 'Check-in received'
        : 'Signal detected';
    return '$prefix | $time remaining';
  }

  @override
  Widget build(BuildContext context) {
    final rolls = _seen.toList()..sort();

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _courses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('Could not load courses: ${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final courses = snapshot.data!;
        if (courses.isEmpty) {
          return const Center(
            child: Text('No courses are assigned to this teacher.'),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _courseId,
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
            DropdownButtonFormField<int>(
              initialValue: _minimumMinutes,
              decoration: const InputDecoration(
                labelText: 'Minimum continuous nearby time',
              ),
              items: [
                for (final minutes in const [1, 3, 5, 10])
                  DropdownMenuItem(
                    value: minutes,
                    child: Text('$minutes minute${minutes == 1 ? '' : 's'}'),
                  ),
              ],
              onChanged: _scanning
                  ? null
                  : (minutes) {
                      if (minutes != null) {
                        setState(() => _minimumMinutes = minutes);
                      }
                    },
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    AttendanceSignal(
                      active: _scanning,
                      confirmed: _confirmed.isNotEmpty,
                      size: 72,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: Text(
                          _confirmed.isNotEmpty
                              ? 'Bluetooth check-ins confirmed'
                              : _scanning
                              ? 'Scanning for student beacons'
                              : 'Ready to scan for student beacons',
                          key: ValueKey((_scanning, _confirmed.isNotEmpty)),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_scanning)
              OutlinedButton(
                onPressed: _stop,
                child: const Text('Stop recording'),
              )
            else
              FilledButton(
                key: widget.actionTourKey,
                onPressed: _courseId == null ? null : _start,
                child: const Text('Record attendance'),
              ),
            const SizedBox(height: 16),
            Text(
              'Detected: ${rolls.length} | Waiting: ${_pending.length} | Present: ${_confirmed.length}',
            ),
            Text(_status),
            const Divider(),
            ...staggeredWidgets(
              rolls,
              (roll) => ListTile(
                leading: Icon(
                  _confirmed.contains(roll)
                      ? Icons.verified
                      : Icons.bluetooth_searching,
                  color: _confirmed.contains(roll)
                      ? Colors.green
                      : Colors.orange,
                ),
                title: Text(roll),
                subtitle: Text(_presenceStatus(roll)),
              ),
            ),
          ],
        );
      },
    );
  }
}

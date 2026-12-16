import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/unisphere_service.dart';
import '../widgets/attendance_signal.dart';
import '../widgets/metal_fx.dart';
import '../widgets/motion.dart';
import 'bluetooth_ready.dart';
import 'manual_attendance_screen.dart';
import 'roll_beacon.dart';
import 'windows_attendance_ble.dart';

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
  bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  WindowsAttendanceBle? _windowsBle;

  late final Future<List<Map<String, dynamic>>> _courses;
  final Set<String> _seen = {};
  final Set<String> _confirmed = {};
  final Set<String> _confirmedTokens = {};
  final Set<String> _saving = {};
  final Map<String, DateTime> _seenTokens = {};
  final Map<String, DateTime> _pendingTokens = {};

  String? _courseId;
  String? _sessionId;
  String _status = '';
  bool _scanning = false;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    if (_isWindows) {
      _windowsBle = WindowsAttendanceBle(
        onRollSeen: _onRollSeen,
        onCheckIn: _onCheckIn,
        onStatus: (message) {
          if (mounted) setState(() => _status = message);
        },
      );
    }
    _courses = widget.service.loadMyCourses('teacher').then((courses) {
      if (courses.length == 1) {
        _courseId = courses.single['id'].toString();
      }
      return courses;
    });

    _channel.setMethodCallHandler((call) async {
      if (!mounted) return;

      if (call.method == 'log') {
        setState(() => _status = call.arguments.toString());
      } else if (call.method == 'rollSeen') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        await _onRollSeen(data['uuid'].toString());
      } else if (call.method == 'checkIn') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        await _onCheckIn(data['payload'] as List<int>);
      }
    });
  }

  Future<void> _onRollSeen(String uuid) async {
    final token = RollBeacon.tokenFromUuid(uuid);
    if (!_scanning || token == null) return;
    final now = DateTime.now();
    _forgetOldTokens(now);
    _seenTokens[token] = now;
    if (_isWindows && _windowsBle!.scanOnly) {
      await _saveCheckIn(token);
      return;
    }
    final pending = _pendingTokens.remove(token);
    if (pending != null && now.difference(pending).inSeconds < 15) {
      await _saveCheckIn(token);
    }
  }

  Future<void> _onCheckIn(List<int> payload) async {
    // Windows laptops that cannot advertise still prove proximity by writing
    // the token to the teacher's BLE GATT service.
    final directToken = RollBeacon.tokenFromDirectCheckIn(payload);
    if (_scanning && directToken != null) {
      await _saveCheckIn(directToken);
      return;
    }
    final token = RollBeacon.tokenFromCheckIn(payload);
    if (!_scanning || token == null) return;
    final now = DateTime.now();
    _forgetOldTokens(now);
    final seen = _seenTokens[token];
    if (seen != null && now.difference(seen).inSeconds < 15) {
      await _saveCheckIn(token);
    } else {
      _pendingTokens[token] = now;
    }
  }

  void _forgetOldTokens(DateTime now) {
    _seenTokens.removeWhere((_, seen) => now.difference(seen).inSeconds >= 15);
    _pendingTokens.removeWhere(
      (_, seen) => now.difference(seen).inSeconds >= 15,
    );
  }

  Future<void> _saveCheckIn(String token) async {
    final sessionId = _sessionId;
    if (sessionId == null ||
        !_scanning ||
        _confirmedTokens.contains(token) ||
        !_saving.add(token)) {
      return;
    }
    try {
      final roll = await widget.service.recordAttendanceCheckIn(
        sessionId: sessionId,
        token: token,
      );
      if (mounted && _sessionId == sessionId) {
        setState(() {
          _confirmedTokens.add(token);
          _seen.add(roll);
          _confirmed.add(roll);
          _status = 'Attendance saved for $roll.';
        });
      }
    } catch (error) {
      if (mounted && _sessionId == sessionId) {
        setState(() => _status = 'Could not verify Bluetooth check-in: $error');
      }
    } finally {
      _saving.remove(token);
      _seenTokens.remove(token);
      _pendingTokens.remove(token);
    }
  }

  @override
  void dispose() {
    if (_isWindows) {
      unawaited(_windowsBle!.stop());
    } else {
      _channel.invokeMethod<void>('stop').catchError((_) {});
    }
    if (_sessionId != null) {
      widget.service.closeAttendanceSession(_sessionId!).catchError((_) {});
    }
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
    if (_courseId == null || _starting) return;
    setState(() => _starting = true);

    try {
      final ready = await ensureAttendanceBluetooth(context);
      if (!mounted) return;
      if (!ready) {
        setState(() => _status = 'Turn on Bluetooth to record attendance.');
        return;
      }
      if (_isWindows) {
        await _windowsBle!.start();
      } else {
        await _channel.invokeMethod('startTeacherServer');
      }
      _sessionId = await widget.service.startAttendanceSession(_courseId!);
      if (!_isWindows) await _channel.invokeMethod('startRollScan');
      if (mounted) {
        setState(() {
          _seen.clear();
          _confirmed.clear();
          _confirmedTokens.clear();
          _saving.clear();
          _seenTokens.clear();
          _pendingTokens.clear();
          _scanning = true;
          _status = _isWindows && _windowsBle!.scanOnly
              ? 'Scanning for student beacons. Students are marked when detected; keep this screen open.'
              : 'Scanning for students. Keep this screen open.';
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
      if (_isWindows) await _windowsBle!.stop();
      if (_sessionId != null) {
        await widget.service.closeAttendanceSession(_sessionId!);
      }
      _sessionId = null;
      if (mounted) {
        setState(() => _status = 'Could not start attendance: $error');
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    final sessionId = _sessionId;
    _sessionId = null;
    if (mounted) setState(() => _scanning = false);
    var stopError = false;
    try {
      if (_isWindows) {
        await _windowsBle!.stop();
      } else {
        await _channel.invokeMethod('stop');
      }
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

  Future<void> _openManualAttendance(String courseName) async {
    final courseId = _courseId;
    if (courseId == null) return;
    final activeSessionId = _scanning ? _sessionId : null;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => ManualAttendanceScreen(
          service: widget.service,
          courseId: courseId,
          courseName: courseName,
          existingSessionId: activeSessionId,
        ),
      ),
    );
    if (saved != true ||
        !mounted ||
        activeSessionId == null ||
        _sessionId != activeSessionId) {
      return;
    }
    try {
      final records = await widget.service.loadAttendanceSessionRecords(
        activeSessionId,
      );
      if (!mounted || _sessionId != activeSessionId) return;
      setState(() {
        _confirmed.clear();
        for (final record in records) {
          if (record['status'] != 'present') continue;
          final roll = RollBeacon.normalize(
            record['roll_number']?.toString() ?? '',
          );
          if (roll != null) {
            _seen.add(roll);
            _confirmed.add(roll);
          }
        }
        _status = 'Manual attendance saved.';
      });
    } catch (error) {
      if (mounted) {
        setState(() => _status = 'Could not refresh attendance: $error');
      }
    }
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
              decoration: InputDecoration(
                labelText: 'Course',
                helperText: _courseId == null
                    ? 'Select a course to enable attendance actions.'
                    : null,
              ),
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
            if (kIsWeb) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text(
                    'Use the Android, iOS, macOS, or Windows app for Bluetooth scanning',
                  ),
                  subtitle: const Text(
                    'In Chrome, select a course and use manual attendance below.',
                  ),
                ),
              ),
            ],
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
                              ? 'Attendance recorded'
                              : kIsWeb
                              ? 'Use manual attendance in this browser'
                              : _scanning
                              ? 'Scanning for student beacons'
                              : 'Ready to scan for student beacons',
                          key: ValueKey((
                            kIsWeb,
                            _scanning,
                            _confirmed.isNotEmpty,
                          )),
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
              MetalFx(
                child: FilledButton(
                  key: widget.actionTourKey,
                  onPressed: kIsWeb || _courseId == null || _starting
                      ? null
                      : _start,
                  child: const Text('Record attendance'),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _courseId == null || _starting
                  ? null
                  : () {
                      final course = courses.firstWhere(
                        (item) => item['id'].toString() == _courseId,
                      );
                      _openManualAttendance(
                        '${course['code']}  ${course['name']}',
                      );
                    },
              icon: const Icon(Icons.edit_note),
              label: const Text('Mark attendance manually'),
            ),
            const SizedBox(height: 16),
            Text('Detected: ${rolls.length} | Confirmed: ${_confirmed.length}'),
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
                subtitle: Text(
                  _confirmed.contains(roll)
                      ? 'Confirmation received'
                      : 'Bluetooth signal detected',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

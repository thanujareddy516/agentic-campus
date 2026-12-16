import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/unisphere_service.dart';
import '../widgets/attendance_signal.dart';
import '../widgets/metal_fx.dart';
import '../widgets/motion.dart';
import 'bluetooth_ready.dart';
import 'roll_beacon.dart';
import 'windows_student_ble.dart';

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({
    required this.profile,
    required this.service,
    this.actionTourKey,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;
  final GlobalKey? actionTourKey;

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  static const _channel = MethodChannel('ble_lab');
  bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  WindowsStudentBle? _windowsBle;

  bool _broadcasting = false;
  bool _sending = false;
  bool _requestDelivered = false;
  bool _preparingBluetooth = false;
  Timer? _beaconRefresh;
  Timer? _confirmationPoll;
  bool _checkingConfirmation = false;
  String? _token;
  String? _sessionId;
  String _status = '';
  late Future<List<Map<String, dynamic>>> _records;

  String? get _roll =>
      RollBeacon.normalize(widget.profile['roll_number']?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    if (_isWindows) _windowsBle = WindowsStudentBle();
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
    _beaconRefresh?.cancel();
    _confirmationPoll?.cancel();
    if (_isWindows) {
      unawaited(_windowsBle!.stop());
    } else {
      _channel.invokeMethod<void>('stop').catchError((_) {});
    }
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _start() async {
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
      await _refreshBeacon();
      if (!_broadcasting) return;
      _beaconRefresh?.cancel();
      _beaconRefresh = Timer.periodic(const Duration(minutes: 4), (_) {
        if (!_sending) _refreshBeacon();
      });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth failed.');
    } on MissingPluginException {
      if (mounted) {
        setState(() => _status = 'Bluetooth setup is not added yet.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _status = 'Could not start attendance: $error');
      }
    }
  }

  Future<void> _refreshBeacon() async {
    try {
      final beacon = await widget.service.issueAttendanceBeacon();
      if (!mounted) return;
      if (beacon == null) {
        _beaconRefresh?.cancel();
        _confirmationPoll?.cancel();
        if (_isWindows) {
          await _windowsBle!.stop();
        } else {
          await _channel.invokeMethod<void>('stop');
        }
        if (mounted) {
          setState(() {
            _broadcasting = false;
            _token = null;
            _sessionId = null;
            _status = 'No open attendance session for your courses. Ask the teacher to start one.';
          });
        }
        return;
      }
      final token = beacon['token'].toString();
      if (_isWindows) {
        await _windowsBle!.startBeacon(token);
      } else {
        await _channel.invokeMethod('startPeripheral', {
          'tokenUuid': RollBeacon.uuidForToken(token),
          'fixedSvc': false,
          'readValue': Uint8List(0),
        });
      }
      if (mounted) {
        setState(() {
          _token = token;
          _sessionId = beacon['session_id'].toString();
          _broadcasting = true;
          _requestDelivered = false;
          _status = _isWindows && _windowsBle!.scanningOnly
              ? 'This laptop cannot broadcast. Use Confirm attendance with a teacher phone nearby.'
              : 'Broadcasting for ${beacon['course_name']}. Keep this screen open.';
        });
        _confirmationPoll?.cancel();
        _confirmationPoll = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _pollConfirmation(),
        );
      }
    } catch (error) {
      _beaconRefresh?.cancel();
      _confirmationPoll?.cancel();
      if (_isWindows) {
        await _windowsBle!.stop();
      } else {
        await _channel.invokeMethod<void>('stop').catchError((_) {});
      }
      if (mounted) {
        setState(() {
          _broadcasting = false;
          _token = null;
          _sessionId = null;
          _status = 'Could not refresh attendance signal: $error';
        });
      }
    }
  }

  Future<void> _pollConfirmation() async {
    final sessionId = _sessionId;
    if (sessionId == null || !_broadcasting || _checkingConfirmation) return;
    _checkingConfirmation = true;
    try {
      final records = await widget.service.loadMyAttendance();
      if (!mounted || _sessionId != sessionId) return;
      if (records.any(
        (row) =>
            row['session_id']?.toString() == sessionId &&
            row['status'] == 'present',
      )) {
        _beaconRefresh?.cancel();
        _confirmationPoll?.cancel();
        setState(() {
          _requestDelivered = true;
          _sending = false;
          _status = 'Attendance recorded by your teacher.';
          _records = Future.value(records);
        });
      }
    } catch (_) {
      // A temporary network error must not interrupt the BLE radio.
    } finally {
      _checkingConfirmation = false;
    }
  }

  Future<void> _checkIn() async {
    final token = _token;
    if (token == null || _preparingBluetooth) return;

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
      _status = _isWindows
          ? 'Looking for the teacher’s Bluetooth device…'
          : 'Looking for the teacher’s phone…';
    });

    try {
      if (_isWindows) {
        await _windowsBle!.checkIn(
          _windowsBle!.scanningOnly
              ? RollBeacon.directCheckInToken(token)
              : RollBeacon.checkInToken(token),
        );
        if (mounted) {
          setState(() {
            _requestDelivered = true;
            _sending = false;
            _status = 'Bluetooth check-in sent to the teacher. Tap Refresh to see your attendance.';
            _records = widget.service.loadMyAttendance();
          });
        }
      } else {
        await _channel.invokeMethod('checkInToTeacher', {
          'payload': RollBeacon.checkInToken(token),
        });
      }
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
    } catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _status = 'Could not send Bluetooth check-in: $error';
        });
      }
    }
  }

  Future<void> _stop() async {
    _beaconRefresh?.cancel();
    _confirmationPoll?.cancel();
    if (_isWindows) {
      await _windowsBle!.stop();
    } else {
      await _channel.invokeMethod('stop');
    }
    if (mounted) {
      setState(() {
        _broadcasting = false;
        _token = null;
        _sessionId = null;
        _sending = false;
        _requestDelivered = false;
        _status = 'Broadcast stopped.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roll = _roll;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.badge_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Roll number',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    roll ?? 'Not assigned',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer
                    .withValues(alpha: .58),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: .18),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AttendanceSignal(
                    active: _broadcasting,
                    confirmed: _requestDelivered,
                    size: 58,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Before check-in',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Turn on Bluetooth before you start attendance. Keep it on while broadcasting your beacon.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      alignment: Alignment.topCenter,
                      child: child,
                    ),
                  ),
                  child: !_broadcasting
                      ? SizedBox(
                          key: const ValueKey('attendance-start'),
                          width: double.infinity,
                          child: MetalFx(
                            child: FilledButton.icon(
                              key: widget.actionTourKey,
                              onPressed: _preparingBluetooth ? null : _start,
                              icon: const Icon(
                                Icons.bluetooth_searching_rounded,
                              ),
                              label: const Text('Start broadcasting'),
                              style: FilledButton.styleFrom(
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(52),
                              ),
                            ),
                          ),
                        )
                      : Column(
                          key: const ValueKey('attendance-active'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _stop,
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('Stop broadcasting'),
                            ),
                            const SizedBox(height: 10),
                            MetalFx(
                              child: FilledButton.icon(
                                onPressed:
                                    _sending ||
                                        _requestDelivered ||
                                        _preparingBluetooth
                                    ? null
                                    : _checkIn,
                                icon: _sending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Icon(
                                        _requestDelivered
                                            ? Icons.check_rounded
                                            : Icons.send_rounded,
                                      ),
                                label: Text(
                                  _sending
                                      ? 'Sending confirmation...'
                                      : _requestDelivered
                                      ? 'Check-in sent to teacher'
                                      : 'Confirm attendance with teacher',
                                ),
                                style: FilledButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(52),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_status.isNotEmpty)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Padding(
                  key: ValueKey(_status),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    _status,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: _requestDelivered
                          ? const Color(0xFF20A67A)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: _requestDelivered ? FontWeight.w700 : null,
                    ),
                  ),
                ),
              ),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _records,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Could not load your attendance.'),
                          const SizedBox(height: 8),
                          Text(
                            snapshot.error.toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => setState(
                                () => _records = widget.service
                                    .loadMyAttendance(),
                              ),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final rows = snapshot.data ?? [];
                final total = rows.length;
                final present = rows
                    .where((row) => row['status'] == 'present')
                    .length;
                final percentage = total == 0 ? 0.0 : present / total;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 32),
                    if (total > 0) ...[
                      _attendanceSummary(
                        present: present,
                        total: total,
                        value: percentage,
                      ),
                      const SizedBox(height: 22),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'My attendance history',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh attendance',
                          onPressed: () => setState(
                            () => _records = widget.service.loadMyAttendance(),
                          ),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (rows.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text('No attendance has been recorded yet.'),
                        ),
                      )
                    else
                      ...staggeredWidgets(rows, _attendanceRow),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _attendanceSummary({
    required int present,
    required int total,
    required double value,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: const Duration(milliseconds: 850),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) => SizedBox.square(
                dimension: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      backgroundColor: colors.primary.withValues(alpha: .12),
                      color: colors.primary,
                    ),
                    Text(
                      '${(progress * 100).round()}%',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Attendance this term',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '$present of $total recorded classes attended',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attendanceRow(Map<String, dynamic> row) {
    final session = row['attendance_sessions'];
    final course = session is Map ? session['courses'] : null;
    final courseName = course is Map
        ? [course['code'], course['name']]
              .where(
                (value) => value != null && value.toString().trim().isNotEmpty,
              )
              .join('  ')
        : '';
    final present = row['status'] == 'present';
    final pending = !present && session is Map && session['closed_at'] == null;
    final sessionDate = session is Map
        ? session['session_date']?.toString()
        : null;
    final checkedInAt = DateTime.tryParse(
      row['checked_in_at']?.toString() ?? '',
    )?.toLocal();
    final dateLabel = sessionDate?.isNotEmpty == true
        ? sessionDate!
        : checkedInAt == null
        ? 'Date unavailable'
        : '${checkedInAt.year}-${checkedInAt.month.toString().padLeft(2, '0')}-${checkedInAt.day.toString().padLeft(2, '0')}';
    final statusAndDate =
        '$dateLabel  |  ${present
            ? 'Present'
            : pending
            ? 'Pending'
            : 'Absent'}';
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
        title: Text(courseName.isEmpty ? 'Attendance record' : courseName),
        subtitle: Text(statusAndDate),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';

class ManualAttendanceScreen extends StatefulWidget {
  const ManualAttendanceScreen({
    required this.service,
    required this.courseId,
    required this.courseName,
    this.existingSessionId,
    super.key,
  });

  final UniSphereService service;
  final String courseId;
  final String courseName;
  final String? existingSessionId;

  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  List<Map<String, dynamic>> _students = [];
  final Set<String> _changedStudentIds = {};
  String? _sessionId;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _sessionId = widget.existingSessionId;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final students = _sessionId == null
          ? await widget.service.loadActiveCourseStudents(widget.courseId)
          : await widget.service.loadAttendanceSessionRecords(_sessionId!);
      students.sort((a, b) {
        final first = '${a['roll_number'] ?? ''} ${a['full_name'] ?? ''}';
        final second = '${b['roll_number'] ?? ''} ${b['full_name'] ?? ''}';
        return first.toLowerCase().compareTo(second.toLowerCase());
      });
      if (mounted) {
        setState(() {
          _students = students;
          _changedStudentIds.clear();
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Could not load the class list: $error';
          _loading = false;
        });
      }
    }
  }

  void _setPresent(int index, bool present) {
    setState(() {
      _students[index]['status'] = present ? 'present' : 'absent';
      _changedStudentIds.add(_students[index]['student_id'].toString());
    });
  }

  Future<void> _save() async {
    if (_saving || _students.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      _sessionId ??= await widget.service.startAttendanceSession(
        widget.courseId,
      );
      final presentIds = <String>{};
      final absentIds = <String>{};
      for (final student in _students) {
        final id = student['student_id'].toString();
        if (widget.existingSessionId != null &&
            !_changedStudentIds.contains(id)) {
          continue;
        }
        if (student['status'] == 'present') {
          presentIds.add(id);
        } else if (widget.existingSessionId != null) {
          absentIds.add(id);
        }
      }
      await widget.service.updateAttendanceStatuses(
        sessionId: _sessionId!,
        presentStudentIds: presentIds,
        absentStudentIds: absentIds,
      );
      if (widget.existingSessionId == null) {
        await widget.service.closeAttendanceSession(_sessionId!);
        _sessionId = null;
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save attendance: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    if (widget.existingSessionId == null && _sessionId != null) {
      widget.service.closeAttendanceSession(_sessionId!).catchError((_) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final present = _students
        .where((student) => student['status'] == 'present')
        .length;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Mark attendance manually')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _students.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.courseName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$present present of ${_students.length} students',
                        ),
                        const Text(
                          'Tap Save attendance to record the class.',
                        ),
                        if (_error != null)
                          Text(
                            _error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _students.isEmpty
                        ? const Center(
                            child: Text(
                              'No active students are enrolled in this course.',
                            ),
                          )
                        : ListView.builder(
                            itemCount: _students.length,
                            itemBuilder: (context, index) {
                              final student = _students[index];
                              final isPresent = student['status'] == 'present';
                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 3,
                                ),
                                child: SwitchListTile(
                                  title: Text(
                                    student['full_name']?.toString() ??
                                        'Student',
                                  ),
                                  subtitle: Text(
                                    '${student['roll_number'] ?? 'No roll number'}  •  ${isPresent ? 'Present' : 'Absent'}',
                                    style: TextStyle(
                                      color: isPresent
                                          ? Colors.green
                                          : Colors.red,
                                    ),
                                  ),
                                  value: isPresent,
                                  activeThumbColor: Colors.green,
                                  activeTrackColor: Colors.green.shade100,
                                  inactiveThumbColor: Colors.red,
                                  inactiveTrackColor: Colors.red.shade100,
                                  onChanged: _saving
                                      ? null
                                      : (value) => _setPresent(index, value),
                                ),
                              );
                            },
                          ),
                  ),
                  if (_students.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(
                            _saving ? 'Saving...' : 'Save attendance',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

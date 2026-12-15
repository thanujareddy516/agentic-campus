import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import '../widgets/motion.dart';

class TimetableEditorScreen extends StatefulWidget {
  const TimetableEditorScreen({
    required this.role,
    required this.service,
    super.key,
  });

  final String role;
  final UniSphereService service;

  @override
  State<TimetableEditorScreen> createState() => _TimetableEditorScreenState();
}

class _TimetableEditorScreenState extends State<TimetableEditorScreen> {
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late Future<List<Map<String, dynamic>>> _courses;
  late Future<List<Map<String, dynamic>>> _entries;
  late Future<List<Map<String, dynamic>>> _teachers;
  late Future<List<Map<String, dynamic>>> _classrooms;

  String? _courseId;
  String? _teacherId;
  String? _classroomId;
  int _day = 1;
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 0);
  String? _editingId;
  bool _saving = false;

  bool get _isAdmin => widget.role == 'admin';

  @override
  void initState() {
    super.initState();
    _courses = widget.service.loadMyCourses(widget.role);
    _entries = widget.service.loadTimetable(widget.role);
    _teachers = widget.service.loadTeachers();
    _classrooms = widget.service.loadClassrooms();
    if (!_isAdmin) _teacherId = widget.service.userId;
  }

  void _reload() {
    setState(() {
      _entries = widget.service.loadTimetable(widget.role);
      _courses = widget.service.loadMyCourses(widget.role);
    });
  }

  Future<void> _pickTime({required bool start}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _start = selected;
      } else {
        _end = selected;
      }
    });
  }

  String _timeValue(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute:00';
  }

  Future<void> _save() async {
    if (_courseId == null || _teacherId == null) {
      _message('Choose a course and teacher.');
      return;
    }
    final startMinutes = _start.hour * 60 + _start.minute;
    final endMinutes = _end.hour * 60 + _end.minute;
    if (endMinutes <= startMinutes) {
      _message('End time must be after start time.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.saveTimetableEntry(
        id: _editingId,
        courseId: _courseId!,
        teacherId: _teacherId!,
        classroomId: _classroomId,
        dayOfWeek: _day,
        startTime: _timeValue(_start),
        endTime: _timeValue(_end),
      );
      setState(() {
        _editingId = null;
        _start = const TimeOfDay(hour: 9, minute: 0);
        _end = const TimeOfDay(hour: 10, minute: 0);
      });
      _reload();
      _message('Timetable entry saved.');
    } catch (error) {
      _message('Could not save timetable: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _edit(Map<String, dynamic> row) {
    setState(() {
      _editingId = row['id'].toString();
      _courseId = row['course_id']?.toString();
      _teacherId = row['faculty_id']?.toString();
      _classroomId = row['classroom_id']?.toString();
      _day = int.tryParse(row['day_of_week'].toString()) ?? 1;
      _start = _parseTime(row['start_time']);
      _end = _parseTime(row['end_time']);
    });
  }

  TimeOfDay _parseTime(dynamic value) {
    final parts = value.toString().split(':');
    if (parts.length < 2) return const TimeOfDay(hour: 9, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete timetable entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (answer != true) return;
    try {
      await widget.service.deleteTimetableEntry(row['id'].toString());
      _reload();
    } catch (error) {
      _message('Could not delete entry: $error');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      _form(),
      const SizedBox(height: 12),
      const Text(
        'Current timetable',
        style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Text('Could not load timetable: ${snapshot.error}');
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(14),
              child: Text('No timetable entries are available.'),
            );
          }
          return Column(children: staggeredWidgets(rows, _entryCard));
        },
      ),
    ],
  );

  Widget _form() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _editingId == null
                ? 'Create a timetable entry'
                : 'Edit timetable entry',
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _courses,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load courses: ${snapshot.error}');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final courses = snapshot.data!;
              if (courses.isEmpty) {
                return const Text(
                  'No courses are assigned. Ask the Dean to add the first timetable entry.',
                );
              }
              _courseId ??= courses.first['id'].toString();
              return DropdownButtonFormField<String>(
                initialValue: _courseId,
                decoration: const InputDecoration(labelText: 'Course'),
                items: [
                  for (final course in courses)
                    DropdownMenuItem(
                      value: course['id'].toString(),
                      child: Text('${course['code']}  ${course['name']}'),
                    ),
                ],
                onChanged: (value) => setState(() => _courseId = value),
              );
            },
          ),
          if (_isAdmin) ...[
            const SizedBox(height: 8),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _teachers,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text('Could not load teachers: ${snapshot.error}');
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final teachers = snapshot.data!;
                if (teachers.isEmpty) {
                  return const Text(
                    'No active teacher accounts are available.',
                  );
                }
                _teacherId ??= teachers.first['id'].toString();
                return DropdownButtonFormField<String>(
                  initialValue: _teacherId,
                  decoration: const InputDecoration(labelText: 'Teacher'),
                  items: [
                    for (final teacher in teachers)
                      DropdownMenuItem(
                        value: teacher['id'].toString(),
                        child: Text(
                          teacher['full_name']?.toString() ?? 'Teacher',
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _teacherId = value),
                );
              },
            ),
          ],
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _day,
            decoration: const InputDecoration(labelText: 'Day'),
            items: [
              for (var i = 0; i < _days.length; i++)
                DropdownMenuItem(value: i + 1, child: Text(_days[i])),
            ],
            onChanged: (value) => setState(() => _day = value ?? 1),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _classrooms,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load rooms: ${snapshot.error}');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final rooms = snapshot.data!;
              return DropdownButtonFormField<String?>(
                initialValue: _classroomId,
                decoration: const InputDecoration(labelText: 'Room (optional)'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('No room selected'),
                  ),
                  for (final room in rooms)
                    DropdownMenuItem<String?>(
                      value: room['id'].toString(),
                      child: Text('${room['name']} ${room['building'] ?? ''}'),
                    ),
                ],
                onChanged: (value) => setState(() => _classroomId = value),
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            children: [
              OutlinedButton(
                onPressed: () => _pickTime(start: true),
                child: Text('Starts: ${_start.format(context)}'),
              ),
              OutlinedButton(
                onPressed: () => _pickTime(start: false),
                child: Text('Ends: ${_end.format(context)}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving...' : 'Save timetable'),
              ),
              if (_editingId != null)
                TextButton(
                  onPressed: () => setState(() => _editingId = null),
                  child: const Text('Cancel edit'),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _entryCard(Map<String, dynamic> row) {
    final course = row['courses'];
    final room = row['classrooms'];
    final teacher = row['profiles'];
    final dayIndex = (int.tryParse(row['day_of_week'].toString()) ?? 1) - 1;
    final dayName = dayIndex >= 0 && dayIndex < _days.length
        ? _days[dayIndex]
        : '';
    final courseName = course is Map
        ? '${course['code'] ?? ''}  ${course['name'] ?? ''}'
        : 'Course';
    final roomName = room is Map
        ? room['name']?.toString() ?? 'Room TBD'
        : 'Room TBD';
    final teacherName = teacher is Map
        ? teacher['full_name']?.toString() ?? ''
        : '';
    return Card(
      child: ListTile(
        title: Text(courseName),
        subtitle: Text(
          '$dayName  ${row['start_time']}–${row['end_time']}\n$roomName  $teacherName',
        ),
        isThreeLine: true,
        trailing: Wrap(
          children: [
            IconButton(
              tooltip: 'Edit',
              onPressed: () => _edit(row),
              icon: const Icon(Icons.edit_outlined),
            ),
            if (_isAdmin)
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _delete(row),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }
}

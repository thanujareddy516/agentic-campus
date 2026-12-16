import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/unisphere_service.dart';
import '../widgets/motion.dart';

String _localTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final date = MaterialLocalizations.of(context).formatMediumDate(local);
  return '$date, ${local.year} · ${TimeOfDay.fromDateTime(local).format(context)} (local time)';
}

String _submittedTime(BuildContext context, dynamic raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '');
  return date == null ? 'Unknown' : _localTime(context, date);
}

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({
    required this.profile,
    required this.service,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late Future<List<Map<String, dynamic>>> _assignments;
  late Future<List<Map<String, dynamic>>> _courses;
  final Map<String, Future<Map<String, dynamic>?>> _submissionLookups = {};
  String? _courseId;
  DateTime _dueAt = DateUtils.dateOnly(
    DateTime.now().add(const Duration(days: 7)),
  ).copyWith(hour: 23, minute: 59);
  bool _saving = false;

  String get _role => widget.profile['role']?.toString() ?? 'student';
  bool get _canCreate => _role == 'teacher' || _role == 'admin';

  @override
  void initState() {
    super.initState();
    _assignments = widget.service.loadAssignments();
    _courses = widget.service.loadMyCourses(_role);
  }

  Future<void> _reload() async {
    if (mounted) {
      setState(() {
        _submissionLookups.clear();
        _assignments = widget.service.loadAssignments();
      });
    }
  }

  Future<Map<String, dynamic>?> _submissionFor(String assignmentId) =>
      _submissionLookups.putIfAbsent(
        assignmentId,
        () => widget.service.loadMySubmission(assignmentId),
      );

  Future<void> _createAssignment() async {
    if (_courseId == null || _title.text.trim().isEmpty) return;
    if (!_dueAt.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a future deadline.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.createAssignment(
        courseId: _courseId!,
        title: _title.text.trim(),
        description: _description.text.trim(),
        dueAt: _dueAt,
      );
      _title.clear();
      _description.clear();
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Assignment published.')));
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit(Map<String, dynamic> assignment, DateTime due) async {
    final submission = await showDialog<_SubmissionData>(
      context: context,
      builder: (context) => _SubmissionDialog(due),
    );
    if (submission == null || !mounted) return;
    if (!DateTime.now().isBefore(due)) {
      _showError('The submission deadline has passed.');
      return;
    }

    try {
      await widget.service.submitAssignment(
        assignmentId: assignment['id'].toString(),
        courseId: assignment['course_id'].toString(),
        response: submission.response,
        fileName: submission.fileName,
        fileBytes: submission.fileBytes,
      );
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your work was submitted.')),
        );
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _showSubmissions(Map<String, dynamic> assignment) async {
    await showDialog<void>(
      context: context,
      builder: (context) =>
          _SubmissionsDialog(service: widget.service, assignment: assignment),
    );
  }

  Future<void> _deleteAssignment(Map<String, dynamic> assignment) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete assignment?'),
        content: const Text('Its submissions will also be removed.'),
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
    if (shouldDelete != true) return;
    try {
      await widget.service.deleteAssignment(assignment['id'].toString());
      await _reload();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _chooseDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt.isBefore(DateTime.now()) ? DateTime.now() : _dueAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _dueAt = picked.copyWith(hour: _dueAt.hour, minute: _dueAt.minute),
    );
  }

  Future<void> _chooseDueTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt),
      helpText: 'Submission deadline',
    );
    if (time == null || !mounted) return;
    setState(
      () => _dueAt = _dueAt.copyWith(hour: time.hour, minute: time.minute),
    );
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not complete this action: $error')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (_canCreate) _createForm(),
        const SizedBox(height: 10),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _assignments,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _SimpleError(error: snapshot.error!, onRetry: _reload);
            }
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return const Center(
                child: Text('No assignments have been posted.'),
              );
            }
            return Column(
              children: [...staggeredWidgets(rows, _assignmentCard)],
            );
          },
        ),
      ],
    );
  }

  Widget _createForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create an assignment',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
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
                  return const Text('No courses are assigned to this account.');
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
            const SizedBox(height: 10),
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Assignment title'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Instructions'),
            ),
            const SizedBox(height: 8),
            const Text('Submission deadline (local time)'),
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: _saving ? null : _chooseDueDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    MaterialLocalizations.of(context).formatShortDate(_dueAt),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _chooseDueTime,
                  icon: const Icon(Icons.schedule),
                  label: Text(TimeOfDay.fromDateTime(_dueAt).format(context)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              onPressed: _saving ? null : _createAssignment,
              icon: const Icon(Icons.publish),
              label: Text(_saving ? 'Publishing...' : 'Publish assignment'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _assignmentCard(Map<String, dynamic> assignment) {
    final course = assignment['courses'];
    final courseName = course is Map
        ? '${course['code'] ?? ''}  ${course['name'] ?? ''}'
        : 'Course';
    final due = DateTime.tryParse(assignment['due_at']?.toString() ?? '');
    final mayDelete =
        _role == 'admin' ||
        assignment['created_by']?.toString() ==
            widget.profile['id']?.toString();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              assignment['title']?.toString() ?? '',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              courseName,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(assignment['description']?.toString() ?? ''),
            const SizedBox(height: 8),
            Text(
              due == null
                  ? 'Deadline unavailable'
                  : 'Due ${_localTime(context, due)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (due != null)
                  _DeadlineAction(
                    due: due,
                    builder: (closed) {
                      if (_role != 'student') {
                        return closed
                            ? const Text('Past due')
                            : const SizedBox.shrink();
                      }
                      return FilledButton.icon(
                        onPressed: closed
                            ? null
                            : () => _submit(assignment, due),
                        icon: Icon(
                          closed ? Icons.lock_outline : Icons.upload_file,
                        ),
                        label: Text(
                          closed ? 'Submissions closed' : 'Submit work',
                        ),
                      );
                    },
                  ),
                if (_role == 'teacher' || _role == 'admin')
                  OutlinedButton.icon(
                    onPressed: () => _showSubmissions(assignment),
                    icon: const Icon(Icons.inbox_outlined),
                    label: const Text('View submissions'),
                  ),
                if (mayDelete)
                  IconButton(
                    tooltip: 'Delete assignment',
                    onPressed: () => _deleteAssignment(assignment),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            if (_role == 'student')
              FutureBuilder<Map<String, dynamic>?>(
                future: _submissionFor(assignment['id'].toString()),
                builder: (context, snapshot) {
                  if (!snapshot.hasData || snapshot.data == null) {
                    return const SizedBox.shrink();
                  }
                  final submission = snapshot.data!;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Submitted ${_submittedTime(context, submission['submitted_at'])}  •  Grade: ${submission['grade'] ?? 'Not reviewed'}',
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }
}

class _SubmissionData {
  const _SubmissionData(this.response, this.fileName, this.fileBytes);

  final String response;
  final String? fileName;
  final Uint8List? fileBytes;
}

class _SubmissionDialog extends StatefulWidget {
  const _SubmissionDialog(this.due);
  final DateTime due;

  @override
  State<_SubmissionDialog> createState() => _SubmissionDialogState();
}

class _SubmissionDialogState extends State<_SubmissionDialog> {
  final _response = TextEditingController();
  String? _fileName;
  Uint8List? _fileBytes;

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'ppt',
        'pptx',
        'txt',
        'png',
        'jpg',
        'jpeg',
      ],
    );
    if (result.isEmpty) return;
    final file = result.single;
    final bytes = await file.xFile.readAsBytes();
    if (bytes.length > 15 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please choose a file smaller than 15 MB.'),
          ),
        );
      }
      return;
    }
    setState(() {
      _fileName = file.name;
      _fileBytes = bytes;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Submit your work'),
    scrollable: true,
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Due ${_localTime(context, widget.due)}'),
          const SizedBox(height: 12),
          TextField(
            controller: _response,
            onChanged: (_) => setState(() {}),
            minLines: 4,
            maxLines: 7,
            decoration: const InputDecoration(
              labelText: 'Your answer or notes',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickFile,
            icon: const Icon(Icons.attach_file),
            label: Text(_fileName ?? 'Attach a file (optional)'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      _DeadlineAction(
        due: widget.due,
        builder: (closed) => FilledButton(
          onPressed:
              closed || (_response.text.trim().isEmpty && _fileBytes == null)
              ? null
              : () => Navigator.pop(
                  context,
                  _SubmissionData(_response.text.trim(), _fileName, _fileBytes),
                ),
          child: Text(closed ? 'Submissions closed' : 'Submit'),
        ),
      ),
    ],
  );

  @override
  void dispose() {
    _response.dispose();
    super.dispose();
  }
}

class _SubmissionsDialog extends StatefulWidget {
  const _SubmissionsDialog({required this.service, required this.assignment});

  final UniSphereService service;
  final Map<String, dynamic> assignment;

  @override
  State<_SubmissionsDialog> createState() => _SubmissionsDialogState();
}

class _SubmissionsDialogState extends State<_SubmissionsDialog> {
  late Future<List<Map<String, dynamic>>> _submissions;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _submissions = widget.service.loadSubmissions(
      widget.assignment['id'].toString(),
    );
  }

  Future<void> _grade(Map<String, dynamic> submission) async {
    final grade = TextEditingController(
      text: submission['grade']?.toString() ?? '',
    );
    final feedback = TextEditingController(
      text: submission['feedback']?.toString() ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review submission'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: grade,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Grade (0 to 100)',
                ),
              ),
              TextField(
                controller: feedback,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Feedback'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save != true) return;
    try {
      await widget.service.gradeSubmission(
        id: submission['id'].toString(),
        grade: grade.text.trim(),
        feedback: feedback.text.trim(),
      );
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save review: $error')),
        );
      }
    } finally {
      grade.dispose();
      feedback.dispose();
    }
  }

  Future<void> _openFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final url = await widget.service.createFileLink(path);
      await launchUrl(Uri.parse(url), mode: LaunchMode.platformDefault);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open file: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Submissions: ${widget.assignment['title']}'),
    content: SizedBox(
      width: 620,
      height: 440,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _submissions,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Could not load submissions: ${snapshot.error}'),
            );
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const Center(child: Text('No students have submitted yet.'));
          }
          return ListView(
            children: [
              for (final row in rows)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _studentName(row),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(row['response']?.toString() ?? ''),
                        if (row['file_path'] != null)
                          TextButton.icon(
                            onPressed: () =>
                                _openFile(row['file_path']?.toString()),
                            icon: const Icon(Icons.download),
                            label: const Text('Open attached file'),
                          ),
                        Text(
                          'Submitted: ${_submittedTime(context, row['submitted_at'])}',
                        ),
                        Text('Grade: ${row['grade'] ?? 'Not reviewed'}'),
                        if (row['feedback'] != null)
                          Text('Feedback: ${row['feedback']}'),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => _grade(row),
                            child: const Text('Review'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );

  String _studentName(Map<String, dynamic> row) {
    final student = row['profiles'];
    if (student is Map) {
      return '${student['full_name'] ?? 'Student'}  ${student['roll_number'] ?? ''}';
    }
    return 'Student';
  }
}

class _SimpleError extends StatelessWidget {
  const _SimpleError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('Could not load assignments: $error'),
      TextButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

class _DeadlineAction extends StatefulWidget {
  const _DeadlineAction({required this.due, required this.builder});
  final DateTime due;
  final Widget Function(bool closed) builder;

  @override
  State<_DeadlineAction> createState() => _DeadlineActionState();
}

class _DeadlineActionState extends State<_DeadlineAction>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    _timer?.cancel();
    final remaining = widget.due.difference(DateTime.now());
    final closed = remaining <= Duration.zero;
    if (!closed) {
      // Browser timers have a limited maximum delay.
      const day = Duration(days: 1);
      _timer = Timer(remaining > day ? day : remaining, () => setState(() {}));
    }
    return widget.builder(closed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }
}

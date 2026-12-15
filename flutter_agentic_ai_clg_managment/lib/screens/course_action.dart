import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../services/unisphere_service.dart';

class CourseAction extends StatelessWidget {
  const CourseAction({
    super.key,
    required this.service,
    required this.onChanged,
    this.course,
  });

  final UniSphereService service;
  final VoidCallback onChanged;
  final Map<String, dynamic>? course;

  Future<void> _open(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CourseDialog(service, course),
    );
    if (changed != true || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(course == null ? 'Course added.' : 'Course deleted.'),
      ),
    );
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    if (course != null) {
      return IconButton(
        tooltip: 'Delete course',
        color: Theme.of(context).colorScheme.error,
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _open(context),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FilledButton.icon(
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('Add course'),
      ),
    );
  }
}

class _CourseDialog extends StatefulWidget {
  const _CourseDialog(this.service, this.course);
  final UniSphereService service;
  final Map<String, dynamic>? course;

  @override
  State<_CourseDialog> createState() => _CourseDialogState();
}

class _CourseDialogState extends State<_CourseDialog> {
  final _form = GlobalKey<FormState>();
  late Future<List<Map<String, dynamic>>> _departments = widget.service
      .loadCourseDepartments();
  String _code = '';
  String _name = '';
  int _credits = 3;
  int? _semester;
  String? _department;
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    final course = widget.course;
    if (course == null) {
      if (!_form.currentState!.validate()) return;
      _form.currentState!.save();
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (course == null) {
        await widget.service.createCourse(
          code: _code,
          name: _name,
          credits: _credits,
          semester: _semester,
          departmentId: _department,
        );
      } else {
        await widget.service.deleteCourse(course['id'] as String);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is PostgrestException && error.code == '23505'
            ? 'That course code is already in use.'
            : course == null
            ? 'Could not add the course. Check your connection and permissions.'
            : 'Could not delete the course. Check your connection and deletion permissions.';
      });
    }
  }

  String? _range(String? text, int max) {
    final value = int.tryParse(text?.trim() ?? '');
    return value == null || value < 1 || value > max
        ? 'Enter a whole number from 1 to $max.'
        : null;
  }

  Widget _fields() => Form(
    key: _form,
    child: Column(
      children: [
        TextFormField(
          decoration: const InputDecoration(
            labelText: 'Course code',
            hintText: 'CS301',
          ),
          textCapitalization: TextCapitalization.characters,
          maxLength: 20,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter a course code.' : null,
          onSaved: (value) =>
              _code = value!.replaceAll(RegExp(r'\s+'), '').toUpperCase(),
        ),
        TextFormField(
          decoration: const InputDecoration(labelText: 'Course name'),
          maxLength: 120,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter a course name.' : null,
          onSaved: (value) => _name = value!.trim(),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _departments,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() {
                  _departments = widget.service.loadCourseDepartments();
                }),
                child: const Text('Retry loading departments'),
              );
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            return DropdownButtonFormField<String>(
              decoration: const InputDecoration(
                labelText: 'Department (optional)',
              ),
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('No department')),
                for (final row in snapshot.data!)
                  DropdownMenuItem(
                    value: row['id'] as String,
                    child: Text('${row['code']} · ${row['name']}'),
                  ),
              ],
              onChanged: (id) => _department = id == '' ? null : id,
            );
          },
        ),
        TextFormField(
          decoration: const InputDecoration(labelText: 'Credits'),
          keyboardType: TextInputType.number,
          initialValue: '3',
          validator: (value) => _range(value, 10),
          onSaved: (value) => _credits = int.parse(value!),
        ),
        TextFormField(
          decoration: const InputDecoration(labelText: 'Semester (optional)'),
          keyboardType: TextInputType.number,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? null : _range(value, 12),
          onSaved: (value) => _semester = int.tryParse(value ?? ''),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(
          course == null ? 'Add course' : 'Delete ${course['code']}?',
        ),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (course == null)
                AbsorbPointer(absorbing: _busy, child: _fields())
              else
                Text(
                  'Deleting ${course['name']} permanently removes its enrollments, timetable entries, announcements, materials, assignments, submissions, grades and attendance records for everyone. This cannot be undone.',
                ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: colors.error)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: course == null
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
            onPressed: _busy ? null : _save,
            child: Text(
              _busy
                  ? 'Saving…'
                  : course == null
                  ? 'Create course'
                  : 'Delete course',
            ),
          ),
        ],
      ),
    );
  }
}

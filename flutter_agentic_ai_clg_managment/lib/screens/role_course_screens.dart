import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import 'course_action.dart';
import '../widgets/motion.dart';

class TeacherStudentsScreen extends StatefulWidget {
  const TeacherStudentsScreen({required this.service, super.key});

  final UniSphereService service;

  @override
  State<TeacherStudentsScreen> createState() => _TeacherStudentsScreenState();
}

class _TeacherStudentsScreenState extends State<TeacherStudentsScreen> {
  late Future<List<Map<String, dynamic>>> _students;

  @override
  void initState() {
    super.initState();
    _students = widget.service.loadMyStudents();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _students,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _LoadError(
            onRetry: () =>
                setState(() => _students = widget.service.loadMyStudents()),
          );
        }
        final courses = _groupCourses(snapshot.data ?? []);
        if (courses.isEmpty) {
          return const _EmptyMessage(
            title: 'No students yet',
            message:
                'Students appear here when they enroll in a course you teach.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: [
            const _Heading(
              subtitle: 'Grouped by course and section. No filters needed.',
            ),
            ...staggeredWidgets(
              courses,
              (course) => _CourseCard(course: course, onEditSection: null),
            ),
          ],
        );
      },
    );
  }
}

class AdminCourseSectionsScreen extends StatefulWidget {
  const AdminCourseSectionsScreen({required this.service, super.key});

  final UniSphereService service;

  @override
  State<AdminCourseSectionsScreen> createState() =>
      _AdminCourseSectionsScreenState();
}

class _AdminCourseSectionsScreenState extends State<AdminCourseSectionsScreen> {
  late Future<List<Map<String, dynamic>>> _courses;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _courses = widget.service.loadAdminCourseSections();
  }

  Future<void> _editSection(Map<String, dynamic> student) async {
    final controller = TextEditingController(
      text: student['section']?.toString() ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set course section'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Section',
            hintText: 'For example, A or B',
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
    if (save == true) {
      await widget.service.updateEnrollmentSection(
        enrollmentId: student['enrollment_id'].toString(),
        section: controller.text,
      );
      if (mounted) setState(_reload);
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _courses,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _LoadError(onRetry: () => setState(_reload));
        }
        final courses = snapshot.data ?? [];
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: [
            const _Heading(
              subtitle: 'Open a course to review its roster and set sections.',
            ),
            CourseAction(
              service: widget.service,
              onChanged: () => setState(_reload),
            ),
            if (courses.isEmpty)
              const Text('No courses yet. Add your first course above.'),
            ...staggeredWidgets(
              courses,
              (course) => _CourseCard(
                course: course,
                onEditSection: _editSection,
                deleteAction: CourseAction(
                  service: widget.service,
                  course: course,
                  onChanged: () => setState(_reload),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.onEditSection,
    this.deleteAction,
  });

  final Widget? deleteAction;

  final Map<String, dynamic> course;
  final Future<void> Function(Map<String, dynamic> student)? onEditSection;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final students = List<Map<String, dynamic>>.from(
      course['students'] as List? ?? [],
    );
    final sections = _groupSections(students);

    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          child: Icon(Icons.menu_book_outlined, color: colors.primary),
        ),
        title: Text(
          '${course['code'] ?? ''} · ${course['name'] ?? ''}',
          style: TextStyle(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text('${students.length} enrolled'),
        children: [
          if (deleteAction != null)
            Align(alignment: Alignment.centerRight, child: deleteAction),
          if (students.isEmpty)
            const ListTile(title: Text('No students are enrolled yet.')),
          for (final section in sections.entries) ...[
            _SectionHeader(label: section.key),
            for (final student in section.value)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.person_outline),
                title: Text(student['full_name']?.toString() ?? 'Student'),
                subtitle: Text(
                  student['roll_number']?.toString() ?? 'No roll number',
                ),
                trailing: onEditSection == null
                    ? null
                    : IconButton(
                        tooltip: 'Edit section',
                        onPressed: () => onEditSection!(student),
                        icon: const Icon(Icons.edit_outlined),
                      ),
              ),
          ],
        ],
      ),
    );
  }
}

Map<String, List<Map<String, dynamic>>> _groupSections(
  List<Map<String, dynamic>> students,
) {
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final student in students) {
    final section = student['section']?.toString().trim();
    final label = section == null || section.isEmpty
        ? 'Section not set'
        : 'Section $section';
    groups.putIfAbsent(label, () => []).add(student);
  }
  return groups;
}

List<Map<String, dynamic>> _groupCourses(List<Map<String, dynamic>> students) {
  final groups = <String, Map<String, dynamic>>{};
  for (final student in students) {
    final course = student['course'] is Map
        ? Map<String, dynamic>.from(student['course'] as Map)
        : <String, dynamic>{};
    final key = course['code']?.toString() ?? 'unknown';
    groups.putIfAbsent(
      key,
      () => {
        'code': course['code'],
        'name': course['name'],
        'students': <Map<String, dynamic>>[],
      },
    );
    (groups[key]!['students'] as List<Map<String, dynamic>>).add(student);
  }
  final courses = groups.values.toList();
  courses.sort(
    (a, b) =>
        (a['code']?.toString() ?? '').compareTo(b['code']?.toString() ?? ''),
  );
  return courses;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading({required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 23,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Could not load course information.'),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

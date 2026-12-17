import 'package:material_ui/material_ui.dart';

import 'dart:async';

import '../services/unisphere_service.dart';

class TeacherSubmissionsPanel extends StatefulWidget {
  const TeacherSubmissionsPanel({
    required this.service,
    required this.onOpenCoursework,
    super.key,
  });

  final UniSphereService service;
  final VoidCallback onOpenCoursework;

  @override
  State<TeacherSubmissionsPanel> createState() =>
      _TeacherSubmissionsPanelState();
}

class _TeacherSubmissionsPanelState extends State<TeacherSubmissionsPanel> {
  late final Future<List<Map<String, dynamic>>> _submissions;

  @override
  void initState() {
    super.initState();
    _submissions = widget.service.loadTeacherSubmissionsToReview();
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _submissions,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              title: 'Submissions to review',
              icon: Icons.rate_review_outlined,
              trailing: snapshot.hasData ? '${rows.length}' : null,
            ),
            const SizedBox(height: 4),
            Text(
              'Ungraded work from your courses',
              style: _mutedStyle(context),
            ),
            const SizedBox(height: 12),
            if (snapshot.hasError)
              const Text('Submissions are temporarily unavailable.')
            else if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator()
            else if (rows.isEmpty)
              const Text('You’re up to date. No work needs review.')
            else ...[
              for (final row in rows.take(3))
                _DataRow(
                  icon: Icons.description_outlined,
                  title:
                      _nestedMap(row, 'assignments')['title']?.toString() ??
                      'Course submission',
                  subtitle: [
                    _nestedMap(row, 'profiles')['full_name']?.toString() ??
                        'Student',
                    _nestedMap(
                      _nestedMap(row, 'assignments'),
                      'courses',
                    )['code']?.toString() ?? '',
                  ].where((value) => value.isNotEmpty).join(' · '),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.onOpenCoursework,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: Text('Review ${rows.length} submission(s)'),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class PendingApprovalsPanel extends StatefulWidget {
  const PendingApprovalsPanel({
    required this.service,
    required this.onOpenAccounts,
    super.key,
  });

  final UniSphereService service;
  final VoidCallback onOpenAccounts;

  @override
  State<PendingApprovalsPanel> createState() => _PendingApprovalsPanelState();
}

class _PendingApprovalsPanelState extends State<PendingApprovalsPanel> {
  late Future<List<Map<String, dynamic>>> _accounts;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _accounts = widget.service.loadPendingAccounts();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _accounts = widget.service.loadPendingAccounts());
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _accounts,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? [];
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        final count = snapshot.hasError
            ? '—'
            : waiting
            ? '…'
            : accounts.length >= 100
            ? '100+'
            : '${accounts.length}';
        final names = accounts
            .take(2)
            .map((account) => account['full_name']?.toString() ?? '')
            .where((name) => name.isNotEmpty)
            .join(' · ');
        return Row(
          children: [
            const _PanelIcon(Icons.how_to_reg_outlined),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pending account approvals',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    snapshot.hasError
                        ? 'Approval requests are temporarily unavailable.'
                        : accounts.isEmpty && !waiting
                        ? 'No accounts are waiting for approval.'
                        : names,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _mutedStyle(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  count,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text('waiting', style: _mutedStyle(context)),
              ],
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Manage account approvals',
              onPressed: widget.onOpenAccounts,
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
          ],
        );
      },
    ),
  );
}

class PendingLeaveRequestsPanel extends StatefulWidget {
  const PendingLeaveRequestsPanel({
    required this.service,
    required this.onOpenLeave,
    super.key,
  });

  final UniSphereService service;
  final VoidCallback onOpenLeave;

  @override
  State<PendingLeaveRequestsPanel> createState() =>
      _PendingLeaveRequestsPanelState();
}

class _PendingLeaveRequestsPanelState extends State<PendingLeaveRequestsPanel> {
  late final Future<List<Map<String, dynamic>>> _requests;

  @override
  void initState() {
    super.initState();
    _requests = widget.service.loadLeaveRequests('admin').then(
      (rows) => rows.where((row) => row['status'] == 'pending').toList(),
    );
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _requests,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              title: 'Pending leave requests',
              icon: Icons.event_busy_outlined,
              trailing: snapshot.hasData ? '${rows.length}' : null,
            ),
            const SizedBox(height: 12),
            if (snapshot.hasError)
              const Text('Leave requests are temporarily unavailable.')
            else if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator()
            else if (rows.isEmpty)
              const Text('No leave requests are waiting for review.')
            else ...[
              for (final row in rows.take(3))
                _DataRow(
                  icon: Icons.person_outline_rounded,
                  title: _nestedMap(row, 'profiles')['full_name']?.toString() ??
                      'Student',
                  subtitle: [
                    _nestedMap(row, 'courses')['code']?.toString() ?? '',
                    row['reason']?.toString() ?? '',
                  ].where((value) => value.isNotEmpty).join(' · '),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.onOpenLeave,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: Text('Review ${rows.length} request(s)'),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class AtRiskStudentsPanel extends StatefulWidget {
  const AtRiskStudentsPanel({
    required this.service,
    required this.onOpenAttendance,
    super.key,
  });

  final UniSphereService service;
  final VoidCallback onOpenAttendance;

  @override
  State<AtRiskStudentsPanel> createState() => _AtRiskStudentsPanelState();
}

class _AtRiskStudentsPanelState extends State<AtRiskStudentsPanel> {
  late final Future<List<Map<String, dynamic>>> _students;

  @override
  void initState() {
    super.initState();
    _students = widget.service.loadAtRiskStudents();
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _students,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              title: 'Students at risk',
              icon: Icons.warning_amber_rounded,
              trailing: snapshot.hasData ? '${rows.length}' : null,
            ),
            const SizedBox(height: 4),
            Text('Below 75% in completed classes', style: _mutedStyle(context)),
            const SizedBox(height: 12),
            if (snapshot.hasError)
              const Text('Attendance data is temporarily unavailable.')
            else if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator()
            else if (widget.service.demoMode)
              const Text('Attendance history is not available in demo mode.')
            else if (rows.isEmpty)
              const Text('No students are currently below the threshold.')
            else ...[
              for (final row in rows.take(3))
                _DataRow(
                  icon: Icons.person_outline_rounded,
                  title: row['full_name']?.toString() ?? 'Student',
                  subtitle: [
                    row['roll_number']?.toString() ?? '',
                    '${row['attendance_percent']}% attendance',
                  ].where((value) => value.isNotEmpty).join(' · '),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.onOpenAttendance,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: const Text('Open attendance report'),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class CampusSnapshotPanel extends StatefulWidget {
  const CampusSnapshotPanel({required this.service, super.key});

  final UniSphereService service;

  @override
  State<CampusSnapshotPanel> createState() => _CampusSnapshotPanelState();
}

class _CampusSnapshotPanelState extends State<CampusSnapshotPanel> {
  late final Future<Map<String, int>> _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.service.loadCampusSnapshot();
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<Map<String, int>>(
      future: _snapshot,
      builder: (context, snapshot) {
        final values = snapshot.data ?? const <String, int>{};
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PanelHeading(
              title: 'Campus snapshot',
              icon: Icons.account_balance_outlined,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Students',
                    value: _metric(values, 'students', snapshot.hasError, waiting),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Faculty',
                    value: _metric(values, 'faculty', snapshot.hasError, waiting),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Courses',
                    value: _metric(values, 'courses', snapshot.hasError, waiting),
                  ),
                ),
              ],
            ),
            if (snapshot.hasError) ...[
              const SizedBox(height: 8),
              Text('Campus totals are temporarily unavailable.', style: _mutedStyle(context)),
            ],
          ],
        );
      },
    ),
  );
}

class CourseSectionPanel extends StatefulWidget {
  const CourseSectionPanel({
    required this.service,
    required this.onOpenCourses,
    super.key,
  });

  final UniSphereService service;
  final VoidCallback onOpenCourses;

  @override
  State<CourseSectionPanel> createState() => _CourseSectionPanelState();
}

class _CourseSectionPanelState extends State<CourseSectionPanel> {
  late final Future<List<Map<String, dynamic>>> _courses;

  @override
  void initState() {
    super.initState();
    _courses = widget.service.loadAdminCourseSections();
  }

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: _courses,
      builder: (context, snapshot) {
        final courses = snapshot.data ?? [];
        final sections = <String>{};
        for (final course in courses) {
          final enrollments = course['students'];
          if (enrollments is! List) continue;
          for (final enrollment in enrollments.whereType<Map>()) {
            final section = enrollment['section']?.toString().trim() ?? '';
            if (section.isNotEmpty) sections.add('${course['id']}:$section');
          }
        }
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PanelHeading(
              title: 'Courses & sections',
              icon: Icons.menu_book_outlined,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Courses',
                    value: _value(courses.length, snapshot.hasError, waiting),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Course sections',
                    value: _value(sections.length, snapshot.hasError, waiting),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.onOpenCourses,
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('Manage courses and sections'),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class AcademicCalendarPanel extends StatelessWidget {
  const AcademicCalendarPanel({
    required this.timetable,
    required this.onOpenTimetable,
    super.key,
  });

  final Future<List<Map<String, dynamic>>> timetable;
  final VoidCallback onOpenTimetable;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) => _PanelCard(
    child: FutureBuilder<List<Map<String, dynamic>>>(
      future: timetable,
      builder: (context, snapshot) {
        final counts = List<int>.filled(7, 0);
        for (final entry in snapshot.data ?? const []) {
          final day = int.tryParse(entry['day_of_week']?.toString() ?? '');
          if (day != null && day >= 1 && day <= 7) counts[day - 1]++;
        }
        final today = DateTime.now().weekday;
        final upcoming = [
          for (var offset = 0; offset < 7; offset++) (today - 1 + offset) % 7,
        ].where((day) => counts[day] > 0).take(5).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PanelHeading(
              title: 'Academic calendar',
              icon: Icons.calendar_month_outlined,
            ),
            const SizedBox(height: 4),
            Text(
              'Weekly timetable overview across campus',
              style: _mutedStyle(context),
            ),
            const SizedBox(height: 14),
            if (snapshot.hasError)
              const Text('The campus calendar is temporarily unavailable.')
            else if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator()
            else if (upcoming.isEmpty)
              const Text('No campus timetable entries are published yet.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final day in upcoming)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: day == today - 1
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        '${_weekdays[day]} · ${counts[day]} ${counts[day] == 1 ? 'class' : 'classes'}',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onOpenTimetable,
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('Open campus timetable'),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _PanelCard extends StatelessWidget {
  const _PanelCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading({
    required this.title,
    required this.icon,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _PanelIcon(icon),
      const SizedBox(width: 11),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      if (trailing != null)
        Text(
          trailing!,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
    ],
  );
}

class _PanelIcon extends StatelessWidget {
  const _PanelIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(label, style: _mutedStyle(context)),
    ],
  );
}

class _DataRow extends StatelessWidget {
  const _DataRow({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: _mutedStyle(context)),
            ],
          ),
        ),
      ],
    ),
  );
}

String _metric(Map<String, int> values, String key, bool hasError, bool waiting) =>
    hasError ? '—' : waiting ? '…' : '${values[key] ?? 0}';

String _value(int value, bool hasError, bool waiting) =>
    hasError ? '—' : waiting ? '…' : '$value';

TextStyle? _mutedStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

Map<String, dynamic> _nestedMap(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return {};
}

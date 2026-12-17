// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/unisphere_service.dart';
import 'dashboard_role_panels.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.profile,
    required this.service,
    required this.onOpenAi,
    required this.onOpenAttendance,
    required this.onOpenPage,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;
  final ValueChanged<String?> onOpenAi;
  final VoidCallback onOpenAttendance;
  final ValueChanged<String> onOpenPage;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final Future<List<Map<String, dynamic>>> _timetable;
  late final Future<List<Map<String, dynamic>>> _assignments;
  bool _showClassOverview = true;
  bool _showScheduleAndWork = true;

  String get _role => widget.profile['role']?.toString() ?? 'student';

  @override
  void initState() {
    super.initState();
    _timetable = widget.service.loadTimetable(_role);
    _assignments = widget.service.demoMode
        ? Future.value(<Map<String, dynamic>>[])
        : _role == 'student'
        ? widget.service.loadAssignments()
        : Future.value(<Map<String, dynamic>>[]);
    _loadDashboardPreferences();
  }

  Future<void> _loadDashboardPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showClassOverview =
          preferences.getBool('dashboard_class_overview') ?? true;
      _showScheduleAndWork =
          preferences.getBool('dashboard_schedule_work') ?? true;
    });
  }

  Future<void> _customizeDashboard() async {
    var showClass = _showClassOverview;
    var showSchedule = _showScheduleAndWork;
    final result = await showDialog<(bool, bool)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Customize your dashboard'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Attendance and next class'),
                value: showClass,
                onChanged: (value) => setDialogState(() => showClass = value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Today’s schedule and due soon'),
                value: showSchedule,
                onChanged: (value) =>
                    setDialogState(() => showSchedule = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (showClass, showSchedule)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _showClassOverview = result.$1;
      _showScheduleAndWork = result.$2;
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('dashboard_class_overview', result.$1);
    await preferences.setBool('dashboard_schedule_work', result.$2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = widget.profile['full_name']?.toString().trim();
    final greetingName = name == null || name.isEmpty ? 'there' : name;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 860;
        return ListView(
          padding: EdgeInsets.fromLTRB(wide ? 36 : 18, 16, wide ? 36 : 18, 28),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _EntranceCard(
                      delay: 0,
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Welcome back, $greetingName!',
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontSize: wide ? 36 : 28,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.1,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                          if (wide) ...[
                            const SizedBox(width: 20),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: .16,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.calendar_today_rounded,
                                    size: 18,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    MaterialLocalizations.of(context)
                                        .formatMediumDate(DateTime.now()),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_role == 'student') ...[
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Customize dashboard',
                              onPressed: _customizeDashboard,
                              icon: const Icon(
                                Icons.dashboard_customize_outlined,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_role == 'student') ...[
                      const SizedBox(height: 10),
                      _EntranceCard(delay: 1, child: _aiCard(context)),
                      if (_showClassOverview) ...[
                        const SizedBox(height: 14),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 165,
                                child: _EntranceCard(
                                  delay: 2,
                                  child: _attendanceCard(context),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 75,
                                child: _EntranceCard(
                                  delay: 3,
                                  child: _nextClassCard(context),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          _EntranceCard(
                            delay: 2,
                            child: _attendanceCard(context),
                          ),
                          const SizedBox(height: 14),
                          _EntranceCard(
                            delay: 3,
                            child: _nextClassCard(context),
                          ),
                        ],
                      ],
                      if (_showScheduleAndWork) ...[
                        const SizedBox(height: 16),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 165,
                                child: _EntranceCard(
                                  delay: 4,
                                  child: _scheduleCard(context),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 75,
                                child: _EntranceCard(
                                  delay: 5,
                                  child: _dueSoonCard(context),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          _EntranceCard(
                            delay: 4,
                            child: _scheduleCard(context),
                          ),
                          const SizedBox(height: 14),
                          _EntranceCard(
                            delay: 5,
                            child: _dueSoonCard(context),
                          ),
                        ],
                      ],
                    ] else if (_role == 'teacher') ...[
                      const SizedBox(height: 10),
                      _EntranceCard(delay: 1, child: _aiCard(context)),
                      const SizedBox(height: 14),
                      _EntranceCard(
                        delay: 2,
                        child: _attendanceCard(context),
                      ),
                      const SizedBox(height: 16),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _EntranceCard(
                                delay: 3,
                                child: TeacherSubmissionsPanel(
                                  service: widget.service,
                                  onOpenCoursework: () =>
                                      widget.onOpenPage('Coursework'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _EntranceCard(
                                delay: 4,
                                child: _scheduleCard(context),
                              ),
                            ),
                          ],
                        )
                      else ...[
                        _EntranceCard(
                          delay: 3,
                          child: TeacherSubmissionsPanel(
                            service: widget.service,
                            onOpenCoursework: () =>
                                widget.onOpenPage('Coursework'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _EntranceCard(delay: 4, child: _scheduleCard(context)),
                      ],
                    ] else ...[
                      const SizedBox(height: 10),
                      _EntranceCard(delay: 1, child: _aiCard(context)),
                      const SizedBox(height: 14),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  _EntranceCard(
                                    delay: 2,
                                    child: CampusSnapshotPanel(
                                      service: widget.service,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  _EntranceCard(
                                    delay: 3,
                                    child: PendingLeaveRequestsPanel(
                                      service: widget.service,
                                      onOpenLeave: () =>
                                          widget.onOpenPage('Leave'),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  _EntranceCard(
                                    delay: 4,
                                    child: PendingApprovalsPanel(
                                      service: widget.service,
                                      onOpenAccounts: () =>
                                          widget.onOpenPage('Manage Accounts'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                children: [
                                  _EntranceCard(
                                    delay: 2,
                                    child: AcademicCalendarPanel(
                                      timetable: _timetable,
                                      onOpenTimetable: () =>
                                          widget.onOpenPage('Timetable'),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  _EntranceCard(
                                    delay: 3,
                                    child: AtRiskStudentsPanel(
                                      service: widget.service,
                                      onOpenAttendance: () =>
                                          widget.onOpenPage('Attendance'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      else ...[
                        _EntranceCard(
                          delay: 2,
                          child: CampusSnapshotPanel(service: widget.service),
                        ),
                        const SizedBox(height: 14),
                        _EntranceCard(
                          delay: 3,
                          child: AcademicCalendarPanel(
                            timetable: _timetable,
                            onOpenTimetable: () =>
                                widget.onOpenPage('Timetable'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (!wide) ...[
                        _EntranceCard(
                          delay: 4,
                          child: PendingLeaveRequestsPanel(
                            service: widget.service,
                            onOpenLeave: () => widget.onOpenPage('Leave'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _EntranceCard(
                          delay: 5,
                          child: PendingApprovalsPanel(
                            service: widget.service,
                            onOpenAccounts: () =>
                                widget.onOpenPage('Manage Accounts'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _EntranceCard(
                          delay: 6,
                          child: AtRiskStudentsPanel(
                            service: widget.service,
                            onOpenAttendance: () =>
                                widget.onOpenPage('Attendance'),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _aiCard(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Card(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              primary.withValues(alpha: 0.055),
              theme.colorScheme.surface,
              theme.colorScheme.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const _PulseIndicator(),
                const SizedBox(width: 12),
                Text(
                  'AI assistant',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  'Ready to help',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              readOnly: true,
              onTap: () => widget.onOpenAi(null),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: switch (_role) {
                  'teacher' => 'Ask about teaching, coursework, or your classes…',
                  'admin' => 'Ask about campus operations, courses, or student services…',
                  _ => 'Ask about courses, assignments, or campus…',
                },
                hintStyle: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(4),
                  child: IconButton.filled(
                    tooltip: 'Open AI Assistant',
                    onPressed: () => widget.onOpenAi(null),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _PromptChip(
                  label: switch (_role) {
                    'teacher' => 'Plan a lesson',
                    'admin' => 'Review campus updates',
                    _ => 'Plan my study time',
                  },
                  onTap: () => widget.onOpenAi(
                    switch (_role) {
                      'teacher' => 'Help me plan a lesson',
                      'admin' => 'Summarize important campus updates',
                      _ => 'Plan my study time',
                    },
                  ),
                ),
                _PromptChip(
                  label: switch (_role) {
                    'teacher' => 'Prepare class materials',
                    'admin' => 'Draft an announcement',
                    _ => 'Summarize course notes',
                  },
                  onTap: () => widget.onOpenAi(
                    switch (_role) {
                      'teacher' => 'Help me prepare class materials',
                      'admin' => 'Help me draft a campus announcement',
                      _ => 'Summarize course notes',
                    },
                  ),
                ),
                _PromptChip(
                  label: switch (_role) {
                    'teacher' => 'Create assignment ideas',
                    'admin' => 'Summarize campus data',
                    _ => 'Check upcoming work',
                  },
                  onTap: () => widget.onOpenAi(
                    switch (_role) {
                      'teacher' => 'Suggest assignment ideas for my course',
                      'admin' => 'Help me understand campus data and trends',
                      _ => 'Check upcoming work',
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _attendanceCard(BuildContext context) {
    final theme = Theme.of(context);
    final role = _role;
    return _SurfaceCard(
      minHeight: 280,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _SectionEyebrow(
                  label: 'Bluetooth attendance',
                  icon: Icons.bluetooth,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Ready',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const _BeaconPulse(),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _timetable,
                      builder: (context, snapshot) {
                        final next = _nextClass(snapshot.data ?? const []);
                        final course = next == null
                            ? null
                            : _nested(next, 'courses')['name'];
                        return Text(
                          course?.toString() ?? 'Bluetooth check-in',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      role == 'student'
                          ? 'Roll number: ${widget.profile['roll_number'] ?? 'Student account'}'
                          : role == 'teacher'
                          ? 'Open a class session to scan nearby student beacons.'
                          : 'Review Bluetooth attendance sessions.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (role == 'student') ...[
                      const SizedBox(height: 14),
                      Text(
                        'Start broadcasting your Bluetooth beacon when your teacher opens attendance.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: widget.onOpenAttendance,
            child: Text(
              role == 'student' ? 'Start broadcasting' : 'Open attendance',
            ),
          ),
        ],
      ),
    );
  }

  Widget _nextClassCard(BuildContext context) {
    final theme = Theme.of(context);
    return _SurfaceCard(
      minHeight: 220,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            child: IgnorePointer(
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      theme.colorScheme.primary.withValues(alpha: 0.18),
                      theme.colorScheme.primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'NEXT CLASS',
                      style: theme.textTheme.labelMedium?.copyWith(
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    '···',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _timetable,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('Could not load your timetable.');
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const LinearProgressIndicator();
                  }
                  final entry = _nextClass(snapshot.data ?? []);
                  if (entry == null) {
                    return _HelpfulEmptyState(
                      message: 'Your next class will appear here when a timetable is published.',
                      actionLabel: 'Open timetable',
                      onPressed: () => widget.onOpenPage('Timetable'),
                    );
                  }
                  final course = _nested(entry, 'courses');
                  final classroom = _nested(entry, 'classrooms');
                  final faculty = _nested(entry, 'profiles');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course['name']?.toString() ?? 'Class',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          if (faculty['full_name'] != null)
                            faculty['full_name'].toString(),
                          if (classroom['name'] != null)
                            classroom['name'].toString(),
                        ].join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Text(
                            _formatClassTime(
                              entry['start_time']?.toString() ?? '',
                            ),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurfaceVariant,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _startsIn(_scheduledDate(entry)),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'On campus',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scheduleCard(BuildContext context) {
    final theme = Theme.of(context);
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _role == 'teacher'
                ? 'Today’s teaching schedule'
                : 'Today’s schedule',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _role == 'teacher'
                ? 'Classes assigned to your teaching account'
                : 'A clear view of your day',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _timetable,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not load your schedule.');
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              final rows = _todaySchedule(snapshot.data ?? []);
              if (rows.isEmpty) {
                return _HelpfulEmptyState(
                  message: 'No classes are scheduled today. Check your full timetable for what’s next.',
                  actionLabel: 'View timetable',
                  onPressed: () => widget.onOpenPage('Timetable'),
                );
              }
              return Column(
                children: rows.map((row) => _ScheduleItem(entry: row)).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _dueSoonCard(BuildContext context) {
    final theme = Theme.of(context);
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Due soon',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'A little progress goes a long way',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _assignments,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not load upcoming work.');
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              final rows = (snapshot.data ?? []).take(2).toList();
              if (rows.isEmpty) {
                return _HelpfulEmptyState(
                  message: 'You’re all caught up. New coursework will appear here when it’s assigned.',
                  actionLabel: 'Open coursework',
                  onPressed: () => widget.onOpenPage('Coursework'),
                );
              }
              return Column(
                children: rows
                    .map((row) => _AssignmentItem(assignment: row))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child, this.minHeight});
  final Widget child;
  final double? minHeight;

  @override
  Widget build(BuildContext context) => Card(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: minHeight == null ? 0 : minHeight! - 44,
      ),
      child: Padding(padding: const EdgeInsets.all(22), child: child),
    ),
  );
}

class _HelpfulEmptyState extends StatelessWidget {
  const _HelpfulEmptyState({
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 6),
      TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
        label: Text(actionLabel),
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
      ),
    ],
  );
}

class _EntranceCard extends StatelessWidget {
  const _EntranceCard({required this.child, required this.delay});
  final Widget child;
  final int delay;

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey('dashboard-card-$delay'), child: child);
}

class _PulseIndicator extends StatelessWidget {
  const _PulseIndicator();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF70C6A8)
        : const Color(0xFF2F967B);
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _BeaconPulse extends StatelessWidget {
  const _BeaconPulse();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Bluetooth attendance overview',
      child: SizedBox(
        width: 104,
        height: 104,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 94,
              height: 94,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colors.outlineVariant),
              ),
            ),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.bluetooth_searching_rounded,
                color: colors.primary,
                size: 32,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionEyebrow extends StatelessWidget {
  const _SectionEyebrow({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 8),
      Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          letterSpacing: 1.1,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _PromptChip extends StatefulWidget {
  const _PromptChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  State<_PromptChip> createState() => _PromptChipState();
}

class _PromptChipState extends State<_PromptChip> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed
            ? .98
            : _hovered
            ? 1.01
            : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: OutlinedButton(
          onPressed: widget.onTap,
          style: OutlinedButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surface
                .withValues(alpha: 0.72),
            side: BorderSide(
              color: _hovered
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: Theme.of(context).textTheme.labelSmall,
          ),
          child: Text(widget.label),
        ),
      ),
    ),
  );
}

class _ScheduleItem extends StatelessWidget {
  const _ScheduleItem({required this.entry});
  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final course = _nested(entry, 'courses');
    final classroom = _nested(entry, 'classrooms');
    final faculty = _nested(entry, 'profiles');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.48,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 55,
            child: Text(
              _formatScheduleTime(entry['start_time']?.toString() ?? ''),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course['name']?.toString() ?? 'Class',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (classroom['name'] != null) classroom['name'].toString(),
                    if (faculty['full_name'] != null)
                      faculty['full_name'].toString(),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignmentItem extends StatelessWidget {
  const _AssignmentItem({required this.assignment});
  final Map<String, dynamic> assignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final course = _nested(assignment, 'courses');
    final due = DateTime.tryParse(assignment['due_at']?.toString() ?? '');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.48,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.radio_button_unchecked,
            size: 18,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assignment['title']?.toString() ?? 'Coursework',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  course['name']?.toString() ?? 'Course',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (due != null)
            Text(
              _dueLabel(due),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

Map<String, dynamic> _nested(Map<String, dynamic> row, String key) {
  final value = row[key];
  return value is Map ? Map<String, dynamic>.from(value) : const {};
}

String _dueLabel(DateTime due) {
  final today = DateUtils.dateOnly(DateTime.now());
  final date = DateUtils.dateOnly(due.toLocal());
  if (date == today) return 'Today';
  if (date == today.add(const Duration(days: 1))) return 'Tomorrow';
  return '${date.day}/${date.month}';
}

String _formatClassTime(String value) {
  final parts = value.split(':');
  final hour = parts.isEmpty ? null : int.tryParse(parts[0]);
  final minute = parts.length < 2 ? 0 : int.tryParse(parts[1]) ?? 0;
  if (hour == null) return value;
  final period = hour >= 12 ? 'PM' : 'AM';
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$displayHour:${minute.toString().padLeft(2, '0')} $period';
}

String _formatScheduleTime(String value) {
  final parts = value.split(':');
  if (parts.length < 2) return value;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return value;
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

String _startsIn(DateTime start) {
  final minutes = start.difference(DateTime.now()).inMinutes;
  if (minutes <= 0) return 'Starting now';
  if (minutes < 60) return 'Starts in $minutes minutes';
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  if (remainingMinutes == 0) {
    return 'Starts in $hours ${hours == 1 ? 'hour' : 'hours'}';
  }
  return 'Starts in ${hours}h ${remainingMinutes}m';
}

List<Map<String, dynamic>> _todaySchedule(List<Map<String, dynamic>> entries) =>
    entries
        .where(
          (entry) =>
              int.tryParse(entry['day_of_week']?.toString() ?? '') ==
              DateTime.now().weekday,
        )
        .take(3)
        .toList();

Map<String, dynamic>? _nextClass(List<Map<String, dynamic>> entries) {
  if (entries.isEmpty) return null;
  final upcoming = [...entries]
    ..sort((a, b) => _scheduledDate(a).compareTo(_scheduledDate(b)));
  return upcoming.first;
}

DateTime _scheduledDate(Map<String, dynamic> entry) {
  final now = DateTime.now();
  final day =
      int.tryParse(entry['day_of_week']?.toString() ?? '') ?? now.weekday;
  var dayOffset = (day - now.weekday + 7) % 7;
  final time = entry['start_time']?.toString().split(':') ?? const [];
  final hour = time.isNotEmpty ? int.tryParse(time[0]) ?? 0 : 0;
  final minute = time.length > 1 ? int.tryParse(time[1]) ?? 0 : 0;
  var scheduled = DateTime(
    now.year,
    now.month,
    now.day + dayOffset,
    hour,
    minute,
  );
  if (!scheduled.isAfter(now)) {
    dayOffset += 7;
    scheduled = DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      hour,
      minute,
    );
  }
  return scheduled;
}

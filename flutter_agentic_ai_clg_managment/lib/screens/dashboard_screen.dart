import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import '../widgets/motion.dart';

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
  final VoidCallback onOpenAi;
  final VoidCallback onOpenAttendance;
  final ValueChanged<String> onOpenPage;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _aiMotion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat(reverse: true);
  late final Future<List<Map<String, dynamic>>> _timetable;
  late final Future<List<Map<String, dynamic>>> _assignments;

  String get _role => widget.profile['role']?.toString() ?? 'student';

  @override
  void initState() {
    super.initState();
    _timetable = widget.service.loadTimetable(_role);
    _assignments = widget.service.demoMode
        ? Future.value(<Map<String, dynamic>>[])
        : widget.service.loadAssignments();
  }

  @override
  void dispose() {
    _aiMotion.dispose();
    super.dispose();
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
                            child: Text(
                              'Welcome back, $greetingName!',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontSize: 36,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.1,
                                color: theme.colorScheme.onSurface,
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _EntranceCard(delay: 1, child: _aiCard(context)),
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
                      _EntranceCard(delay: 2, child: _attendanceCard(context)),
                      const SizedBox(height: 14),
                      _EntranceCard(delay: 3, child: _nextClassCard(context)),
                    ],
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
                      _EntranceCard(delay: 4, child: _scheduleCard(context)),
                      const SizedBox(height: 14),
                      _EntranceCard(delay: 5, child: _dueSoonCard(context)),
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
    return AnimatedBuilder(
      animation: _aiMotion,
      builder: (context, _) {
        final phase = _aiMotion.value;
        return Card(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                colors: [
                  primary.withValues(alpha: 0.075 + phase * 0.035),
                  theme.colorScheme.secondary.withValues(
                    alpha: 0.025 + phase * 0.015,
                  ),
                  theme.colorScheme.surface,
                ],
                begin: Alignment(-1 + phase * .24, -1),
                end: Alignment(1 - phase * .24, 1),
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
                  onTap: widget.onOpenAi,
                  style: theme.textTheme.bodyMedium,
                  decoration: InputDecoration(
                    hintText: 'Ask about courses, assignments, or campus…',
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
                        onPressed: widget.onOpenAi,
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
                      label: 'Plan my study time',
                      onTap: widget.onOpenAi,
                    ),
                    _PromptChip(
                      label: 'Summarize course notes',
                      onTap: widget.onOpenAi,
                    ),
                    _PromptChip(
                      label: 'Check upcoming work',
                      onTap: widget.onOpenAi,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
                    return Text(
                      'No timetable entries are available.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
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
            'Today’s schedule',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'A clear view of your day',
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
                return Text(
                  'No classes are scheduled for today.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              }
              return Column(
                children: [
                  ...staggeredWidgets(rows, (row) => _ScheduleItem(entry: row)),
                ],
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
                return Text(
                  'No upcoming work to show.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              }
              return Column(
                children: [
                  ...staggeredWidgets(
                    rows,
                    (row) => _AssignmentItem(assignment: row),
                  ),
                ],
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

class _EntranceCard extends StatefulWidget {
  const _EntranceCard({required this.child, required this.delay});
  final Widget child;
  final int delay;

  @override
  State<_EntranceCard> createState() => _EntranceCardState();
}

class _EntranceCardState extends State<_EntranceCard> {
  bool _visible = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(Duration(milliseconds: widget.delay * 100));
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: AnimatedScale(
      scale: _hovered ? 1.003 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : const Offset(0, 0.035),
        duration: const Duration(milliseconds: 440),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _visible ? 1 : 0,
          duration: const Duration(milliseconds: 440),
          curve: Curves.easeOut,
          child: AnimatedSlide(
            offset: _hovered ? const Offset(0, -0.006) : Offset.zero,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class _PulseIndicator extends StatefulWidget {
  const _PulseIndicator();

  @override
  State<_PulseIndicator> createState() => _PulseIndicatorState();
}

class _PulseIndicatorState extends State<_PulseIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF70C6A8)
        : const Color(0xFF2F967B);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulse = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.14 + pulse * 0.22),
                blurRadius: 4 + pulse * 8,
                spreadRadius: pulse * 2,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BeaconPulse extends StatefulWidget {
  const _BeaconPulse();

  @override
  State<_BeaconPulse> createState() => _BeaconPulseState();
}

class _BeaconPulseState extends State<_BeaconPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Bluetooth attendance overview',
      child: SizedBox(
        width: 104,
        height: 104,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final phase = _controller.value;
            final pulse = (1 + math.sin(phase * math.pi * 2)) / 2;
            return Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 94,
                  height: 94,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.primary.withValues(alpha: .15),
                    ),
                  ),
                ),
                Transform.scale(
                  scale: 1 + pulse * .035,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withValues(
                            alpha: .12 + pulse * .12,
                          ),
                          blurRadius: 16 + pulse * 7,
                          spreadRadius: 1 + pulse * 2,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.bluetooth_searching_rounded,
                      color: colors.primary,
                      size: 32,
                    ),
                  ),
                ),
              ],
            );
          },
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
            ? .96
            : _hovered
            ? 1.025
            : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: AnimatedSlide(
          offset: _hovered ? const Offset(0, -0.04) : Offset.zero,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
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
              shape: const StadiumBorder(),
              textStyle: Theme.of(context).textTheme.labelSmall,
            ),
            child: Text(widget.label),
          ),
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

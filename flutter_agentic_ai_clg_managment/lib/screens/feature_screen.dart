import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../attendance/attendance_screen.dart';
import '../services/unisphere_service.dart';
import 'course_action.dart';
import 'coursework_screen.dart';
import 'role_course_screens.dart';
import 'timetable_editor_screen.dart';
import '../widgets/motion.dart';
import '../widgets/metal_fx.dart';

class FeatureScreen extends StatelessWidget {
  const FeatureScreen({
    required this.page,
    required this.profile,
    required this.service,
    this.onNavigate,
    this.assistantComposerTourKey,
    this.attendanceActionTourKey,
    this.initialPrompt,
    super.key,
  });

  final String page;
  final Map<String, dynamic> profile;
  final UniSphereService service;

  /// Lets the AI agent open another screen (e.g. "go to attendance").
  final ValueChanged<String>? onNavigate;
  final GlobalKey? assistantComposerTourKey;
  final GlobalKey? attendanceActionTourKey;
  final String? initialPrompt;

  @override
  Widget build(BuildContext context) {
    return _buildPage(context);
  }

  Widget _buildPage(BuildContext context) {
    if (page == 'AI Assistant') {
      if (service.apiBaseUrl.isEmpty) {
        return const _NoticeScreen(
          icon: Icons.cloud_off_outlined,
          title: 'AI assistant is paused',
          message: 'The other Univerze screens can use Supabase directly. Add BACKEND_URL when the AI service is ready.',
        );
      }
      return AiAssistantScreen(
        service: service,
        role: profile['role']?.toString() ?? 'student',
        onNavigate: onNavigate,
        composerTourKey: assistantComposerTourKey,
        initialPrompt: initialPrompt,
      );
    }
    if (page == 'My Students') {
      return TeacherStudentsScreen(service: service);
    }
    if (page == 'My Courses' && profile['role'] == 'admin') {
      return AdminCourseSectionsScreen(service: service);
    }
    if (page == 'My Courses') {
      return _RoleDataScreen(
        page: page,
        role: profile['role']?.toString() ?? 'student',
        service: service,
      );
    }
    if (page == 'Apply for Leave') {
      return _LeaveForm(service: service);
    }
    if (page == 'Manage Timetable') {
      return TimetableEditorScreen(
        role: profile['role']?.toString() ?? 'student',
        service: service,
      );
    }
    if (page == 'Coursework') {
      return CourseworkScreen(profile: profile, service: service);
    }
    if (page == 'Attendance') {
      return AttendanceScreen(
        profile: profile,
        service: service,
        actionTourKey: attendanceActionTourKey,
      );
    }
    if (page == 'Unsupported') {
      return const _NoticeScreen(
        icon: Icons.pending_outlined,
        title: 'Feature pending backend support',
        message: 'This backend does not currently provide an endpoint or database table for this feature.',
      );
    }
    return _DataScreen(
      page: page,
      profile: profile,
      service: service,
      onNavigate: onNavigate,
    );
  }
}

class _RoleDataScreen extends StatefulWidget {
  const _RoleDataScreen({
    required this.page,
    required this.role,
    required this.service,
  });
  final String page;
  final String role;
  final UniSphereService service;

  @override
  State<_RoleDataScreen> createState() => _RoleDataScreenState();
}

class _RoleDataScreenState extends State<_RoleDataScreen> {
  late Future<List<Map<String, dynamic>>> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  void _refreshCourses() => setState(() {
    _data = _load();
  });

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.page == 'My Students') return widget.service.loadMyStudents();
    final courses = await widget.service.loadMyCourses(widget.role);
    if (widget.role != 'student' || courses.isEmpty) return courses;
    try {
      final totals = await widget.service.loadCourseAttendance();
      for (final course in courses) {
        final count = totals[course['id']];
        course['attendance'] = count == null || count.total == 0
            ? 'Attendance · No completed classes'
            : 'Attendance ${(100 * count.attended / count.total).round()}% · ${count.attended} of ${count.total} classes';
      }
    } catch (_) {
      // Keep course details available during an attendance service outage.
      for (final course in courses) {
        course['attendance'] = 'Attendance unavailable';
      }
    }
    return courses;
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return _ErrorBanner(
          message: _messageFor(snapshot.error!),
          onRetry: () => setState(() {
            _data = _load();
          }),
          centered: true,
        );
      }
      final rows = snapshot.data ?? [];
      if (rows.isEmpty && widget.role != 'teacher') {
        return _EmptyState(
          title: 'Nothing to show yet',
          message: widget.page == 'My Students'
              ? 'No students are enrolled in your courses yet.'
              : 'No courses are connected to this account yet.',
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.role == 'teacher'
                      ? 'Courses you created or teach.'
                      : 'Courses in your active enrollments.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (widget.role == 'teacher')
            CourseAction(service: widget.service, onChanged: _refreshCourses),
          if (rows.isEmpty)
            const Text('No courses yet. Add your first course above.'),
          if (widget.role == 'student')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => setState(() {
                  _data = _load();
                }),
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh attendance'),
              ),
            ),
          ...staggeredWidgets(
            rows,
            (row) => Card(
              child: ListTile(
                trailing:
                    widget.role == 'teacher' &&
                        row['created_by'] == widget.service.userId
                    ? CourseAction(
                        service: widget.service,
                        course: row,
                        onChanged: _refreshCourses,
                      )
                    : null,
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  child: Icon(
                    widget.page == 'My Students'
                        ? Icons.person_outline
                        : Icons.menu_book,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                title: Text(
                  widget.page == 'My Students'
                      ? row['full_name']?.toString() ?? 'Student'
                      : '${row['code'] ?? ''}  ${row['name'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.page == 'My Students'
                          ? '${row['roll_number'] ?? 'No roll number'}  •  ${_nested(row, 'course', 'code', '')}'
                          : 'Semester ${row['semester'] ?? 'not set'}  •  ${row['credits'] ?? '?'} credits',
                    ),
                    if (row['attendance'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          row['attendance'] as String,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _AnnouncementForm extends StatefulWidget {
  const _AnnouncementForm({required this.service, required this.role});
  final UniSphereService service;
  final String role;

  @override
  State<_AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends State<_AnnouncementForm> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  late Future<List<Map<String, dynamic>>> _courses;
  String? _courseId;
  bool _saving = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _courses = widget.service.loadMyCourses(widget.role);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _message = 'Add a title and announcement message.');
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await widget.service.createAnnouncement(
        title: _title.text.trim(),
        body: _body.text.trim(),
        courseId: _courseId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _message = _messageFor(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Add announcement'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: AbsorbPointer(
          absorbing: _saving,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Choose a course to notify its students, or choose Everyone.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Announcement',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _courses,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () => setState(() {
                        _courses = widget.service.loadMyCourses(widget.role);
                      }),
                      child: const Text('Retry loading courses'),
                    );
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  final courses = snapshot.data!;
                  return DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _courseId ?? '',
                    decoration: const InputDecoration(
                      labelText: 'Audience',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Everyone'),
                      ),
                      for (final course in courses)
                        DropdownMenuItem<String>(
                          value: course['id']?.toString(),
                          child: Text('${course['code']} — ${course['name']}'),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _courseId = value == '' ? null : value),
                  );
                },
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _courses,
          builder: (context, snapshot) => FilledButton.icon(
            onPressed: _saving || !snapshot.hasData ? null : _save,
            icon: const Icon(Icons.campaign_outlined),
            label: Text(_saving ? 'Publishing…' : 'Publish announcement'),
          ),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }
}

class _LeaveForm extends StatefulWidget {
  const _LeaveForm({required this.service});
  final UniSphereService service;

  @override
  State<_LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<_LeaveForm> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _reason = TextEditingController();
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _saving = false;
  String? _message;

  Future<void> _pickLeaveDate({required bool firstDay}) async {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final earliest = firstDay ? todayOnly : (_fromDate ?? todayOnly);
    final selected = await showDatePicker(
      context: context,
      initialDate: firstDay ? (_fromDate ?? todayOnly) : (_toDate ?? earliest),
      firstDate: earliest,
      lastDate: DateTime(today.year + 3, 12, 31),
      helpText: firstDay
          ? 'Choose the first day of leave'
          : 'Choose the last day of leave',
    );
    if (selected == null || !mounted) return;
    final value =
        '${selected.year.toString().padLeft(4, '0')}-'
        '${selected.month.toString().padLeft(2, '0')}-'
        '${selected.day.toString().padLeft(2, '0')}';
    setState(() {
      if (firstDay) {
        _fromDate = selected;
        _from.text = value;
        if (_toDate != null && _toDate!.isBefore(selected)) {
          _toDate = null;
          _to.clear();
        }
      } else {
        _toDate = selected;
        _to.text = value;
      }
      _message = null;
    });
  }

  Future<void> _submit() async {
    if (_from.text.trim().isEmpty ||
        _to.text.trim().isEmpty ||
        _reason.text.trim().isEmpty) {
      setState(() => _message = 'Select both dates and add a reason.');
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await widget.service.applyForLeave(
        fromDate: _from.text.trim(),
        toDate: _to.text.trim(),
        reason: _reason.text.trim(),
      );
      if (mounted) setState(() => _message = 'Leave request sent for review.');
    } catch (error) {
      if (mounted) setState(() => _message = _messageFor(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      TextField(
        controller: _from,
        readOnly: true,
        onTap: () => _pickLeaveDate(firstDay: true),
        decoration: InputDecoration(
          labelText: 'First day',
          hintText: 'Choose a date',
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: IconButton(
            tooltip: 'Choose first day',
            onPressed: () => _pickLeaveDate(firstDay: true),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _to,
        readOnly: true,
        onTap: () => _pickLeaveDate(firstDay: false),
        decoration: InputDecoration(
          labelText: 'Last day',
          hintText: 'Choose a date',
          prefixIcon: const Icon(Icons.event_available_outlined),
          suffixIcon: IconButton(
            tooltip: 'Choose last day',
            onPressed: () => _pickLeaveDate(firstDay: false),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _reason,
        minLines: 3,
        maxLines: 5,
        decoration: const InputDecoration(
          labelText: 'Reason',
          border: OutlineInputBorder(),
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 14),
      FilledButton.icon(
        onPressed: _saving ? null : _submit,
        icon: const Icon(Icons.send_outlined),
        label: Text(_saving ? 'Sending…' : 'Send leave request'),
      ),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_message!),
        ),
    ],
  );

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _reason.dispose();
    super.dispose();
  }
}

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    required this.service,
    required this.role,
    this.onNavigate,
    this.composerTourKey,
    this.initialPrompt,
    super.key,
  });
  final UniSphereService service;
  final String role;
  final ValueChanged<String>? onNavigate;
  final GlobalKey? composerTourKey;
  final String? initialPrompt;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _message = TextEditingController();
  late final _composerFocus = FocusNode(onKeyEvent: _onMessageKey);
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _conversations = [];
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _pendingActions = [];
  String? _conversationId;
  String? _error;
  bool _loading = false;
  bool _sending = false;
  bool _composerActive = false;

  /// A file the AI asked to choose or open, waiting for the user's click.
  Map<String, dynamic>? _fileAction;

  @override
  void initState() {
    super.initState();
    final prompt = widget.initialPrompt?.trim();
    if (prompt != null && prompt.isNotEmpty) _message.text = prompt;
    _composerFocus.addListener(() {
      if (mounted) setState(() => _composerActive = _composerFocus.hasFocus);
    });
    _loadConversations();
  }

  @override
  void didUpdateWidget(covariant AiAssistantScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prompt = widget.initialPrompt?.trim();
    if (prompt != null &&
        prompt.isNotEmpty &&
        prompt != oldWidget.initialPrompt) {
      _message.value = TextEditingValue(
        text: prompt,
        selection: TextSelection.collapsed(offset: prompt.length),
      );
      _composerFocus.requestFocus();
    }
  }

  Future<void> _loadConversations() async {
    try {
      final rows = await widget.service.loadConversations();
      if (mounted) setState(() => _conversations = rows);
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    }
  }

  KeyEventResult _onMessageKey(FocusNode node, KeyEvent event) {
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnter || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _send();
    return KeyEventResult.handled;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _openConversation(String id) async {
    setState(() {
      _loading = true;
      _error = null;
      _conversationId = id;
    });
    try {
      final messages = await widget.service.loadChatMessages(id);
      final actions = await widget.service.loadPendingActions(id);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _pendingActions = actions;
      });
      _scrollToBottom();
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _newChat() {
    setState(() {
      _conversationId = null;
      _messages = [];
      _pendingActions = [];
      _error = null;
      _fileAction = null;
    });
  }

  Future<void> _deleteConversation(Map<String, dynamic> conversation) async {
    final id = conversation['id']?.toString();
    if (id == null || id.isEmpty) return;
    final title = conversation['title']?.toString() ?? 'New chat';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this conversation?'),
        content: Text('“$title” and its messages will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.service.deleteConversation(id);
      if (!mounted) return;
      setState(() {
        _conversations.removeWhere((row) => row['id']?.toString() == id);
        if (_conversationId == id) {
          _conversationId = null;
          _messages = [];
          _pendingActions = [];
          _fileAction = null;
          _error = null;
        }
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Conversation deleted.')));
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
      _fileAction = null;
      _messages.add({'role': 'user', 'content': text, '_optimistic': true});
    });
    _message.clear();
    _scrollToBottom();
    try {
      final response = await widget.service.askAgent(
        text,
        conversationId: _conversationId,
      );
      if (!mounted) return;
      final id = response['conversation_id'] as String?;
      final reply = response['reply']?.toString();
      final pending = response['pending_action'];
      setState(() {
        _conversationId = id ?? _conversationId;
        final optimistic = _messages.lastIndexWhere(
          (row) => row['_optimistic'] == true,
        );
        if (optimistic != -1) _messages[optimistic].remove('_optimistic');
        if (pending is Map) {
          final action = Map<String, dynamic>.from(pending);
          _pendingActions.add(action);
          _messages.add({
            'role': 'assistant',
            'content': reply ?? '',
            'metadata': {'pending_action_id': action['id']},
          });
        } else if (reply != null) {
          _messages.add({'role': 'assistant', 'content': reply});
        }
        _sending = false;
      });
      _scrollToBottom();
      await _loadConversations();
      final appAction = response['app_action'];
      if (appAction is Map) {
        await _runAppAction(Map<String, dynamic>.from(appAction));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _messageFor(error);
          _messages.removeWhere((row) => row['_optimistic'] == true);
          _message.text = text;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Does what the AI agent asked the app to do.
  /// Opening a screen happens right away. Choosing or opening a FILE waits for
  /// the user's click on a button: browsers only allow file pickers and new tabs
  /// straight after a click, and the AI's reply arrives seconds later.
  Future<void> _runAppAction(Map<String, dynamic> action) async {
    if (action['type'] == 'open_screen') {
      final screen = action['screen']?.toString();
      if (screen != null) widget.onNavigate?.call(screen);
      return;
    }
    if (action['type'] == 'pick_file' || action['type'] == 'open_file') {
      if (mounted) setState(() => _fileAction = action);
    }
  }

  /// Runs when the user clicks "Choose file" / "Open file" in the chat.
  Future<void> _doFileAction() async {
    final action = _fileAction;
    if (action == null) return;
    setState(() {
      _fileAction = null;
      _sending = true;
      _error = null;
    });
    try {
      await _performFileAction(action);
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _performFileAction(Map<String, dynamic> action) async {
    switch (action['type']) {
      case 'open_file':
        final path = action['file_path']?.toString();
        if (path == null) return;
        final url = await widget.service.createFileLink(path);
        await launchUrl(Uri.parse(url), mode: LaunchMode.platformDefault);
        return;
      case 'pick_file':
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: List<String>.from(
            action['extensions'] as List? ?? const ['pdf', 'docx', 'txt'],
          ),
        );
        if (picked.isEmpty) {
          _showSnack('No file chosen.');
          return;
        }
        final file = picked.single;
        final bytes = await file.xFile.readAsBytes();
        switch (action['purpose']) {
          case 'chat_document':
            final result = await widget.service.uploadChatDocument(
              conversationId: _conversationId,
              fileName: file.name,
              fileBytes: bytes,
            );
            _conversationId =
                result['conversation_id'] as String? ?? _conversationId;
            if (_conversationId != null) {
              await _openConversation(_conversationId!);
            }
            await _loadConversations();
            return;
          case 'assignment_submission':
            await widget.service.submitAssignment(
              assignmentId: action['assignment_id'].toString(),
              courseId: action['course_id'].toString(),
              response: action['response']?.toString() ?? '',
              fileName: file.name,
              fileBytes: bytes,
            );
            _showSnack('✅ ${file.name} submitted for ${action['label']}.');
            return;
          case 'course_material':
            await widget.service.uploadCourseMaterial(
              courseId: action['course_id'].toString(),
              title: action['title']?.toString() ?? file.name,
              description: action['description']?.toString() ?? '',
              fileName: file.name,
              fileBytes: bytes,
            );
            _showSnack('✅ ${action['label']} uploaded.');
            return;
        }
    }
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _decide(String actionId, String decision) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.service.decideAction(actionId, decision);
      if (_conversationId != null) await _openConversation(_conversationId!);
      await _loadConversations();
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    final chat = Column(
      children: [
        if (!wide)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _sending ? null : _newChat,
                  icon: const Icon(Icons.add),
                  label: const Text('New chat'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _sending ? null : _showConversationHistory,
                  icon: const Icon(Icons.history),
                  label: const Text('Chat history'),
                ),
              ],
            ),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .018),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: _loading
                ? const Center(
                    key: ValueKey('assistant-loading'),
                    child: CircularProgressIndicator(),
                  )
                : _messages.isEmpty
                ? KeyedSubtree(
                    key: const ValueKey('assistant-welcome'),
                    child: _welcome(),
                  )
                : ListView.builder(
                    key: const ValueKey('assistant-conversation'),
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _messages.length) return _workingBubble();
                      final row = _messages[index];
                      final isUser = row['role'] == 'user';
                      final actionId = row['metadata'] is Map
                          ? (row['metadata'] as Map)['pending_action_id']
                                ?.toString()
                          : null;
                      Map<String, dynamic>? pending;
                      if (actionId != null) {
                        for (final action in _pendingActions) {
                          if (action['id'] == actionId) {
                            pending = action;
                            break;
                          }
                        }
                      }
                      return TweenAnimationBuilder<double>(
                        key: ValueKey('message-$index-${row['role']}'),
                        tween: Tween(begin: .0, end: 1),
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, child) => Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - t)),
                            child: child,
                          ),
                        ),
                        child: Align(
                          alignment: isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Card(
                              color: isUser
                                  ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                  : Theme.of(context).colorScheme.surface,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(15),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      // The AI writes **bold** in markdown; this screen shows plain text.
                                      (row['content']?.toString() ?? '')
                                          .replaceAll('**', ''),
                                      style: const TextStyle(height: 1.45),
                                    ),
                                    if (pending != null) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        pending['summary']?.toString() ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          FilledButton(
                                            onPressed: _sending
                                                ? null
                                                : () => _decide(
                                                    actionId!,
                                                    'confirm',
                                                  ),
                                            child: const Text('Confirm'),
                                          ),
                                          OutlinedButton(
                                            onPressed: _sending
                                                ? null
                                                : () => _decide(
                                                    actionId!,
                                                    'cancel',
                                                  ),
                                            child: const Text('Cancel'),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        'This confirmation expires after 10 minutes.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
        if (_fileAction != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(
                        _fileAction!['type'] == 'open_file'
                            ? Icons.description_outlined
                            : Icons.attach_file,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _fileAction!['type'] == 'open_file'
                              ? 'Open ${_fileAction!['file_name'] ?? 'the file'}'
                              : 'Choose a file to upload${_fileAction!['label'] != null ? ' for ${_fileAction!['label']}' : ''}',
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _fileAction = null),
                        child: const Text('Not now'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        onPressed: _sending ? null : _doFileAction,
                        icon: Icon(
                          _fileAction!['type'] == 'open_file'
                              ? Icons.open_in_new
                              : Icons.upload_file,
                        ),
                        label: Text(
                          _fileAction!['type'] == 'open_file'
                              ? 'Open file'
                              : 'Choose file',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_error != null)
          _ErrorBanner(
            message: _error!,
            onRetry: _conversationId == null
                ? _loadConversations
                : () => _openConversation(_conversationId!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: ConstrainedBox(
            key: widget.composerTourKey,
            constraints: const BoxConstraints(maxWidth: 850),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: _composerActive
                      ? Theme.of(context).colorScheme.primary
                            .withValues(alpha: .65)
                      : Theme.of(context).colorScheme.outlineVariant,
                  width: _composerActive ? 1.7 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: _composerActive ? .12 : .045),
                    blurRadius: _composerActive ? 24 : 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _message,
                      focusNode: _composerFocus,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 5,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Message Univerze…',
                        prefixIcon: const Icon(Icons.chat_outlined),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 17,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MetalFx(
                    variant: MetalVariant.circle,
                    innerShadow: true,
                    child: IconButton.filled(
                      tooltip: 'Send message',
                      onPressed: _sending ? null : _send,
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: _sending
                            ? const SizedBox(
                                key: ValueKey('assistant-sending'),
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.arrow_upward,
                                key: ValueKey('assistant-send'),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    if (!wide) return chat;
    return Row(
      children: [
        SizedBox(
          width: 278,
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Theme.of(context).colorScheme.primaryContainer
                          .withValues(alpha: .72),
                      Theme.of(context).colorScheme.surface,
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            Icons.psychology_alt_rounded,
                            color: Theme.of(context).colorScheme.onPrimary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Your AI space',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Ideas, answers, campus help',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _sending ? null : _newChat,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Start a new chat'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'RECENT CONVERSATIONS',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                letterSpacing: 1,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _conversations.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.forum_outlined,
                                size: 30,
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(alpha: .65),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Your conversations will appear here.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        itemCount: _conversations.length,
                        itemBuilder: (context, index) {
                          final row = _conversations[index];
                          final selected = row['id'] == _conversationId;
                          return TweenAnimationBuilder<double>(
                            key: ValueKey(row['id']),
                            tween: Tween(begin: .0, end: 1),
                            duration: Duration(
                              milliseconds: 260 + (index % 5) * 55,
                            ),
                            curve: Curves.easeOutCubic,
                            builder: (context, t, child) => Opacity(
                              opacity: t,
                              child: Transform.translate(
                                offset: Offset(-10 * (1 - t), 0),
                                child: child,
                              ),
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                          .withValues(alpha: .7)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: ListTile(
                                selected: selected,
                                leading: Icon(
                                  selected
                                      ? Icons.forum_rounded
                                      : Icons.chat_bubble_outline_rounded,
                                ),
                                title: Text(
                                  row['title']?.toString() ?? 'New chat',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: _sending
                                    ? null
                                    : () => _openConversation(
                                        row['id'].toString(),
                                      ),
                                trailing: IconButton(
                                  tooltip: 'Delete conversation',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                  onPressed: _sending
                                      ? null
                                      : () => _deleteConversation(row),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: chat),
      ],
    );
  }

  Widget _workingBubble() => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      liveRegion: true,
      label: 'AI is working on your reply',
      child: Card(
        color: Theme.of(context).colorScheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TypingDots(),
              SizedBox(width: 12),
              Text('Working on your reply...'),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _welcome() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const _AssistantOrb(),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer
                    .withValues(alpha: .72),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                'YOUR CAMPUS AI',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 17),
            Text(
              'How can I help you today?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: -.7,
              ),
            ),
            const SizedBox(height: 22),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Try asking',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (widget.role == 'teacher') ...[
                  _prompt('Show students in my courses'),
                  _prompt('Show pending leave requests for my courses'),
                  _prompt('Show my teaching timetable'),
                  _prompt('Help me post a course announcement'),
                ] else if (widget.role == 'student') ...[
                  _prompt('Show my timetable'),
                  _prompt('What are the latest announcements?'),
                  _prompt('Check my messages'),
                  _prompt('Show my leave requests'),
                  _prompt('Help me apply for leave'),
                ] else ...[
                  _prompt('Show the campus overview'),
                  _prompt('Show pending leave requests'),
                  _prompt('Show the latest announcements'),
                ],
              ],
            ),
            const SizedBox(height: 17),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Text(
                  'You stay in control of every action',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _showConversationHistory() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 420,
          child: _conversations.isEmpty
              ? const Center(child: Text('Your chats appear here.'))
              : ListView.builder(
                  itemCount: _conversations.length,
                  itemBuilder: (context, index) {
                    final chat = _conversations[index];
                    return ListTile(
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(chat['title']?.toString() ?? 'New chat'),
                      trailing: IconButton(
                        tooltip: 'Delete conversation',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _deleteConversation(chat),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        _openConversation(chat['id'].toString());
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _prompt(String text) => ActionChip(
    avatar: Icon(
      Icons.arrow_outward_rounded,
      size: 16,
      color: Theme.of(context).colorScheme.primary,
    ),
    backgroundColor: Theme.of(context).colorScheme.surface,
    side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    label: Text(text),
    onPressed: () {
      _message.text = text;
      _message.selection = TextSelection.collapsed(offset: text.length);
      _composerFocus.requestFocus();
    },
  );

  @override
  void dispose() {
    _message.dispose();
    _composerFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

class _AssistantOrb extends StatefulWidget {
  const _AssistantOrb();

  @override
  State<_AssistantOrb> createState() => _AssistantOrbState();
}

class _AssistantOrbState extends State<_AssistantOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TickerMode(
      enabled: !reduceMotion,
      child: SizedBox(
        width: 144,
        height: 144,
        child: AnimatedBuilder(
          animation: _motion,
          builder: (context, _) => Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size.square(144),
                painter: _AssistantOrbPainter(
                  phase: reduceMotion ? 0 : _motion.value,
                  primary: colors.primary,
                  secondary: colors.secondary,
                  outline: colors.outlineVariant,
                ),
              ),
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colors.primary.withValues(alpha: .22),
                      colors.primaryContainer,
                    ],
                  ),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: .2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: .12),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 34,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssistantOrbPainter extends CustomPainter {
  const _AssistantOrbPainter({
    required this.phase,
    required this.primary,
    required this.secondary,
    required this.outline,
  });

  final double phase;
  final Color primary;
  final Color secondary;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .39;
    final ringPaint = Paint()
      ..color = outline.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, ringPaint);

    final orbitPaint = Paint()
      ..color = primary.withValues(alpha: .22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.48);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 2.25,
        height: radius * 1.05,
      ),
      orbitPaint,
    );
    canvas.restore();

    final angle = phase * math.pi * 2;
    final orbitX = radius * 1.12;
    final orbitY = radius * .52;
    const orbitRotation = -.48;
    final localX = math.cos(angle) * orbitX;
    final localY = math.sin(angle) * orbitY;
    final dotCenter = Offset(
      center.dx +
          localX * math.cos(orbitRotation) -
          localY * math.sin(orbitRotation),
      center.dy +
          localX * math.sin(orbitRotation) +
          localY * math.cos(orbitRotation),
    );
    canvas.drawCircle(
      dotCenter,
      4.2,
      Paint()
        ..color = secondary
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(dotCenter, 3, Paint()..color = secondary);

    final accentAngle = -angle * .62 + 1.8;
    final accentCenter = Offset(
      center.dx + math.cos(accentAngle) * radius * .94,
      center.dy + math.sin(accentAngle) * radius * .94,
    );
    canvas.drawCircle(
      accentCenter,
      2.2,
      Paint()..color = primary.withValues(alpha: .72),
    );
  }

  @override
  bool shouldRepaint(covariant _AssistantOrbPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.outline != outline;
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  )..repeat();

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 38,
    height: 24,
    child: AnimatedBuilder(
      animation: _motion,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(3, (i) {
          final phase = (_motion.value * 3 - i).abs().clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(0, -4 * (1 - phase)),
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .35 + .65 * (1 - phase)),
                shape: BoxShape.circle,
              ),
            ),
          );
        }),
      ),
    ),
  );
}

class _DataScreen extends StatefulWidget {
  const _DataScreen({
    required this.page,
    required this.profile,
    required this.service,
    this.onNavigate,
  });
  final String page;
  final Map<String, dynamic> profile;
  final UniSphereService service;
  final ValueChanged<String>? onNavigate;

  @override
  State<_DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<_DataScreen> {
  late Future<List<Map<String, dynamic>>> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void didUpdateWidget(covariant _DataScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      _data = _load();
    }
  }

  Future<List<Map<String, dynamic>>> _load() {
    final role = widget.profile['role'].toString();
    switch (widget.page) {
      case 'Timetable':
        return widget.service.loadTimetable(role);
      case 'Announcements':
        return widget.service.loadAnnouncements();
      case 'Leave':
        return widget.service.loadLeaveRequests(role);
      case 'Messages':
        return widget.service.loadMessages();
      default:
        return Future.value([]);
    }
  }

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _addAnnouncement() async {
    final published = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AnnouncementForm(
        service: widget.service,
        role: widget.profile['role'] as String,
      ),
    );
    if (!mounted || published != true) return;
    _reload();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Announcement published.')));
  }

  Future<void> _changeLeaveRequest(
    Map<String, dynamic> row,
    String decision,
  ) async {
    final requestId = row['id']?.toString();
    if (requestId == null) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          decision == 'cancel'
              ? 'Cancel this request?'
              : '${decision == 'approved' ? 'Approve' : 'Reject'} this request?',
        ),
        content: Text(
          '${_nested(row, 'profiles', 'full_name', 'Student')} • ${_date(row['from_date'])} to ${_date(row['to_date'])}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      if (decision == 'cancel') {
        await widget.service.cancelLeaveRequest(requestId);
      } else {
        await widget.service.reviewLeaveRequest(
          requestId: requestId,
          decision: decision,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'cancel'
                ? 'Leave request cancelled.'
                : 'Leave request $decision.',
          ),
        ),
      );
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_messageFor(error))));
    }
  }

  Future<void> _editAnnouncement(Map<String, dynamic> row) async {
    final title = TextEditingController(text: row['title']?.toString() ?? '');
    final body = TextEditingController(text: row['body']?.toString() ?? '');
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit announcement'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              TextField(
                controller: body,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'Announcement'),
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
    if (save == true) {
      try {
        await widget.service.updateAnnouncement(
          id: row['id'].toString(),
          title: title.text.trim(),
          body: body.text.trim(),
        );
        _reload();
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not update announcement: $error')),
          );
        }
      }
    }
    title.dispose();
    body.dispose();
  }

  Future<void> _deleteAnnouncement(Map<String, dynamic> row) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete announcement?'),
        content: Text(row['title']?.toString() ?? ''),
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
      await widget.service.deleteAnnouncement(row['id'].toString());
      _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete announcement: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.page == 'Profile') {
      return _profile();
    }
    if (widget.page == 'Manage Accounts') {
      return _AccountManagement(service: widget.service);
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorBanner(
            message: _messageFor(snapshot.error!),
            onRetry: _reload,
            centered: true,
          );
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty && widget.page != 'Messages') {
          if (widget.page == 'Timetable') return _timetable(rows);
          if (widget.page == 'Announcements') return _announcements(rows);
          return _EmptyState(
            title: 'Nothing to show yet',
            message: _emptyMessage(),
          );
        }
        switch (widget.page) {
          case 'Timetable':
            return _timetable(rows);
          case 'Announcements':
            return _announcements(rows);
          case 'Leave':
            return _leave(rows);
          case 'Messages':
            return _messages(rows);
          default:
            return const SizedBox.shrink();
        }
      },
    );
  }

  String _emptyMessage() {
    switch (widget.page) {
      case 'Timetable':
        return 'No timetable entries are available for this account.';
      case 'Announcements':
        return 'There are no announcements you can view.';
      case 'Leave':
        return widget.profile['role'] == 'student'
            ? 'You have no leave requests.'
            : 'There are no requests to review.';
      default:
        return 'No messages are available.';
    }
  }

  Widget _timetable(List<Map<String, dynamic>> rows) {
    const days = [
      '',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _sectionAction(),
        if (rows.isEmpty)
          _EmptyState(title: 'No timetable yet', message: _emptyMessage()),
        ...staggeredWidgets(
          rows,
          (row) => Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  Icons.menu_book,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text(
                _nested(row, 'courses', 'name', 'Class'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${_dayName(days, row['day_of_week'])}  •  ${_time(row['start_time'])}–${_time(row['end_time'])}\n'
                '${_nested(row, 'courses', 'code', '')}  •  ${_nested(row, 'classrooms', 'name', 'Room TBD')}  •  ${_nested(row, 'profiles', 'full_name', 'Faculty TBD')}',
              ),
              isThreeLine: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _announcements(List<Map<String, dynamic>> rows) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      if (!widget.service.demoMode &&
          (widget.profile['role'] == 'teacher' ||
              widget.profile['role'] == 'admin'))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FilledButton.icon(
            onPressed: _addAnnouncement,
            icon: const Icon(Icons.add),
            label: const Text('Add announcement'),
          ),
        ),
      if (rows.isEmpty)
        _EmptyState(title: 'No announcements yet', message: _emptyMessage()),
      ...staggeredWidgets(
        rows,
        (row) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['title']?.toString() ?? '',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(row['body']?.toString() ?? ''),
                if (widget.profile['role'] == 'admin' ||
                    row['author_id']?.toString() == widget.service.userId)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Edit announcement',
                          onPressed: () => _editAnnouncement(row),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete announcement',
                          onPressed: () => _deleteAnnouncement(row),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  '${_nested(row, 'courses', 'code', 'Everyone')}  •  ${_nested(row, 'profiles', 'full_name', 'University')}  •  ${_date(row['created_at'])}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _sectionAction() {
    final role = widget.profile['role']?.toString() ?? 'student';
    final destination = switch (widget.page) {
      'Timetable' when role == 'teacher' || role == 'admin' =>
        'Manage Timetable',
      'Announcements'
          when (role == 'teacher' || role == 'admin') &&
              widget.service.client != null =>
        'Create Announcement',
      _ => null,
    };
    if (destination == null) return const SizedBox.shrink();
    final label = destination == 'Manage Timetable'
        ? 'Create timetable'
        : 'Create announcement';
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: FilledButton.icon(
          onPressed: () => widget.onNavigate?.call(destination),
          icon: Icon(
            destination == 'Manage Timetable'
                ? Icons.edit_calendar_outlined
                : Icons.add_alert_outlined,
          ),
          label: Text(label),
        ),
      ),
    );
  }

  Widget _leave(List<Map<String, dynamic>> rows) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          widget.profile['role'] == 'student'
              ? 'Your requests are listed here. Cancel a request while it is pending.'
              : 'Review leave requests from students in your courses.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      ...staggeredWidgets(
        rows,
        (row) => Card(
          child: ListTile(
            leading: Icon(
              _statusIcon(row['status']?.toString()),
              color: _statusColor(row['status']?.toString()),
            ),
            title: Text(
              '${_date(row['from_date'])} – ${_date(row['to_date'])}  •  ${row['status'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${_nested(row, 'courses', 'code', 'All classes')}  •  ${row['reason'] ?? ''}'
              '${widget.profile['role'] == 'student' ? '' : '\n${_nested(row, 'profiles', 'full_name', 'Student')} (${_nested(row, 'profiles', 'roll_number', 'No roll number')})'}'
              '${row['review_note'] == null ? '' : '\nReview note: ${row['review_note']}'}',
            ),
            trailing: row['status'] != 'pending'
                ? null
                : widget.profile['role'] == 'student'
                ? IconButton(
                    tooltip: 'Cancel request',
                    icon: const Icon(Icons.close),
                    onPressed: () => _changeLeaveRequest(row, 'cancel'),
                  )
                : PopupMenuButton<String>(
                    tooltip: 'Review request',
                    onSelected: (decision) =>
                        _changeLeaveRequest(row, decision),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'approved', child: Text('Approve')),
                      PopupMenuItem(value: 'rejected', child: Text('Reject')),
                    ],
                  ),
            isThreeLine: true,
          ),
        ),
      ),
    ],
  );

  Widget _messages(List<Map<String, dynamic>> rows) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      _ManualMessageComposer(service: widget.service, onSent: _reload),
      if (rows.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text('Your sent and received messages will appear here.'),
          ),
        ),
      ...staggeredWidgets(
        rows,
        (row) => Card(
          child: ListTile(
            leading: CircleAvatar(
              child: Icon(
                row['sender_id'] == widget.service.userId
                    ? Icons.call_made
                    : Icons.call_received,
              ),
            ),
            title: Text(
              row['sender_id'] == widget.service.userId
                  ? 'To ${_nested(row, 'recipient', 'full_name', 'user')}'
                  : 'From ${_nested(row, 'sender', 'full_name', 'user')}',
            ),
            subtitle: Text(row['body']?.toString() ?? ''),
            trailing: Text(_date(row['created_at'])),
          ),
        ),
      ),
    ],
  );

  Widget _profile() {
    final department = widget.profile['departments'];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    child: Icon(
                      Icons.person,
                      size: 35,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    widget.profile['full_name']?.toString() ?? 'Univerze user',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  Text(widget.profile['role']?.toString().toUpperCase() ?? ''),
                  const Divider(height: 28),
                  _profileRow('Email', widget.profile['email']),
                  _profileRow(
                    'Department',
                    department is Map ? department['name'] : null,
                  ),
                  // Semester is only for students (not teachers or the Dean).
                  if (widget.profile['role'] == 'student')
                    _profileRow('Semester', widget.profile['semester']),
                  _profileRow(
                    widget.profile['role'] == 'student'
                        ? 'Roll number'
                        : 'Employee ID',
                    widget.profile['role'] == 'student'
                        ? widget.profile['roll_number']
                        : widget.profile['employee_id'],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileRow(String label, dynamic value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: Text(value?.toString() ?? 'Not provided')),
      ],
    ),
  );
}

class _ManualMessageComposer extends StatefulWidget {
  const _ManualMessageComposer({required this.service, required this.onSent});

  final UniSphereService service;
  final VoidCallback onSent;

  @override
  State<_ManualMessageComposer> createState() => _ManualMessageComposerState();
}

class _ManualMessageComposerState extends State<_ManualMessageComposer> {
  final _body = TextEditingController();
  late final Future<List<Map<String, dynamic>>> _recipients = widget.service
      .loadMessageRecipients();
  String? _recipientId;
  String? _feedback;
  bool _sending = false;

  Future<void> _send(List<Map<String, dynamic>> recipients) async {
    final recipientId =
        _recipientId ??
        (recipients.isEmpty ? null : recipients.first['id']?.toString());
    if (recipientId == null) {
      setState(() => _feedback = 'No message recipients are available.');
      return;
    }
    if (_body.text.trim().isEmpty) {
      setState(() => _feedback = 'Write a message before sending.');
      return;
    }
    setState(() {
      _sending = true;
      _feedback = null;
    });
    try {
      await widget.service.sendMessage(
        recipientId: recipientId,
        body: _body.text,
      );
      if (!mounted) return;
      _body.clear();
      setState(() => _feedback = 'Message sent.');
      widget.onSent();
    } catch (error) {
      if (mounted) setState(() => _feedback = _messageFor(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.edit_note_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 9),
              Text(
                'Write a message',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _recipients,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return Text('Could not load recipients: ${snapshot.error}');
              }
              final List<Map<String, dynamic>> recipients =
                  snapshot.data ?? <Map<String, dynamic>>[];
              final selected =
                  _recipientId ??
                  (recipients.isEmpty
                      ? null
                      : recipients.first['id']?.toString());
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selected,
                    decoration: const InputDecoration(
                      labelText: 'To',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final recipient in recipients)
                        DropdownMenuItem(
                          value: recipient['id']?.toString(),
                          child: Text(
                            '${recipient['full_name'] ?? 'Campus member'} · ${recipient['role'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: recipients.isEmpty || widget.service.demoMode
                        ? null
                        : (value) => setState(() => _recipientId = value),
                  ),
                  if (recipients.isEmpty && !widget.service.demoMode) ...[
                    const SizedBox(height: 8),
                    Text(
                      'No people you can message are available for this account.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _body,
                    enabled: !_sending && !widget.service.demoMode,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Your message',
                      hintText: 'Write your message here…',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (widget.service.demoMode)
                    Text(
                      'Manual messaging is unavailable in demo mode.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed:
                          _sending ||
                              recipients.isEmpty ||
                              widget.service.demoMode
                          ? null
                          : () => _send(recipients),
                      icon: _sending
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                      label: Text(_sending ? 'Sending…' : 'Send message'),
                    ),
                  ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 8),
                    Text(_feedback!),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    ),
  );

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }
}

class _AccountManagement extends StatefulWidget {
  const _AccountManagement({required this.service});
  final UniSphereService service;

  @override
  State<_AccountManagement> createState() => _AccountManagementState();
}

class _AccountManagementState extends State<_AccountManagement> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _department = TextEditingController();
  final _roll = TextEditingController();
  final _employee = TextEditingController();
  final _semester = TextEditingController();
  final _courses = TextEditingController();
  final _newEmail = TextEditingController();
  String _action = 'create_user';
  String _role = 'student';
  bool _active = true;
  bool _busy = false;
  String? _message;
  bool _success = false;
  // New sign-ups waiting for the Dean's approval (inactive accounts).
  List<Map<String, dynamic>> _pending = [];
  String? _approving;

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    try {
      final result = await widget.service.manageUser({
        'action': 'list_pending',
      });
      final users = (result['users'] as List? ?? [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      if (mounted) setState(() => _pending = users);
    } catch (_) {
      // The list is a convenience; the form below still works without it.
    }
  }

  Future<void> _approve(String email) async {
    setState(() => _approving = email);
    try {
      await widget.service.manageUser({
        'action': 'set_active',
        'email': email,
        'active': true,
      });
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = '$email approved. They can now use Univerze.';
      });
      await _loadPending();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = _messageFor(error);
      });
    } finally {
      if (mounted) setState(() => _approving = null);
    }
  }

  Widget _pendingCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.how_to_reg_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Waiting for approval (${_pending.length})',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loadPending,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Text(
            'People who signed up themselves, plus deactivated accounts. '
            'Approve to let them use Univerze as a student; use Update account to change the role.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          if (_pending.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('No one is waiting.'),
            ),
          ...staggeredWidgets(
            _pending,
            (user) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(user['full_name']?.toString() ?? ''),
              subtitle: Text(
                '${user['email'] ?? ''} · ${user['role'] ?? 'student'}',
              ),
              trailing: FilledButton(
                onPressed: _approving == null
                    ? () => _approve(user['email'].toString())
                    : null,
                child: Text(
                  _approving == user['email'] ? 'Approving…' : 'Approve',
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _message = 'Enter the account email.');
      return;
    }
    if ((_action == 'create_user' || _action == 'update_user') &&
        _name.text.trim().isEmpty) {
      setState(() => _message = 'Enter the person\'s full name.');
      return;
    }
    final needsPassword = _action == 'create_user' || _action == 'set_password';
    if (needsPassword && _password.text.length < 8) {
      setState(() => _message = 'Password must be at least 8 characters.');
      return;
    }
    if (_action == 'update_user' &&
        _semester.text.trim().isNotEmpty &&
        int.tryParse(_semester.text.trim()) == null) {
      setState(() => _message = 'Semester must be a number.');
      return;
    }

    final body = <String, dynamic>{'action': _action, 'email': email};
    if (_action == 'create_user') {
      body.addAll({
        'password': _password.text,
        'full_name': _name.text.trim(),
        'role': _role,
        if (_department.text.trim().isNotEmpty)
          'department_code': _department.text.trim(),
        if (_semester.text.trim().isNotEmpty &&
            int.tryParse(_semester.text.trim()) != null)
          'semester': int.parse(_semester.text.trim()),
        if (_role == 'student' && _roll.text.trim().isNotEmpty)
          'roll_number': _roll.text.trim(),
        if (_role != 'student' && _employee.text.trim().isNotEmpty)
          'employee_id': _employee.text.trim(),
        if (_role == 'student' && _courses.text.trim().isNotEmpty)
          'course_codes': _courses.text
              .split(',')
              .map((code) => code.trim())
              .where((code) => code.isNotEmpty)
              .toList(),
      });
    } else if (_action == 'update_user') {
      // Send every field: an empty box clears that detail.
      body.addAll({
        'full_name': _name.text.trim(),
        'role': _role,
        'department_code': _department.text.trim(),
        if (_role == 'student') ...{
          'semester': int.tryParse(_semester.text.trim()) ?? '',
          'roll_number': _roll.text.trim(),
        },
        if (_role != 'student') 'employee_id': _employee.text.trim(),
        if (_newEmail.text.trim().isNotEmpty)
          'new_email': _newEmail.text.trim(),
      });
    } else if (_action == 'set_password') {
      body['password'] = _password.text;
    } else {
      body['active'] = _active;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.service.manageUser(body);
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = result['success'] != true
            ? 'The server did not confirm the change.'
            : _action == 'update_user'
            ? 'Account updated.'
            : 'Account request completed.';
        if (_action == 'set_active') _loadPending();
        if (_action == 'update_user' && _newEmail.text.trim().isNotEmpty) {
          _email.text = _newEmail.text.trim();
          _newEmail.clear();
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = _messageFor(error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "Update account": fill the form with the person's current details.
  Future<void> _loadDetails() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _message = 'Enter the account email first.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.service.manageUser({
        'action': 'get_user',
        'email': email,
      });
      final user = Map<String, dynamic>.from(result['user'] as Map);
      if (!mounted) return;
      setState(() {
        _name.text = user['full_name']?.toString() ?? '';
        _role = user['role']?.toString() ?? 'student';
        _department.text = user['department_code']?.toString() ?? '';
        _semester.text = user['semester']?.toString() ?? '';
        _roll.text = user['roll_number']?.toString() ?? '';
        _employee.text = user['employee_id']?.toString() ?? '';
        _newEmail.clear();
        _success = true;
        _message = 'Details loaded. Edit them and press Submit.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = _messageFor(error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      Text(
        'Dean account tools',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'These actions use POST /admin/users. The backend permits them only for the admin role.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 14),
      _pendingCard(),
      const SizedBox(height: 18),
      DropdownButtonFormField<String>(
        initialValue: _action,
        decoration: const InputDecoration(
          labelText: 'Account action',
          border: OutlineInputBorder(),
        ),
        items: const [
          DropdownMenuItem(value: 'create_user', child: Text('Create account')),
          DropdownMenuItem(value: 'update_user', child: Text('Update account')),
          DropdownMenuItem(value: 'set_password', child: Text('Set password')),
          DropdownMenuItem(
            value: 'set_active',
            child: Text('Activate or deactivate'),
          ),
        ],
        onChanged: (value) => setState(() {
          _action = value!;
          _message = null;
        }),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(
          labelText: 'Account email',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      if (_action == 'update_user') ...[
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _loadDetails,
            icon: const Icon(Icons.download_outlined),
            label: const Text('Load details'),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (_action == 'create_user' || _action == 'update_user') ...[
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Full name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          // The key makes the dropdown show a role loaded by "Load details".
          key: ValueKey('role-$_role'),
          initialValue: _role,
          decoration: const InputDecoration(
            labelText: 'Role',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'student', child: Text('Student')),
            DropdownMenuItem(value: 'teacher', child: Text('Teacher')),
            DropdownMenuItem(value: 'admin', child: Text('Admin')),
          ],
          onChanged: (value) => setState(() => _role = value!),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _department,
          decoration: const InputDecoration(
            labelText: 'Department code (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        if (_role == 'student') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _semester,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Semester (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _roll,
            decoration: const InputDecoration(
              labelText: 'Roll number (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_action == 'create_user') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _courses,
              decoration: const InputDecoration(
                labelText: 'Course codes, comma separated (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ],
        if (_role != 'student') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _employee,
            decoration: const InputDecoration(
              labelText: 'Employee ID (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ],
      if (_action == 'update_user') ...[
        const SizedBox(height: 12),
        TextField(
          controller: _newEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'New email (optional, leave empty to keep)',
            border: OutlineInputBorder(),
          ),
        ),
      ],
      if (_action == 'create_user' || _action == 'set_password') ...[
        if (_action == 'create_user') const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Password (at least 8 characters)',
            border: OutlineInputBorder(),
          ),
        ),
      ],
      if (_action == 'set_active') ...[
        SwitchListTile(
          title: Text(
            _active ? 'Account will be active' : 'Account will be deactivated',
          ),
          value: _active,
          onChanged: (value) => setState(() => _active = value),
        ),
      ],
      const SizedBox(height: 14),
      FilledButton.icon(
        onPressed: _busy ? null : _submit,
        icon: const Icon(Icons.manage_accounts),
        label: Text(_busy ? 'Working…' : 'Submit account action'),
      ),
      if (_message != null) ...[
        const SizedBox(height: 12),
        Text(
          _message!,
          style: TextStyle(
            color: _success ? Colors.green.shade700 : Colors.red,
          ),
        ),
      ],
    ],
  );

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _department.dispose();
    _roll.dispose();
    _employee.dispose();
    _semester.dispose();
    _courses.dispose();
    _newEmail.dispose();
    super.dispose();
  }
}

class _NoticeScreen extends StatelessWidget {
  const _NoticeScreen({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;
  @override
  Widget build(BuildContext context) =>
      _EmptyState(icon: icon, title: title, message: message);
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });
  final String title;
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 50, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.onRetry,
    this.centered = false,
  });
  final String message;
  final VoidCallback onRetry;
  final bool centered;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final content = Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: colors.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: colors.error)),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
    return centered
        ? Center(
            child: Padding(padding: const EdgeInsets.all(24), child: content),
          )
        : Padding(padding: const EdgeInsets.all(10), child: content);
  }
}

String _messageFor(Object error) {
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}

String _nested(
  Map<String, dynamic> row,
  String relation,
  String field,
  String fallback,
) {
  final value = row[relation];
  if (value is Map && value[field] != null) return value[field].toString();
  return fallback;
}

String _date(dynamic value) {
  if (value == null) return '';
  final parsed = DateTime.tryParse(value.toString());
  if (parsed == null) return value.toString();
  return '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
}

/// Database times come as "10:00:00"; show them as "10:00".
String _time(dynamic value) {
  final text = value?.toString() ?? '';
  return text.length >= 5 ? text.substring(0, 5) : text;
}

String _dayName(List<String> days, dynamic value) {
  final day = value is num ? value.toInt() : 0;
  if (day < 1 || day >= days.length) return 'Day not set';
  return days[day];
}

IconData _statusIcon(String? status) => switch (status) {
  'approved' => Icons.check_circle_outline,
  'rejected' => Icons.cancel_outlined,
  _ => Icons.hourglass_empty,
};

Color _statusColor(String? status) => switch (status) {
  'approved' => Colors.green,
  'rejected' => Colors.red,
  _ => Colors.orange,
};

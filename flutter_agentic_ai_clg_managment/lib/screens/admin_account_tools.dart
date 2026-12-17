import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';

class AdminCreateAccountPanel extends StatelessWidget {
  const AdminCreateAccountPanel({required this.service, super.key});

  final UniSphereService service;

  @override
  Widget build(BuildContext context) => _AccountForm(service: service);
}

class AdminExistingAccountsPanel extends StatefulWidget {
  const AdminExistingAccountsPanel({required this.service, super.key});

  final UniSphereService service;

  @override
  State<AdminExistingAccountsPanel> createState() =>
      _AdminExistingAccountsPanelState();
}

class _AdminExistingAccountsPanelState
    extends State<AdminExistingAccountsPanel> {
  final _search = TextEditingController();
  final List<Map<String, dynamic>> _accounts = [];
  String? _selectedEmail;
  String? _error;
  bool _loading = false;
  bool _hasMore = false;
  int _page = 0;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_loading && !reset) return;
    final requestId = ++_requestId;
    final page = reset ? 0 : _page;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _accounts.clear();
        _page = 0;
      }
    });
    try {
      final result = await widget.service.manageUser({
        'action': 'list_users',
        'page': page,
        'email': _search.text.trim(),
      });
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _accounts.addAll(
          (result['users'] as List? ?? []).map(
            (row) => Map<String, dynamic>.from(row as Map),
          ),
        );
        _hasMore = result['has_more'] == true;
        _page = page + 1;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _error = 'Could not load accounts: $error');
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedEmail != null) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  setState(() => _selectedEmail = null);
                  _load(reset: true);
                },
                icon: const Icon(Icons.arrow_back),
                label: const Text('All accounts'),
              ),
            ),
          ),
          Expanded(
            child: _AccountForm(
              key: ValueKey(_selectedEmail),
              service: widget.service,
              existingEmail: _selectedEmail,
              onSaved: (email) {
                setState(() => _selectedEmail = email);
                _load(reset: true);
              },
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        Text(
          'Existing accounts',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        const Text(
          'Search by email, then open an account to edit its details, password, or status.',
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Search email',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.search),
                  ),
                  onSubmitted: (_) => _load(reset: true),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _load(reset: true),
                child: const Text('Search'),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 14),
        for (final account in _accounts)
          Card(
            child: ListTile(
              title: Text(account['full_name']?.toString() ?? 'Account'),
              subtitle: Text(
                '${account['email'] ?? ''} · ${account['role'] ?? ''} · '
                '${account['is_active'] == true ? 'Active' : account['approval_status'] ?? 'Inactive'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  setState(() => _selectedEmail = account['email']?.toString()),
            ),
          ),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (!_loading && _accounts.isEmpty && _error == null)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No matching accounts.'),
            ),
          ),
        if (!_loading && _hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => _load(reset: false),
              child: const Text('Load more'),
            ),
          ),
      ],
    );
  }
}

class _AccountOptions {
  const _AccountOptions(this.courses, this.departments);

  final List<Map<String, dynamic>> courses;
  final List<Map<String, dynamic>> departments;
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({
    required this.service,
    this.existingEmail,
    this.onSaved,
    super.key,
  });

  final UniSphereService service;
  final String? existingEmail;
  final ValueChanged<String>? onSaved;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _newEmail = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _roll = TextEditingController();
  final _employee = TextEditingController();
  final _semester = TextEditingController();
  late Future<_AccountOptions> _ready;
  String _role = 'student';
  String? _departmentCode;
  Set<String> _courseCodes = {};
  Set<String> _initialCourseCodes = {};
  String _initialRole = 'student';
  bool _active = true;
  bool _busy = false;
  String? _approvalStatus;
  String? _message;
  bool _success = false;

  bool get _isCreate => widget.existingEmail == null;

  @override
  void initState() {
    super.initState();
    _ready = _initialize();
  }

  Future<_AccountOptions> _initialize() async {
    final results = await Future.wait([
      widget.service.loadAccountCourseCatalog(),
      widget.service.loadCourseDepartments(),
    ]);
    if (!_isCreate) await _loadDetails(widget.existingEmail!);
    return _AccountOptions(results[0], results[1]);
  }

  Future<void> _loadDetails(String email) async {
    final result = await widget.service.manageUser({
      'action': 'get_user',
      'email': email,
    });
    final user = Map<String, dynamic>.from(result['user'] as Map);
    if (!mounted) return;
    _email.text = user['email']?.toString() ?? email;
    _name.text = user['full_name']?.toString() ?? '';
    _roll.text = user['roll_number']?.toString() ?? '';
    _employee.text = user['employee_id']?.toString() ?? '';
    _semester.text = user['semester']?.toString() ?? '';
    _newEmail.clear();
    setState(() {
      _role = user['role']?.toString() ?? 'student';
      _initialRole = _role;
      _departmentCode = user['department_code']?.toString();
      _courseCodes = (user['course_codes'] as List? ?? [])
          .map((code) => code.toString())
          .toSet();
      _initialCourseCodes = {..._courseCodes};
      _active = user['is_active'] == true;
      _approvalStatus = user['approval_status']?.toString();
    });
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  Future<void> _submit() async {
    if (_busy || _formKey.currentState?.validate() != true) return;
    if (_role == 'student' &&
        (_isCreate || _initialRole != 'student') &&
        _courseCodes.isEmpty) {
      setState(() {
        _success = false;
        _message = 'Select at least one course for this student.';
      });
      return;
    }
    final coursesChanged =
        _isCreate ||
        _initialRole != 'student' ||
        _courseCodes.length != _initialCourseCodes.length ||
        !_courseCodes.containsAll(_initialCourseCodes);
    final body = <String, dynamic>{
      'action': _isCreate ? 'create_user' : 'update_user',
      'email': _email.text.trim().toLowerCase(),
      'full_name': _name.text.trim(),
      'role': _role,
      'department_code': _departmentCode ?? '',
      if (_role == 'student') ...{
        'roll_number': _roll.text.trim(),
        'semester': _semester.text.trim().isEmpty
            ? ''
            : int.parse(_semester.text.trim()),
        if (coursesChanged) 'course_codes': _courseCodes.toList()..sort(),
      } else
        'employee_id': _employee.text.trim(),
      if (_isCreate) 'password': _password.text,
      if (!_isCreate && _newEmail.text.trim().isNotEmpty)
        'new_email': _newEmail.text.trim().toLowerCase(),
    };
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.service.manageUser(body);
      if (!mounted) return;
      if (_isCreate) {
        final createdEmail = result['email']?.toString() ?? _email.text.trim();
        _name.clear();
        _email.clear();
        _password.clear();
        _confirm.clear();
        _roll.clear();
        _employee.clear();
        _semester.clear();
        setState(() {
          _role = 'student';
          _departmentCode = null;
          _courseCodes.clear();
          _initialCourseCodes.clear();
          _success = true;
          _message = '$createdEmail created and ready to sign in.';
        });
      } else {
        final savedEmail = result['email']?.toString() ?? _email.text.trim();
        await _loadDetails(savedEmail);
        if (!mounted) return;
        setState(() {
          _success = true;
          _message = 'Account details saved.';
        });
        widget.onSaved?.call(savedEmail);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'Could not save account: $error';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_busy) return;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => const _PasswordDialog(),
    );
    if (value == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.service.manageUser({
        'action': 'set_password',
        'email': _email.text.trim(),
        'password': value,
      });
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = 'Password changed for ${_email.text.trim()}.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'Could not change password: $error';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleActive() async {
    if (_busy) return;
    final activate = !_active;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activate ? 'Activate account?' : 'Deactivate account?'),
        content: Text(
          activate
              ? '${_email.text} will be able to sign in again.'
              : '${_email.text} will be blocked from signing in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(activate ? 'Activate' : 'Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.service.manageUser({
        'action': 'set_active',
        'email': _email.text.trim(),
        'active': activate,
      });
      if (!mounted) return;
      setState(() {
        _active = activate;
        _approvalStatus = activate ? 'approved' : 'deactivated';
        _success = true;
        _message = 'Account ${activate ? 'activated' : 'deactivated'}.';
      });
      widget.onSaved?.call(_email.text.trim());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'Could not change account status: $error';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _email,
      _newEmail,
      _password,
      _confirm,
      _roll,
      _employee,
      _semester,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_AccountOptions>(
    future: _ready,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Text('Could not load account form: ${snapshot.error}'),
        );
      }
      final options = snapshot.data!;
      return ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isCreate ? 'Create account' : 'Edit ${_email.text}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isCreate
                          ? 'Create a student or teacher login. New accounts are active immediately.'
                          : 'Update details, course enrolments, password, or access.',
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        border: OutlineInputBorder(),
                      ),
                      validator: _required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      readOnly: !_isCreate,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: _isCreate
                            ? 'College email'
                            : 'Current email',
                        border: const OutlineInputBorder(),
                      ),
                      validator: _required,
                    ),
                    if (!_isCreate) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _newEmail,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'New email (optional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('role-$_role'),
                      initialValue: _role,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final role in [
                          'student',
                          'teacher',
                          if (!_isCreate) 'admin',
                        ])
                          DropdownMenuItem(value: role, child: Text(role)),
                      ],
                      onChanged: _busy
                          ? null
                          : (role) => setState(() => _role = role!),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('department-${_departmentCode ?? ''}'),
                      initialValue: _departmentCode,
                      decoration: const InputDecoration(
                        labelText: 'Department',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('No department'),
                        ),
                        for (final department in options.departments)
                          DropdownMenuItem<String?>(
                            value: department['code']?.toString(),
                            child: Text(
                              '${department['code']} · ${department['name']}',
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _departmentCode = value),
                    ),
                    if (_role == 'student') ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _roll,
                        decoration: const InputDecoration(
                          labelText: 'Roll number',
                          border: OutlineInputBorder(),
                        ),
                        validator: _required,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _semester,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Semester (optional)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return null;
                          }
                          final semester = int.tryParse(value.trim());
                          return semester == null ||
                                  semester < 1 ||
                                  semester > 12
                              ? 'Enter a semester from 1 to 12.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Enrolled courses',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _isCreate ? 'Choose at least one course.' : 'Select the courses this student should currently attend.',
                      ),
                      const SizedBox(height: 8),
                      if (options.courses.isEmpty)
                        const Text(
                          'No courses exist yet. Create a course first.',
                        )
                      else
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final course in options.courses)
                              FilterChip(
                                label: Text(
                                  '${course['code']} · ${course['name']}',
                                ),
                                selected: _courseCodes.contains(course['code']),
                                onSelected: _busy
                                    ? null
                                    : (selected) => setState(() {
                                        final code = course['code'].toString();
                                        if (selected) {
                                          _courseCodes.add(code);
                                        } else {
                                          _courseCodes.remove(code);
                                        }
                                      }),
                              ),
                          ],
                        ),
                    ] else ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _employee,
                        decoration: InputDecoration(
                          labelText: _role == 'teacher'
                              ? 'Employee ID'
                              : 'Employee ID (optional)',
                          border: const OutlineInputBorder(),
                        ),
                        validator: _role == 'teacher' ? _required : null,
                      ),
                    ],
                    if (_isCreate) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => value == null || value.length < 8
                            ? 'Use at least 8 characters.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirm,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => value != _password.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _message!,
                        style: TextStyle(
                          color: _success
                              ? Colors.green
                              : Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _busy ? null : _submit,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(
                        _busy
                            ? 'Saving…'
                            : _isCreate
                            ? 'Create account'
                            : 'Save changes',
                      ),
                    ),
                    if (!_isCreate) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Account access',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Status: ${_active ? 'Active' : _approvalStatus ?? 'Inactive'}',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _resetPassword,
                            icon: const Icon(Icons.lock_reset),
                            label: const Text('Change password'),
                          ),
                          if (_approvalStatus != 'pending')
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _toggleActive,
                              icon: Icon(
                                _active
                                    ? Icons.person_off_outlined
                                    : Icons.person_outline,
                              ),
                              label: Text(_active ? 'Deactivate' : 'Activate'),
                            )
                          else
                            const Text(
                              'Review this sign-up in the Requests tab.',
                            ),
                        ],
                      ),
                    ],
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

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _key = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Change password'),
    content: Form(
      key: _key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password'),
            validator: (value) => value == null || value.length < 8
                ? 'Use at least 8 characters.'
                : null,
          ),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm password'),
            validator: (value) =>
                value != _password.text ? 'Passwords do not match.' : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_key.currentState?.validate() == true) {
            Navigator.pop(context, _password.text);
          }
        },
        child: const Text('Change password'),
      ),
    ],
  );
}

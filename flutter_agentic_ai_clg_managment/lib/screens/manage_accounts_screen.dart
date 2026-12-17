import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import 'admin_account_tools.dart';

/// Admin review queue for accounts created from the public sign-up form.
class ManageAccountsScreen extends StatefulWidget {
  const ManageAccountsScreen({required this.service, super.key});

  final UniSphereService service;

  @override
  State<ManageAccountsScreen> createState() => _ManageAccountsScreenState();
}

class _ManageAccountsScreenState extends State<ManageAccountsScreen> {
  int _section = 0;
  late Future<List<Map<String, dynamic>>> _pending;
  String? _busyEmail;
  String? _message;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _pending = widget.service.loadPendingAccounts();
  }

  void _refresh() {
    setState(() => _pending = widget.service.loadPendingAccounts());
  }

  Future<void> _review(Map<String, dynamic> account, String decision) async {
    final email = account['email']?.toString() ?? '';
    if (email.isEmpty || _busyEmail != null) return;
    final approved = decision == 'approve';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approved ? 'Approve account?' : 'Reject account?'),
        content: Text(
          approved
              ? '$email will be able to use Univerze after confirming their email.'
              : '$email will be removed from the pending list and denied access to Univerze.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(approved ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busyEmail = email;
      _message = null;
    });
    try {
      await widget.service.manageUser({
        'action': 'review_signup',
        'email': email,
        'decision': decision,
      });
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = '$email ${approved ? 'approved' : 'rejected'}.';
        _pending = widget.service.loadPendingAccounts();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'Could not review $email: $error';
      });
    } finally {
      if (mounted) setState(() => _busyEmail = null);
    }
  }

  Widget _buildRequests() => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Manage account requests',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          IconButton(
            tooltip: 'Refresh requests',
            onPressed: _busyEmail == null ? _refresh : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'Review accounts created through sign-up. Only admins can approve or reject them.',
      ),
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
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _pending,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Could not load account requests: ${snapshot.error}',
                ),
              ),
            );
          }
          final accounts = snapshot.data ?? [];
          if (accounts.isEmpty) {
            return const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text('No accounts are waiting for approval.'),
              ),
            );
          }
          return Column(
            children: [
              for (final account in accounts)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account['full_name']?.toString() ?? 'New account',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(account['email']?.toString() ?? ''),
                        const SizedBox(height: 4),
                        Text('Requested role: ${account['role'] ?? 'student'}'),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _busyEmail == null
                                  ? () => _review(account, 'approve')
                                  : null,
                              icon: const Icon(Icons.check),
                              label: const Text('Approve'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busyEmail == null
                                  ? () => _review(account, 'reject')
                                  : null,
                              icon: const Icon(Icons.close),
                              label: const Text('Reject'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, label) in [
              'Requests',
              'Create account',
              'Existing accounts',
            ].indexed)
              ChoiceChip(
                label: Text(label),
                selected: _section == index,
                onSelected: (_) {
                  setState(() => _section = index);
                  if (index == 0) _refresh();
                },
              ),
          ],
        ),
      ),
      Expanded(
        child: IndexedStack(
          index: _section,
          children: [
            _buildRequests(),
            AdminCreateAccountPanel(service: widget.service),
            AdminExistingAccountsPanel(service: widget.service),
          ],
        ),
      ),
    ],
  );
}

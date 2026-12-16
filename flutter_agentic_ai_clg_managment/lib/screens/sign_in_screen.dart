// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';

import '../widgets/univerze_brand.dart';
import '../widgets/metal_fx.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.url,
    required this.publicKey,
    this.authReady = true,
  });
  final String url;
  final String publicKey;
  final bool authReady;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _signUp = false; // false = Sign in, true = Create account
  String? _error;
  String? _info;

  void _switchMode() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _signUp = !_signUp;
      _error = null;
      _info = null;
    });
  }

  Future<void> _forgotPassword() async {
    if (!widget.authReady || _loading) return;
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            _ResetPasswordScreen(login: widget, email: _email.text.trim()),
      ),
    );
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _error = null;
      _info = 'Password updated. Sign in with your new password.';
    });
  }

  void _submit() {
    if (!widget.authReady || _loading) return;
    if (_signUp) {
      _createAccount();
    } else {
      _signIn();
    }
  }

  // Only Atria University accounts can use Univerze (the database enforces it too).
  static const _collegeDomain = '@atriauniversity.edu.in';
  static const _collegeOnly =
      'Please use your Atria college email (name$_collegeDomain).';
  bool _isCollegeEmail(String email) =>
      email.toLowerCase().endsWith(_collegeDomain);

  // New accounts start inactive: the Dean approves them in Manage Accounts.
  Future<void> _createAccount() async {
    if (!widget.authReady || _loading) return;
    final name = _name.text.trim();
    final email = _email.text.trim();
    String? problem;
    if (name.isEmpty) {
      problem = 'Enter your full name.';
    } else if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      problem = 'Enter a valid email.';
    } else if (!_isCollegeEmail(email)) {
      problem = _collegeOnly;
    } else if (_password.text.length < 8) {
      problem = 'Password must be at least 8 characters.';
    } else if (_password.text != _confirm.text) {
      problem = 'The passwords do not match.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final result = await Supabase.instance.client.auth.signUp(
        email: email,
        password: _password.text,
        data: {'full_name': name},
      );
      if (!mounted) return;
      if (result.session == null) {
        // Supabase asks the person to confirm their email first.
        setState(() {
          _signUp = false;
          _password.clear();
          _confirm.clear();
          _info =
              'Account created. Confirm your email from the link we sent, '
              'then wait for the Dean to approve your account.';
        });
      }
      // With a session, the app opens and shows "waiting for approval".
    } on AuthException catch (error) {
      setState(
        () => _error = error.message.toLowerCase().contains('already')
            ? 'An account with this email already exists. Sign in instead.'
            : error.message,
      );
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signIn() async {
    if (!widget.authReady || _loading) return;
    if (!_isCollegeEmail(_email.text.trim())) {
      setState(() => _error = _collegeOnly);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      setState(() => _error = error.message);
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final modeDuration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              elevation: 1,
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(
                      width: 76,
                      height: 76,
                      child: Center(child: UniverzeLogoMark(size: 62)),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _signUp ? 'Create your account' : 'Welcome to Univerze',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _signUp
                          ? 'The Dean will approve your account before you can use Univerze'
                          : 'Sign in with your university account',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!widget.authReady) ...[
                      const SizedBox(height: 16),
                      const LinearProgressIndicator(minHeight: 2),
                      const SizedBox(height: 8),
                      Text(
                        'Preparing secure sign in…',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    AnimatedSize(
                      duration: modeDuration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _signUp
                          ? Column(
                              children: [
                                TextField(
                                  controller: _name,
                                  textCapitalization: TextCapitalization.words,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: const InputDecoration(
                                    labelText: 'Full name',
                                    prefixIcon: Icon(Icons.person_outline),
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      decoration: const InputDecoration(
                        labelText: 'College email',
                        hintText: 'name@atriauniversity.edu.in',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: [
                        _signUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onSubmitted: (_) => _signUp ? null : _signIn(),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    AnimatedSize(
                      duration: modeDuration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _signUp
                          ? Column(
                              children: [
                                const SizedBox(height: 14),
                                TextField(
                                  controller: _confirm,
                                  obscureText: true,
                                  onSubmitted: (_) => _createAccount(),
                                  decoration: const InputDecoration(
                                    labelText: 'Confirm password',
                                    prefixIcon: Icon(Icons.lock_outline),
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (!_signUp)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading || !widget.authReady
                              ? null
                              : _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    if (_info != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _info!,
                        style: TextStyle(color: colors.secondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 20),
                    MetalFx(
                      child: FilledButton.icon(
                        onPressed: _loading || !widget.authReady
                            ? null
                            : _submit,
                        icon: _loading || !widget.authReady
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _signUp ? Icons.person_add_alt : Icons.login,
                              ),
                        label: Text(
                          !widget.authReady
                              ? 'Preparing sign in…'
                              : _loading
                              ? 'Please wait…'
                              : (_signUp ? 'Create account' : 'Sign in'),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _loading ? null : _switchMode,
                      child: Text(
                        _signUp
                            ? 'Already have an account? Sign in'
                            : 'New here? Create an account',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }
}

class _ResetPasswordScreen extends StatefulWidget {
  const _ResetPasswordScreen({required this.login, required this.email});
  final SignInScreen login;
  final String email;

  @override
  State<_ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<_ResetPasswordScreen> {
  // Verifying a code creates a session. Keep it separate from the app's AuthGate.
  late final _client = SupabaseClient(
    widget.login.url,
    widget.login.publicKey,
    authOptions: const AuthClientOptions(
      authFlowType: AuthFlowType.implicit,
      autoRefreshToken: false,
    ),
  );
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    String? problem;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      problem = 'Enter a valid email.';
    } else if (_sent) {
      if (_client.auth.currentSession == null && _code.text.trim().isEmpty) {
        problem = 'Enter the code from your email.';
      } else if (_password.text.length < 8) {
        problem = 'Password must be at least 8 characters.';
      } else if (_password.text != _confirm.text) {
        problem = 'The passwords do not match.';
      }
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = _client.auth;
      if (!_sent) {
        await auth.resetPasswordForEmail(email);
        if (mounted) setState(() => _sent = true);
        return;
      }
      final password = _password.text;
      if (auth.currentSession == null) {
        await auth.verifyOTP(
          email: email,
          token: _code.text.trim(),
          type: OtpType.recovery,
        );
      }
      await auth.updateUser(UserAttributes(password: password));
      try {
        await auth.signOut(scope: SignOutScope.local);
      } catch (_) {
        // The password changed successfully. This client has no persistent storage.
      }
      if (mounted) Navigator.pop(context, email);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = _sent && _client.auth.currentSession != null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_reset,
                    size: 52,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    !_sent
                        ? 'Enter your university email to request a reset code.'
                        : verified
                        ? 'Email verified. Choose a new password.'
                        : 'If an account exists for ${_email.text.trim()}, check your inbox for a reset code.',
                  ),
                  const SizedBox(height: 16),
                  if (!_sent)
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _submit(),
                    )
                  else ...[
                    if (!verified)
                      TextField(
                        controller: _code,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        decoration: const InputDecoration(
                          labelText: 'Reset code',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    for (final field in [_password, _confirm]) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: field,
                        enabled: !_busy,
                        obscureText: true,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: InputDecoration(
                          labelText: field == _password
                              ? 'New password'
                              : 'Confirm password',
                          helperText: field == _password
                              ? 'At least 8 characters'
                              : null,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ],
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(
                      _busy
                          ? 'Please wait…'
                          : _sent
                          ? 'Update password'
                          : 'Send reset code',
                    ),
                  ),
                  if (_sent && !verified)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _sent = false;
                              _code.clear();
                              _error = null;
                            }),
                      child: const Text('Request another code'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _client.dispose();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }
}

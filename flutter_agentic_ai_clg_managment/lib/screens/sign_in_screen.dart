import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;

import 'package:http/http.dart' as http;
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
    this.backendUrl,
    this.authReady = true,
  });
  final String url;
  final String publicKey;
  final String? backendUrl;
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

  bool _showPassword = false;
  bool _showConfirm = false;

  InputDecoration _passwordDecoration(
    String label,
    bool visible,
    VoidCallback toggle,
  ) {
    return InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: visible ? 'Hide password' : 'Show password',
        icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
        onPressed: toggle,
      ),
      border: const OutlineInputBorder(),
    );
  }

  void _switchMode() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _signUp = !_signUp;
      _showPassword = false;
      _showConfirm = false;
      _error = null;
      _info = null;
    });
  }

  Future<void> _forgotPassword() async {
    if (!widget.authReady || _loading) return;
    setState(() => _showPassword = false);
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ResetPasswordScreen(
          backendUrl: widget.backendUrl,
          url: widget.url,
          publicKey: widget.publicKey,
          email: _email.text.trim(),
        ),
      ),
    );
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _error = null;
      _info = 'Check your inbox for the reset link.';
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

  // New accounts start inactive until an administrator approves them.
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
          _showPassword = false;
          _showConfirm = false;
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
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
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
                      obscureText: !_showPassword,
                      autofillHints: [
                        _signUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onSubmitted: (_) => _signUp ? null : _signIn(),
                      decoration: _passwordDecoration(
                        'Password',
                        _showPassword,
                        () => setState(() => _showPassword = !_showPassword),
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
                                  obscureText: !_showConfirm,
                                  onSubmitted: (_) => _createAccount(),
                                  decoration: _passwordDecoration(
                                    'Confirm password',
                                    _showConfirm,
                                    () => setState(() => _showConfirm = !_showConfirm),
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

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    required this.url,
    required this.publicKey,
    required this.email,
    this.httpClient,
    this.backendUrl,
    this.signedIn = false,
  });
  final String url;
  final String publicKey;
  final http.Client? httpClient;
  final String? backendUrl;
  final bool signedIn;
  final String email;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  // Allow the email link to open in a different browser.
  SupabaseClient? _client;
  SupabaseClient get _recovery => _client ??= SupabaseClient(
    widget.url,
    widget.publicKey,
    httpClient: widget.httpClient,
    authOptions: const AuthClientOptions(
      authFlowType: AuthFlowType.implicit,
      autoRefreshToken: false,
    ),
  );
  late final _email = TextEditingController(text: widget.email);
  bool _sent = false;
  bool _verified = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim().toLowerCase();
    String? problem;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      problem = 'Enter a valid email.';
    } else if (!email.endsWith(_SignInScreenState._collegeDomain)) {
      problem = _SignInScreenState._collegeOnly;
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
      var verified = widget.signedIn;
      var direct = widget.signedIn || widget.backendUrl == null;
      if (!direct) {
        final response = await (widget.httpClient?.post ?? http.post)(
          Uri.parse('${widget.backendUrl}/password-reset'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email}),
        ).timeout(const Duration(seconds: 45));
        if (!mounted) return;
        if (response.statusCode == 404) {
          direct = true;
        } else {
          final result = jsonDecode(response.body) as Map<String, dynamic>;
          if (response.statusCode != 200 || result['registered'] is! bool) {
            setState(
              () => _error =
                  result['error']?.toString() ??
                  'Could not verify this email. Please try again.',
            );
            return;
          }
          if (result['registered'] == false) {
            setState(
              () => _error = 'This email is not registered. Check the address or create an account.',
            );
            return;
          }
          verified = true;
        }
      }
      if (direct) {
        await _recovery.auth.resetPasswordForEmail(
          email,
          redirectTo: kDebugMode && kIsWeb
              ? Uri.base.resolve('reset.html').toString()
              : null,
        );
      }
      if (mounted) {
        setState(() {
          _verified = verified;
          _sent = true;
        });
      }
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
                    _sent
                        ? !_verified
                              ? 'Reset requested. Check ${_email.text.trim()} for the link.'
                              : '${_email.text.trim()} is registered. Check your inbox for the password reset link.'
                        : 'Enter your university email to receive a password reset link.',
                  ),
                  const SizedBox(height: 16),
                  if (!_sent)
                    TextField(
                      controller: _email,
                      readOnly: widget.signedIn,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(
                      _busy
                          ? 'Please wait…'
                          : _sent
                          ? 'Resend reset link'
                          : 'Send reset link',
                    ),
                  ),
                  if (_sent)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.pop(context, _email.text.trim()),
                      child: Text(widget.signedIn ? 'Done' : 'Back to sign in'),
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
    _client?.dispose();
    _email.dispose();
    super.dispose();
  }
}

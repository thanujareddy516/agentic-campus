// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';

import '../widgets/univerze_brand.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

const navy = Color(0xFF171725);
const blue = Color(0xFF6C5CE7);

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with SingleTickerProviderStateMixin {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late final AnimationController _motion;
  bool _loading = false;
  bool _signUp = false; // false = Sign in, true = Create account
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  void _switchMode() => setState(() {
    _signUp = !_signUp;
    _error = null;
    _info = null;
  });

  void _submit() => _signUp ? _createAccount() : _signIn();

  // New accounts start inactive: the Dean approves them in Manage Accounts.
  Future<void> _createAccount() async {
    final name = _name.text.trim();
    final email = _email.text.trim();
    String? problem;
    if (name.isEmpty) {
      problem = 'Enter your full name.';
    } else if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      problem = 'Enter a valid email.';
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
                    AnimatedBuilder(
                      animation: _motion,
                      builder: (context, child) {
                        final phase = Curves.easeInOut.transform(_motion.value);
                        return SizedBox(
                          width: 76,
                          height: 76,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 54 + phase * 8,
                                height: 54 + phase * 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.primary
                                        .withValues(alpha: .14 + phase * .12),
                                  ),
                                ),
                              ),
                              Transform.translate(
                                offset: Offset(0, -2 * phase),
                                child: child,
                              ),
                            ],
                          ),
                        );
                      },
                      child: const UniverzeLogoMark(size: 62),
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
                    const SizedBox(height: 26),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeInOutCubic,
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
                        labelText: 'Email',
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
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeInOutCubic,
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
                    if (_info != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _info!,
                        style: const TextStyle(color: Colors.green),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _loading ? null : _submit,
                      icon: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(_signUp ? Icons.person_add_alt : Icons.login),
                      label: Text(
                        _loading
                            ? 'Please wait…'
                            : (_signUp ? 'Create account' : 'Sign in'),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: blue,
                        padding: const EdgeInsets.symmetric(vertical: 15),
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
    _motion.dispose();
    super.dispose();
  }
}

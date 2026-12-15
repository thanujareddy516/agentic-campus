// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'screens/feature_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/unisphere_service.dart';
import 'services/update_checker.dart';

// Public connection settings, built in so the app works for everyone.
// The publishable key is meant to be public: row-level security in the
// database decides what each signed-in user can see and change.
// (They can still be overridden with --dart-define when running locally.)
const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://hiiflkjmwcssewanewuq.supabase.co',
);
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_fCOXq1cD4WSOKHnDDjU0Uw_Vigk4ZqR',
);
// The AI backend hosted on Render (see render.yaml at the repo root).
const _backendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'https://unisphere-backend-tgib.onrender.com',
);
const _demoMode = bool.fromEnvironment('DEMO_MODE');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final configured =
      _supabaseUrl.isNotEmpty && _supabasePublishableKey.isNotEmpty;
  if (configured && !_demoMode) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabasePublishableKey,
    );
  }
  runApp(UniSphereApp(configured: configured, demoMode: _demoMode));
}

class UniSphereApp extends StatelessWidget {
  const UniSphereApp({
    required this.configured,
    required this.demoMode,
    super.key,
  });
  final bool configured;
  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniSphere',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          surface: const Color(0xFFF5F7FB),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF5F7FB),
          foregroundColor: navy,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 6),
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: Color(0xFFE5E9F2)),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD9DFEA)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD9DFEA)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: blue, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
      home: demoMode
          ? UniSphereHome(
              profile: UniSphereService.demoProfile,
              service: UniSphereService.demo(),
              demoMode: true,
            )
          : configured
          ? const AuthGate()
          : const _SetupScreen(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? auth.currentSession;
        if (session == null) {
          return const SignInScreen(
            url: _supabaseUrl,
            publicKey: _supabasePublishableKey,
          );
        }
        return _ProfileGate(key: ValueKey(session.user.id));
      },
    );
  }
}

class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key});

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late Future<Map<String, dynamic>> _profile;

  @override
  void initState() {
    super.initState();
    _profile = UniSphereService(
      Supabase.instance.client,
      _backendUrl,
    ).loadProfile();
  }

  Future<void> _signOut() async => Supabase.instance.client.auth.signOut();

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _profile,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.account_circle_outlined,
                    size: 50,
                    color: blue,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Could not load your UniSphere profile.',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      final profile = snapshot.data!;
      if (profile['is_active'] != true) {
        // New sign-ups start inactive until the Dean approves them.
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.hourglass_top, size: 50, color: blue),
                  const SizedBox(height: 12),
                  const Text(
                    'Waiting for approval',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Hi ${profile['full_name'] ?? ''}, your account is not active yet. '
                    'The Dean’s office will approve it soon. Please try again later.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () => setState(() {
                      _profile = UniSphereService(
                        Supabase.instance.client,
                        _backendUrl,
                      ).loadProfile();
                    }),
                    child: const Text('Check again'),
                  ),
                  TextButton(
                    onPressed: _signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      final service = UniSphereService(Supabase.instance.client, _backendUrl);
      return UniSphereHome(profile: profile, service: service);
    },
  );
}

class UniSphereHome extends StatefulWidget {
  const UniSphereHome({
    required this.profile,
    required this.service,
    this.demoMode = false,
    super.key,
  });
  final Map<String, dynamic> profile;
  final UniSphereService service;
  final bool demoMode;

  @override
  State<UniSphereHome> createState() => _UniSphereHomeState();
}

class _UniSphereHomeState extends State<UniSphereHome> {
  String _page = 'Timetable';

  @override
  void initState() {
    super.initState();
    _checkForUpdate();
  }

  /// Android app only: if GitHub has a newer APK, offer to download it.
  Future<void> _checkForUpdate() async {
    final latest = await newerBuildAvailable();
    if (latest == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showMaterialBanner(
      MaterialBanner(
        leading: const Icon(Icons.system_update, color: blue),
        content: Text(
          'A new version of UniSphere is available (build $latest, you have $appBuild).',
        ),
        actions: [
          TextButton(
            onPressed: messenger.hideCurrentMaterialBanner,
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () {
              messenger.hideCurrentMaterialBanner();
              launchUrl(
                Uri.parse(latestApkUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  List<String> get _pages {
    final role = widget.profile['role']?.toString() ?? 'student';
    return [
      if (widget.service.apiBaseUrl.isNotEmpty) 'AI Assistant',
      'My Courses',
      if (role == 'teacher') 'My Students',
      'Timetable',
      if (role == 'teacher' || role == 'admin') 'Manage Timetable',
      if (role == 'student' || role == 'teacher' || role == 'admin')
        'Attendance',
      'Announcements',
      if ((role == 'teacher' || role == 'admin') &&
          widget.service.client != null)
        'Create Announcement',
      'Coursework',
      if (role == 'student') 'Apply for Leave',
      'Leave',
      'Messages',
      'Profile',
      if (widget.profile['role'] == 'admin' &&
          widget.service.apiBaseUrl.isNotEmpty)
        'Manage Accounts',
    ];
  }

  String _pageLabel(String page, String role) {
    if (page == 'My Courses' && role == 'teacher') return 'Courses I Teach';
    if (page == 'My Courses' && role == 'admin') return 'Courses & Sections';
    if (page == 'Timetable' && role == 'teacher') return 'Teaching Timetable';
    if (page == 'Timetable' && role == 'admin') return 'Campus Timetable';
    if (page == 'Timetable') return 'My Timetable';
    if (page == 'Manage Timetable' && role == 'teacher')
      return 'Create Timetable';
    if (page == 'Attendance' && role == 'teacher') return 'Record Attendance';
    if (page == 'Attendance' && role == 'admin') return 'Student Attendance';
    if (page == 'Leave' && role != 'student') return 'Review Leave';
    if (page == 'Leave') return 'My Leave Requests';
    return page;
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.profile['full_name']?.toString() ?? 'UniSphere user';
    final role = widget.profile['role']?.toString() ?? 'student';
    return Scaffold(
      drawer: Drawer(
        backgroundColor: const Color(0xFFFCFCFE),
        child: SafeArea(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.school, color: blue, size: 30),
                title: Text(
                  'UniSphere',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
              ),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(role.toUpperCase()),
                onTap: () {
                  setState(() => _page = 'Profile');
                  Navigator.pop(context);
                },
              ),
              const Divider(),
              if (widget.service.apiBaseUrl.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('New Chat'),
                  onTap: () {
                    setState(() => _page = 'AI Assistant');
                    Navigator.pop(context);
                  },
                ),
                const Divider(),
              ],
              Expanded(
                child: ListView(
                  children: _pages
                      .map(
                        (item) => ListTile(
                          leading: Icon(
                            _iconFor(item),
                            color: _page == item ? blue : null,
                          ),
                          title: Text(_pageLabel(item, role)),
                          selected: _page == item,
                          selectedTileColor: const Color(0xFFEAF0FF),
                          onTap: () {
                            setState(() => _page = item);
                            Navigator.pop(context);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
              const Divider(),
              if (!widget.demoMode)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: () => Supabase.instance.client.auth.signOut(),
                ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        title: Text(
          _pageLabel(_page, role),
          style: const TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Chip(
                avatar: const Icon(Icons.verified_user_outlined, size: 17),
                label: Text(widget.demoMode ? 'DEMO' : role.toUpperCase()),
                backgroundColor: const Color(0xFFEAF0FF),
              ),
            ),
          ),
        ],
      ),
      body: _page == 'AI Assistant'
          ? FeatureScreen(
              page: _page,
              profile: widget.profile,
              service: widget.service,
              // The AI agent can switch screens (only to ones in this role's menu).
              onNavigate: (page) {
                if (_pages.contains(page)) setState(() => _page = page);
              },
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: FeatureScreen(
                  page: const {'Settings'}.contains(_page)
                      ? 'Unsupported'
                      : _page,
                  profile: widget.profile,
                  service: widget.service,
                ),
              ),
            ),
    );
  }
}

class _SetupScreen extends StatelessWidget {
  const _SetupScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.school, size: 55, color: blue),
              SizedBox(height: 18),
              Text(
                'UniSphere needs its public connection settings',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              SizedBox(height: 12),
              Text(
                'Run Flutter with SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY supplied using --dart-define. '
                'BACKEND_URL is only needed for the AI assistant and Dean account tools. Do not put server secrets in Flutter.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

IconData _iconFor(String item) {
  switch (item) {
    case 'AI Assistant':
      return Icons.auto_awesome;
    case 'Attendance':
      return Icons.fact_check_outlined;
    case 'Timetable':
      return Icons.calendar_month;
    case 'My Courses':
      return Icons.menu_book_outlined;
    case 'My Students':
      return Icons.groups_outlined;
    case 'Create Announcement':
      return Icons.campaign_outlined;
    case 'Create Timetable':
    case 'Manage Timetable':
      return Icons.edit_calendar_outlined;
    case 'Coursework':
      return Icons.assignment_outlined;
    case 'Apply for Leave':
      return Icons.event_available_outlined;
    case 'Announcements':
      return Icons.campaign_outlined;
    case 'Leave':
      return Icons.event_busy_outlined;
    case 'Messages':
      return Icons.mail_outline;
    case 'Profile':
      return Icons.person_outline;
    case 'Manage Accounts':
      return Icons.manage_accounts_outlined;
    default:
      return Icons.settings_outlined;
  }
}

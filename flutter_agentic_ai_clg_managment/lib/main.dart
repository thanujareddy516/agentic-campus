import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'screens/dashboard_screen.dart';
import 'screens/feature_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/unisphere_service.dart';
import 'services/update_checker.dart';
import 'widgets/univerze_brand.dart';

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
final ValueNotifier<ThemeMode> _themeMode = ValueNotifier(ThemeMode.light);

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
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeMode,
      builder: (context, themeMode, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Univerze',
        theme: ThemeData(
          useMaterial3: true,
          splashFactory: InkRipple.splashFactory,
          scaffoldBackgroundColor: const Color(0xFFF7F7FC),
          colorScheme: ColorScheme.fromSeed(
            seedColor: blue,
            primary: blue,
            secondary: const Color(0xFF8878F0),
            surface: const Color(0xFFF7F7FC),
            onSurface: const Color(0xFF171725),
            onSurfaceVariant: const Color(0xFF77778A),
            outline: const Color(0xFFE8E7F0),
            outlineVariant: const Color(0xFFE8E7F0),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF7F7FC),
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
              side: const BorderSide(color: Color(0xFFE8E7F0)),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              overlayColor: blue,
              animationDuration: const Duration(milliseconds: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: navy,
              overlayColor: blue,
              animationDuration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFFE8E7F0)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          tabBarTheme: TabBarThemeData(
            labelColor: blue,
            unselectedLabelColor: const Color(0xFF7A849D),
            indicatorColor: blue,
            dividerColor: const Color(0xFFE8E7F0),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: blue,
            selectedTileColor: const Color(0xFFEFEDFF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: blue,
              overlayColor: blue,
              animationDuration: const Duration(milliseconds: 180),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              overlayColor: blue,
              animationDuration: const Duration(milliseconds: 180),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE8E7F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE8E7F0)),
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
        darkTheme: ThemeData(
          useMaterial3: true,
          splashFactory: InkRipple.splashFactory,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF10111B),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF9385FF),
            primary: const Color(0xFF9385FF),
            secondary: const Color(0xFFAA9FFF),
            brightness: Brightness.dark,
            surface: const Color(0xFF191B29),
            onSurface: const Color(0xFFF4F3FA),
            onSurfaceVariant: const Color(0xFFA5A5B8),
            outline: const Color(0xFF303246),
            outlineVariant: const Color(0xFF303246),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF10111B),
            foregroundColor: Color(0xFFF4F3FA),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF191B29),
            surfaceTintColor: const Color(0xFF191B29),
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: Color(0xFF303548)),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9385FF),
              foregroundColor: const Color(0xFF171522),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              overlayColor: const Color(0xFF9385FF),
              animationDuration: const Duration(milliseconds: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF2F0FF),
              overlayColor: const Color(0xFF9385FF),
              animationDuration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFF303548)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          tabBarTheme: const TabBarThemeData(
            labelColor: Color(0xFF9385FF),
            unselectedLabelColor: Color(0xFFA5A9BA),
            indicatorColor: Color(0xFF9385FF),
            dividerColor: Color(0xFF303548),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: const Color(0xFF9385FF),
            selectedTileColor: const Color(0xFF2C2847),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF9385FF),
              overlayColor: const Color(0xFF9385FF),
              animationDuration: const Duration(milliseconds: 180),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              overlayColor: const Color(0xFF9385FF),
              animationDuration: const Duration(milliseconds: 180),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF10111B),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF3A4055)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF3A4055)),
            ),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF9385FF), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 18,
            ),
          ),
        ),
        themeMode: themeMode,
        home: demoMode
            ? UniSphereHome(
                profile: UniSphereService.demoProfile,
                service: UniSphereService.demo(),
                demoMode: true,
              )
            : configured
            ? const AuthGate()
            : const _SetupScreen(),
      ),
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
                  Icon(
                    Icons.account_circle_outlined,
                    size: 50,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Could not load your Univerze profile.',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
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
                  Icon(
                    Icons.hourglass_top,
                    size: 50,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Waiting for approval',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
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
  // The app opens on Agentic AI.
  String _page = 'AI Assistant';
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _menuTourKey = GlobalKey();
  final _aiMenuTourKey = GlobalKey();
  final _attendanceMenuTourKey = GlobalKey();
  final _assistantComposerTourKey = GlobalKey();
  final _attendanceActionTourKey = GlobalKey();
  final _themeTourKey = GlobalKey();
  int? _tourStep;

  String get _guideKey {
    final user =
        widget.profile['id'] ??
        widget.profile['email'] ??
        widget.profile['role'] ??
        'guest';
    return 'unisphere_first_guide_${user.toString().toLowerCase()}';
  }

  @override
  void initState() {
    super.initState();
    _showGuideForFirstUse();
    _checkForUpdate();
  }

  Future<void> _showGuideForFirstUse() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted || preferences.getBool(_guideKey) == true) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _tourStep = 0);
      });
    } catch (_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _tourStep = 0);
      });
    }
  }

  void _openGuide() {
    _scaffoldKey.currentState?.closeDrawer();
    setState(() => _tourStep = 0);
  }

  Future<void> _finishGuide() async {
    _scaffoldKey.currentState?.closeDrawer();
    setState(() {
      _page = 'AI Assistant'; // after the tour, land on Agentic AI
      _tourStep = null;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_guideKey, true);
    } catch (_) {
      // The tour still works if this platform cannot save preferences.
    }
  }

  Future<void> _advanceGuide() async {
    final step = _tourStep;
    if (step == null) return;
    switch (step) {
      case 0:
        _scaffoldKey.currentState?.openDrawer();
        await Future<void>.delayed(const Duration(milliseconds: 360));
        if (mounted) setState(() => _tourStep = 1);
        return;
      case 1:
        _scaffoldKey.currentState?.closeDrawer();
        setState(() {
          _page = 'AI Assistant';
          _tourStep = 2;
        });
        await Future<void>.delayed(const Duration(milliseconds: 420));
        return;
      case 2:
        _scaffoldKey.currentState?.openDrawer();
        await Future<void>.delayed(const Duration(milliseconds: 360));
        if (mounted) setState(() => _tourStep = 3);
        return;
      case 3:
        _scaffoldKey.currentState?.closeDrawer();
        setState(() {
          _page = 'Attendance';
          _tourStep = 4;
        });
        await Future<void>.delayed(const Duration(milliseconds: 420));
        return;
      case 4:
        setState(() {
          _page = 'Overview';
          _tourStep = 5;
        });
        await Future<void>.delayed(const Duration(milliseconds: 420));
        return;
      case 5:
        await _finishGuide();
        return;
    }
  }

  Future<void> _backGuide() async {
    final step = _tourStep;
    if (step == null || step == 0) return;
    switch (step) {
      case 1:
        _scaffoldKey.currentState?.closeDrawer();
        setState(() => _tourStep = 0);
        return;
      case 2:
        _scaffoldKey.currentState?.openDrawer();
        await Future<void>.delayed(const Duration(milliseconds: 360));
        if (mounted) setState(() => _tourStep = 1);
        return;
      case 3:
        _scaffoldKey.currentState?.closeDrawer();
        setState(() {
          _page = 'AI Assistant';
          _tourStep = 2;
        });
        await Future<void>.delayed(const Duration(milliseconds: 420));
        return;
      case 4:
        _scaffoldKey.currentState?.openDrawer();
        await Future<void>.delayed(const Duration(milliseconds: 360));
        if (mounted) setState(() => _tourStep = 3);
        return;
      case 5:
        setState(() {
          _page = 'Attendance';
          _tourStep = 4;
        });
        await Future<void>.delayed(const Duration(milliseconds: 420));
        return;
    }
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
      'AI Assistant',
      'Overview',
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
    if (page == 'Overview') return 'Overview';
    if (page == 'Manage Timetable' && role == 'teacher') {
      return 'Create Timetable';
    }
    if (page == 'Attendance' && role == 'teacher') return 'Record Attendance';
    if (page == 'Attendance' && role == 'admin') return 'Student Attendance';
    if (page == 'Leave' && role != 'student') return 'Review Leave';
    if (page == 'Leave') return 'My Leave Requests';
    return page;
  }

  List<_TourTarget> get _tourTargets {
    final role = widget.profile['role']?.toString() ?? 'student';
    return [
      _TourTarget(
        key: _menuTourKey,
        icon: Icons.menu_rounded,
        title: 'Your feature menu',
        description: 'Open this menu anytime to move between your courses, timetable, attendance, coursework, and messages.',
      ),
      _TourTarget(
        key: _aiMenuTourKey,
        icon: Icons.psychology_alt_rounded,
        title: 'AI Assistant and chat history',
        description: 'Open the assistant here. Your conversations stay in the chat list so you can return to them later.',
      ),
      _TourTarget(
        key: _assistantComposerTourKey,
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Ask a question or use a suggestion',
        description: 'Type a question here, or tap a suggestion. Univerze can also guide you to app features when you ask.',
      ),
      _TourTarget(
        key: _attendanceMenuTourKey,
        icon: Icons.bluetooth_searching_rounded,
        title: 'Bluetooth attendance',
        description: 'Open Attendance for your role. Students broadcast a beacon; teachers open a session and scan nearby devices.',
      ),
      _TourTarget(
        key: _attendanceActionTourKey,
        icon: Icons.bluetooth_rounded,
        title: 'Your attendance action',
        description: role == 'student'
            ? 'When your teacher opens attendance, start broadcasting here and confirm your presence.'
            : role == 'teacher'
            ? 'Choose a course and start recording. Nearby student beacons will appear here.'
            : 'Review Bluetooth attendance sessions and student records from this page.',
      ),
      _TourTarget(
        key: _themeTourKey,
        icon: Icons.dark_mode_outlined,
        title: 'Choose your appearance',
        description: 'Switch between the light and dark Indigo themes whenever you like.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.profile['full_name']?.toString() ?? 'Univerze user';
    final role = widget.profile['role']?.toString() ?? 'student';
    final wide = MediaQuery.sizeOf(context).width >= 620;
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final scaffold = Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                leading: const UniverzeLogoMark(size: 34),
                title: const UniverzeWordmark(fontSize: 22),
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
              Expanded(
                child: ListView(
                  children: _pages
                      .map(
                        (item) => AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            color: _page == item
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              key: item == 'AI Assistant'
                                  ? _aiMenuTourKey
                                  : item == 'Attendance'
                                  ? _attendanceMenuTourKey
                                  : null,
                              leading: AnimatedScale(
                                scale: _page == item ? 1.12 : 1,
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOut,
                                child: Icon(
                                  _iconFor(item),
                                  color: _page == item
                                      ? Theme.of(context).colorScheme.primary
                                      : null,
                                ),
                              ),
                              title: Text(_pageLabel(item, role)),
                              selected: _page == item,
                              selectedTileColor: Colors.transparent,
                              onTap: () {
                                setState(() => _page = item);
                                Navigator.pop(context);
                              },
                            ),
                          ),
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
              ListTile(
                leading: const Icon(Icons.help_outline_rounded),
                title: const Text('App guide'),
                onTap: () {
                  _scaffoldKey.currentState?.closeDrawer();
                  Future<void>.delayed(const Duration(milliseconds: 260), () {
                    if (mounted) _openGuide();
                  });
                },
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            key: _menuTourKey,
            tooltip: 'Open features',
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: const Icon(Icons.menu_rounded),
            style: IconButton.styleFrom(
              fixedSize: const Size(40, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
          ),
        ),
        leadingWidth: 56,
        title: _page == 'Overview'
            ? const UniverzeBrand(markSize: 38, fontSize: 22)
            : _AnimatedFeatureTitle(
                title: _pageLabel(_page, role),
                icon: _iconFor(_page),
                page: _page,
              ),
        actions: [
          IconButton(
            key: _themeTourKey,
            tooltip: darkMode
                ? 'Switch to light theme'
                : 'Switch to dark theme',
            onPressed: () =>
                _themeMode.value = darkMode ? ThemeMode.light : ThemeMode.dark,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animation) => RotationTransition(
                turns: Tween<double>(begin: 0.82, end: 1).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Icon(
                darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                key: ValueKey(darkMode),
              ),
            ),
            style: IconButton.styleFrom(
              fixedSize: const Size(40, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
          ),
          if (wide && _page != 'Overview')
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Chip(
                  avatar: const Icon(Icons.verified_user_outlined, size: 17),
                  label: Text(widget.demoMode ? 'DEMO' : role.toUpperCase()),
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                ),
              ),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final curved = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.025),
                    end: Offset.zero,
                  ).animate(curved),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
                    child: child,
                  ),
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(_page),
              child: _page == 'Overview'
                  ? DashboardScreen(
                      profile: widget.profile,
                      service: widget.service,
                      onOpenAi: () => setState(() => _page = 'AI Assistant'),
                      onOpenAttendance: () =>
                          setState(() => _page = 'Attendance'),
                      onOpenPage: (page) {
                        if (_pages.contains(page)) setState(() => _page = page);
                      },
                    )
                  : _page == 'AI Assistant'
                  ? FeatureScreen(
                      page: _page,
                      profile: widget.profile,
                      service: widget.service,
                      assistantComposerTourKey: _assistantComposerTourKey,
                      // The AI agent can switch screens (only to ones in this role's menu).
                      onNavigate: (page) {
                        if (_pages.contains(page)) setState(() => _page = page);
                      },
                    )
                  : FeatureScreen(
                      page: const {'Settings'}.contains(_page)
                          ? 'Unsupported'
                          : _page,
                      profile: widget.profile,
                      service: widget.service,
                      attendanceActionTourKey: _attendanceActionTourKey,
                    ),
            ),
          ),
        ),
      ),
    );
    if (_tourStep == null) return scaffold;
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        _SpotlightTour(
          key: ValueKey(_tourStep),
          target: _tourTargets[_tourStep!],
          step: _tourStep! + 1,
          totalSteps: _tourTargets.length,
          onBack: _tourStep! == 0 ? null : _backGuide,
          onNext: _advanceGuide,
          onSkip: _finishGuide,
        ),
      ],
    );
  }
}

class _AnimatedFeatureTitle extends StatefulWidget {
  const _AnimatedFeatureTitle({
    required this.title,
    required this.icon,
    required this.page,
  });

  final String title;
  final IconData icon;
  final String page;

  @override
  State<_AnimatedFeatureTitle> createState() => _AnimatedFeatureTitleState();
}

class _AnimatedFeatureTitleState extends State<_AnimatedFeatureTitle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_motion.value);
            final angle = widget.page.contains('Timetable')
                ? (t - .5) * .1
                : 0.0;
            final floatY =
                widget.page == 'Messages' || widget.page == 'Announcements'
                ? math.sin(_motion.value * math.pi * 2) * 1.4
                : 0.0;
            return SizedBox(
              width: 36,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 27 + t * 5,
                    height: 27 + t * 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.primary.withValues(alpha: .12 + t * .13),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, floatY),
                    child: Transform.rotate(
                      angle: angle,
                      child: Icon(widget.icon, size: 22, color: colors.primary),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _TourTarget {
  const _TourTarget({
    required this.key,
    required this.icon,
    required this.title,
    required this.description,
  });
  final GlobalKey key;
  final IconData icon;
  final String title;
  final String description;
}

class _SpotlightTour extends StatefulWidget {
  const _SpotlightTour({
    required this.target,
    required this.step,
    required this.totalSteps,
    required this.onNext,
    required this.onSkip,
    this.onBack,
    super.key,
  });
  final _TourTarget target;
  final int step;
  final int totalSteps;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback? onBack;

  @override
  State<_SpotlightTour> createState() => _SpotlightTourState();
}

class _SpotlightTourState extends State<_SpotlightTour>
    with SingleTickerProviderStateMixin {
  final _overlayKey = GlobalKey();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  )..repeat(reverse: true);
  Rect? _targetRect;

  @override
  void initState() {
    super.initState();
    _measureTarget();
  }

  @override
  void didUpdateWidget(covariant _SpotlightTour oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.key != widget.target.key) _measureTarget();
  }

  void _measureTarget() {
    void measureAfterLayout() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final render = widget.target.key.currentContext?.findRenderObject();
        final overlay = _overlayKey.currentContext?.findRenderObject();
        if (render is! RenderBox ||
            overlay is! RenderBox ||
            !render.hasSize ||
            !overlay.hasSize) {
          return;
        }
        final origin =
            render.localToGlobal(Offset.zero) -
            overlay.localToGlobal(Offset.zero);
        final rect = origin & render.size;
        if (_targetRect != rect) setState(() => _targetRect = rect);
      });
    }

    measureAfterLayout();
    // Feature pages animate in for 460 ms. Measure again once that motion has
    // settled so the cutout follows the visible control, not its entrance pose.
    Future<void>.delayed(const Duration(milliseconds: 500), measureAfterLayout);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final target =
          _targetRect ??
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2),
            width: 1,
            height: 1,
          );
      const gap = 14.0;
      final cardWidth = math.min(360.0, size.width - 32.0).toDouble();
      final left = (target.center.dx - cardWidth / 2)
          .clamp(16.0, size.width - cardWidth - 16.0)
          .toDouble();
      final cardHeight = 245.0;
      final below = target.bottom + gap + cardHeight < size.height - 16;
      final top = below
          ? target.bottom + gap
          : (target.top - cardHeight - gap)
                .clamp(16.0, size.height - cardHeight - 16)
                .toDouble();
      return Stack(
        key: _overlayKey,
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => CustomPaint(
                painter: _SpotlightPainter(
                  target: target,
                  pulse: _pulse.value,
                  color: Theme.of(context).colorScheme.primary,
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onSkip,
                ),
              ),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: cardWidth,
            child: _TourCard(
              target: widget.target,
              step: widget.step,
              total: widget.totalSteps,
              onBack: widget.onBack,
              onNext: widget.onNext,
              onSkip: widget.onSkip,
            ),
          ),
        ],
      );
    },
  );
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.target,
    required this.pulse,
    required this.color,
  });
  final Rect target;
  final double pulse;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cutout = RRect.fromRectAndRadius(
      target.inflate(9),
      const Radius.circular(18),
    );
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xB8000719),
    );
    canvas.drawRRect(cutout, Paint()..blendMode = BlendMode.clear);
    canvas.restore();
    final ringRect = target.inflate(9 + pulse * 7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(ringRect, const Radius.circular(22)),
      Paint()
        ..color = color.withValues(alpha: 0.45 * (1 - pulse * .35))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawRRect(
      cutout,
      Paint()
        ..color = color.withValues(alpha: .95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) =>
      oldDelegate.target != target ||
      oldDelegate.pulse != pulse ||
      oldDelegate.color != color;
}

class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.target,
    required this.step,
    required this.total,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
  });
  final _TourTarget target;
  final int step;
  final int total;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Card(
        elevation: 18,
        shadowColor: Colors.black.withValues(alpha: .3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(target.icon, color: colors.primary),
                  ),
                  const Spacer(),
                  Text(
                    '$step of $total',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                target.title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                target.description,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 17),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: step / total,
                  minHeight: 5,
                ),
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  TextButton(onPressed: onSkip, child: const Text('Skip tour')),
                  const Spacer(),
                  if (onBack != null)
                    IconButton(
                      onPressed: onBack,
                      tooltip: 'Previous step',
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  const SizedBox(width: 5),
                  FilledButton.icon(
                    onPressed: onNext,
                    icon: Icon(
                      step == total
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded,
                    ),
                    label: Text(step == total ? 'Finish' : 'Next'),
                  ),
                ],
              ),
            ],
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
            children: [
              Icon(
                Icons.school,
                size: 55,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 18),
              Text(
                'Univerze needs its public connection settings',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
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
    case 'Overview':
      return Icons.space_dashboard_outlined;
    case 'AI Assistant':
      return Icons.psychology_alt_rounded;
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

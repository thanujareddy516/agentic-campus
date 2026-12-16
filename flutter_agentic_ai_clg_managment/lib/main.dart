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
          scaffoldBackgroundColor: const Color(0xFFF4F6F9),
          colorScheme: ColorScheme.fromSeed(
            seedColor: blue,
            primary: blue,
            secondary: const Color(0xFF14998E),
            surface: const Color(0xFFF4F6F9),
            onSurface: const Color(0xFF18283F),
            onSurfaceVariant: const Color(0xFF667085),
            outline: const Color(0xFFDCE3EC),
            outlineVariant: const Color(0xFFDCE3EC),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF4F6F9),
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
              side: const BorderSide(color: Color(0xFFDCE3EC)),
              borderRadius: BorderRadius.circular(16),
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
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: navy,
              overlayColor: blue,
              animationDuration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFFDCE3EC)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          tabBarTheme: TabBarThemeData(
            labelColor: blue,
            unselectedLabelColor: const Color(0xFF7A849D),
            indicatorColor: blue,
            dividerColor: const Color(0xFFDCE3EC),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: blue,
            selectedTileColor: const Color(0xFFE7EEF8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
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
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFDCE3EC)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFDCE3EC)),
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
          scaffoldBackgroundColor: const Color(0xFF111827),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF8FB0F3),
            primary: const Color(0xFF8FB0F3),
            secondary: const Color(0xFF48C7B7),
            brightness: Brightness.dark,
            surface: const Color(0xFF1B2432),
            onSurface: const Color(0xFFF2F4F7),
            onSurfaceVariant: const Color(0xFFAAB5C5),
            outline: const Color(0xFF344054),
            outlineVariant: const Color(0xFF344054),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF111827),
            foregroundColor: Color(0xFFF2F4F7),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF1B2432),
            surfaceTintColor: const Color(0xFF1B2432),
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: Color(0xFF344054)),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF8FB0F3),
              foregroundColor: const Color(0xFF14233D),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              overlayColor: const Color(0xFF8FB0F3),
              animationDuration: const Duration(milliseconds: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF2F4F7),
              overlayColor: const Color(0xFF8FB0F3),
              animationDuration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFF344054)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          tabBarTheme: const TabBarThemeData(
            labelColor: Color(0xFF8FB0F3),
            unselectedLabelColor: Color(0xFFAAB5C5),
            indicatorColor: Color(0xFF8FB0F3),
            dividerColor: Color(0xFF344054),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: const Color(0xFF8FB0F3),
            selectedTileColor: const Color(0xFF25344B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF8FB0F3),
              overlayColor: const Color(0xFF8FB0F3),
              animationDuration: const Duration(milliseconds: 180),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              overlayColor: const Color(0xFF8FB0F3),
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

class _UniSphereHomeState extends State<UniSphereHome>
    with SingleTickerProviderStateMixin {
  // The app opens on Agentic AI.
  String _page = 'AI Assistant';
  String? _previousPage;
  late final AnimationController _pageMotion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final Animation<Offset> _incomingPageSlide = Tween<Offset>(
    begin: const Offset(0, -1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _pageMotion, curve: Curves.easeInOutCubic));
  late final Animation<double> _previousPageFade = Tween<double>(
    begin: 1,
    end: 0,
  ).animate(CurvedAnimation(parent: _pageMotion, curve: Curves.easeInOutCubic));
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _menuTourKey = GlobalKey();
  final _aiMenuTourKey = GlobalKey();
  final _attendanceMenuTourKey = GlobalKey();
  final _assistantComposerTourKey = GlobalKey();
  final _attendanceActionTourKey = GlobalKey();
  final _themeTourKey = GlobalKey();
  int? _tourStep;
  bool _tourVisible = true;
  bool _guideBusy = false;
  int _guideMeasurementEpoch = 0;
  String? _pendingAiPrompt;

  void _navigateTo(String page, {String? prompt}) {
    if (page == _page) {
      if (prompt != null) {
        setState(() => _pendingAiPrompt = prompt);
      }
      return;
    }
    setState(() {
      _previousPage = _page;
      _page = page;
      _pendingAiPrompt = prompt;
    });
    _pageMotion.forward(from: 0);
  }

  void _openAi([String? prompt]) {
    _navigateTo('AI Assistant', prompt: prompt);
    if (prompt != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _page == 'AI Assistant' && _pendingAiPrompt == prompt) {
          setState(() => _pendingAiPrompt = null);
        }
      });
    }
  }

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
    _pageMotion.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          _previousPage != null) {
        setState(() => _previousPage = null);
      }
    });
    _showGuideForFirstUse();
    _checkForUpdate();
  }

  @override
  void dispose() {
    _pageMotion.dispose();
    super.dispose();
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
    setState(() {
      _tourStep = 0;
      _tourVisible = true;
    });
  }

  Future<void> _moveGuideTo(String page, int step) async {
    final drawerWasOpen = _scaffoldKey.currentState?.isDrawerOpen ?? false;
    _scaffoldKey.currentState?.closeDrawer();
    if (drawerWasOpen) {
      await Future<void>.delayed(const Duration(milliseconds: 260));
    }
    if (!mounted) return;
    final pageChanged = _page != page;
    setState(() {
      _tourStep = step;
      _tourVisible = true;
      if (pageChanged) {
        _previousPage = _page;
        _page = page;
        _pendingAiPrompt = null;
      }
    });
    if (!pageChanged) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) setState(() => _guideMeasurementEpoch++);
      return;
    }
    try {
      await _pageMotion.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) {
      setState(() => _guideMeasurementEpoch++);
    }
  }

  Future<void> _finishGuide() async {
    _scaffoldKey.currentState?.closeDrawer();
    setState(() {
      _tourStep = null;
      _tourVisible = false;
    });
    if (_page != 'AI Assistant') _navigateTo('AI Assistant');
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_guideKey, true);
    } catch (_) {
      // The tour still works if this platform cannot save preferences.
    }
  }

  Future<void> _advanceGuide() async {
    if (_guideBusy) return;
    final step = _tourStep;
    if (step == null) return;
    _guideBusy = true;
    try {
      switch (step) {
        case 0:
          _scaffoldKey.currentState?.openDrawer();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (mounted) setState(() => _tourStep = 1);
          return;
        case 1:
          await _moveGuideTo('AI Assistant', 2);
          return;
        case 2:
          _scaffoldKey.currentState?.openDrawer();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (mounted) setState(() => _tourStep = 3);
          return;
        case 3:
          await _moveGuideTo('Attendance', 4);
          return;
        case 4:
          await _moveGuideTo('Overview', 5);
          return;
        case 5:
          await _finishGuide();
          return;
      }
    } finally {
      _guideBusy = false;
    }
  }

  Future<void> _backGuide() async {
    if (_guideBusy) return;
    final step = _tourStep;
    if (step == null || step == 0) return;
    _guideBusy = true;
    try {
      switch (step) {
        case 1:
          _scaffoldKey.currentState?.closeDrawer();
          setState(() => _tourStep = 0);
          return;
        case 2:
          _scaffoldKey.currentState?.openDrawer();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (mounted) setState(() => _tourStep = 1);
          return;
        case 3:
          await _moveGuideTo('AI Assistant', 2);
          return;
        case 4:
          _scaffoldKey.currentState?.openDrawer();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (mounted) setState(() => _tourStep = 3);
          return;
        case 5:
          await _moveGuideTo('Attendance', 4);
          return;
      }
    } finally {
      _guideBusy = false;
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

  Widget _screenFor(BuildContext context, String page) {
    final Widget screen;
    if (page == 'Overview') {
      screen = DashboardScreen(
        profile: widget.profile,
        service: widget.service,
        onOpenAi: _openAi,
        onOpenAttendance: () => _navigateTo('Attendance'),
        onOpenPage: (destination) {
          if (_canNavigateTo(destination)) _navigateTo(destination);
        },
      );
    } else if (page == 'AI Assistant') {
      screen = FeatureScreen(
        page: page,
        profile: widget.profile,
        service: widget.service,
        assistantComposerTourKey: _assistantComposerTourKey,
        initialPrompt: page == _page ? _pendingAiPrompt : null,
        onNavigate: (destination) {
          if (_canNavigateTo(destination)) _navigateTo(destination);
        },
      );
    } else {
      screen = FeatureScreen(
        page: const {'Settings'}.contains(page) ? 'Unsupported' : page,
        profile: widget.profile,
        service: widget.service,
        attendanceActionTourKey: _attendanceActionTourKey,
        onNavigate: (destination) {
          if (_canNavigateTo(destination)) _navigateTo(destination);
        },
      );
    }

    final keyedScreen = KeyedSubtree(
      key: ValueKey('screen:$page'),
      child: screen,
    );
    if (page == 'AI Assistant') return keyedScreen;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1320),
        child: keyedScreen,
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
      if (role == 'student' || role == 'teacher' || role == 'admin')
        'Attendance',
      'Announcements',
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

  bool _canNavigateTo(String page) {
    if (_pages.contains(page)) return true;
    final role = widget.profile['role']?.toString() ?? 'student';
    if (page == 'Manage Timetable') {
      return role == 'teacher' || role == 'admin';
    }
    if (page == 'Create Announcement') {
      return (role == 'teacher' || role == 'admin') &&
          widget.service.client != null;
    }
    return false;
  }

  String _pageLabel(String page, String role) {
    if (page == 'My Courses' && role == 'teacher') return 'Courses I Teach';
    if (page == 'My Courses' && role == 'admin') return 'Courses & Sections';
    if (page == 'Timetable' && role == 'teacher') return 'Teaching Timetable';
    if (page == 'Timetable' && role == 'admin') return 'Campus Timetable';
    if (page == 'Timetable') return 'My Timetable';
    if (page == 'Overview') return 'Overview';
    if (page == 'Manage Timetable' && (role == 'teacher' || role == 'admin')) {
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
                  _navigateTo('Profile');
                  Navigator.pop(context);
                },
              ),
              const Divider(),
              Expanded(
                child: ListView(
                  children: _pages
                      .map(
                        (item) => Material(
                          color: _page == item
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Colors.transparent,
                          surfaceTintColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          clipBehavior: Clip.antiAlias,
                          animationDuration: const Duration(milliseconds: 220),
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
                              _navigateTo(item);
                              Navigator.pop(context);
                            },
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
            : _FeatureTitle(
                title: _pageLabel(_page, role),
                icon: _iconFor(_page),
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
      body: LayoutBuilder(
        builder: (context, _) {
          final previous = _previousPage;
          final currentScreen = RepaintBoundary(
            child: _screenFor(context, _page),
          );
          return ClipRect(
            child: IgnorePointer(
              ignoring: previous != null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (previous != null)
                    FadeTransition(
                      opacity: _previousPageFade,
                      child: RepaintBoundary(
                        child: _screenFor(context, previous),
                      ),
                    ),
                  if (previous == null)
                    currentScreen
                  else
                    SlideTransition(
                      position: _incomingPageSlide,
                      child: currentScreen,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (_tourStep == null) return scaffold;
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        _SpotlightTour(
          target: _tourTargets[_tourStep!],
          visible: _tourVisible,
          snapTargetOnUpdate: false,
          measurementEpoch: _guideMeasurementEpoch,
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

class _FeatureTitle extends StatelessWidget {
  const _FeatureTitle({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: colors.primary),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 23, fontWeight: FontWeight.w700),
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
    required this.visible,
    required this.snapTargetOnUpdate,
    required this.measurementEpoch,
    required this.step,
    required this.totalSteps,
    required this.onNext,
    required this.onSkip,
    this.onBack,
  });
  final _TourTarget target;
  final bool visible;
  final bool snapTargetOnUpdate;
  final int measurementEpoch;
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
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );
  Rect? _fromTargetRect;
  Rect? _targetRect;
  bool _targetReady = false;

  @override
  void initState() {
    super.initState();
    _measureTarget();
  }

  @override
  void didUpdateWidget(covariant _SpotlightTour oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.key != widget.target.key ||
        oldWidget.measurementEpoch != widget.measurementEpoch) {
      _measureTarget();
    }
  }

  void _measureTarget() {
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
      if (_targetRect == rect) {
        if (!_targetReady || widget.snapTargetOnUpdate) {
          setState(() {
            _fromTargetRect = rect;
            _targetReady = true;
            if (widget.snapTargetOnUpdate) _transition.value = 1;
          });
        }
        return;
      }
      final previousTarget = _targetRect;
      final previousFrom = _fromTargetRect;
      final progress = Curves.easeInOutCubic.transform(_transition.value);
      final currentRect = previousTarget == null
          ? rect
          : Rect.lerp(
              previousFrom ?? previousTarget,
              previousTarget,
              progress,
            )!;
      setState(() {
        _fromTargetRect = widget.snapTargetOnUpdate ? rect : currentRect;
        _targetRect = rect;
        _targetReady = true;
        if (widget.snapTargetOnUpdate) {
          _transition.value = 1;
        } else {
          _transition.forward(from: 0);
        }
      });
    });
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  Rect _cardRectFor(Rect target, Size size) {
    const gap = 14.0;
    const cardHeight = 245.0;
    final cardWidth = math.min(360.0, size.width - 32.0).toDouble();
    final left = (target.center.dx - cardWidth / 2)
        .clamp(16.0, size.width - cardWidth - 16.0)
        .toDouble();
    final below = target.bottom + gap + cardHeight < size.height - 16;
    final top = below
        ? target.bottom + gap
        : (target.top - cardHeight - gap)
              .clamp(16.0, size.height - cardHeight - 16)
              .toDouble();
    return Rect.fromLTWH(left, top, cardWidth, cardHeight);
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
      final fromTarget = _fromTargetRect ?? target;
      final cardRect = _cardRectFor(target, size);
      final movingTarget = RectTween(begin: fromTarget, end: target).animate(
        CurvedAnimation(parent: _transition, curve: Curves.easeInOutCubic),
      );
      return AnimatedOpacity(
        opacity: widget.visible && _targetReady ? 1 : 0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: IgnorePointer(
          ignoring: !widget.visible || !_targetReady,
          child: Stack(
            key: _overlayKey,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: movingTarget,
                  builder: (context, _) => CustomPaint(
                    painter: _SpotlightPainter(
                      target: movingTarget.value ?? target,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onSkip,
                    ),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: _transition.duration!,
                curve: Curves.easeInOutCubic,
                left: cardRect.left,
                top: cardRect.top,
                width: cardRect.width,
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
          ),
        ),
      );
    },
  );
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({required this.target, required this.color});
  final Rect target;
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
    final ringRect = target.inflate(15);
    canvas.drawRRect(
      RRect.fromRectAndRadius(ringRect, const Radius.circular(22)),
      Paint()
        ..color = color.withValues(alpha: 0.28)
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
      oldDelegate.target != target || oldDelegate.color != color;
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

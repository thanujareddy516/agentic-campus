import 'dart:async';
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
import 'services/apple_updates.dart';
import 'widgets/apple_updates.dart';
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
  // Paint the app shell before restoring the Supabase session. Awaiting this
  // network/storage initialization here leaves the web startup overlay on
  // screen and delays sign in from appearing.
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
          scaffoldBackgroundColor: const Color(0xFFF4F6F8),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF315477),
            primary: const Color(0xFF315477),
            onPrimary: Colors.white,
            secondary: const Color(0xFF6D8CAA),
            surface: const Color(0xFFFAFBFC),
            onSurface: const Color(0xFF1E2D40),
            onSurfaceVariant: const Color(0xFF657387),
            outline: const Color(0xFFDCE2E9),
            outlineVariant: const Color(0xFFDCE2E9),
            primaryContainer: const Color(0xFFE5EBF2),
            onPrimaryContainer: const Color(0xFF263A50),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF4F6F8),
            foregroundColor: Color(0xFF1E2D40),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            color: Colors.white,
            surfaceTintColor: Colors.white,
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: Color(0xFFDCE2E9)),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF315477),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              overlayColor: const Color(0xFF315477).withValues(alpha: .12),
              animationDuration: const Duration(milliseconds: 160),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF1E2D40),
              overlayColor: const Color(0xFF315477).withValues(alpha: .10),
              animationDuration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFFDCE2E9)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          tabBarTheme: TabBarThemeData(
            labelColor: const Color(0xFF315477),
            unselectedLabelColor: const Color(0xFF657387),
            indicatorColor: const Color(0xFF315477),
            dividerColor: const Color(0xFFDCE2E9),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: const Color(0xFF315477),
            selectedTileColor: const Color(0xFFE5EBF2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF315477),
              overlayColor: const Color(0xFF315477).withValues(alpha: .10),
              animationDuration: const Duration(milliseconds: 160),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              overlayColor: const Color(0xFF315477).withValues(alpha: .10),
              animationDuration: const Duration(milliseconds: 160),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFDCE2E9)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFDCE2E9)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF315477),
                width: 1.5,
              ),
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
          scaffoldBackgroundColor: const Color(0xFF080D16),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF8FBDF0),
            primary: const Color(0xFF8FBDF0),
            onPrimary: const Color(0xFF080D16),
            secondary: const Color(0xFFA9C9EA),
            brightness: Brightness.dark,
            surface: const Color(0xFF111A28),
            surfaceContainerLowest: const Color(0xFF080D16),
            surfaceContainerLow: const Color(0xFF0C1420),
            surfaceContainer: const Color(0xFF111B2A),
            surfaceContainerHigh: const Color(0xFF172438),
            surfaceContainerHighest: const Color(0xFF1D2B40),
            onSurface: const Color(0xFFF1F6FC),
            onSurfaceVariant: const Color(0xFFB3C1D2),
            outline: const Color(0xFF2B3B51),
            outlineVariant: const Color(0xFF26364B),
            primaryContainer: const Color(0xFF1B2A40),
            onPrimaryContainer: const Color(0xFFF1F6FC),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF080D16),
            foregroundColor: Color(0xFFF1F6FC),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF111A28),
            surfaceTintColor: const Color(0xFF111A28),
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: Color(0xFF2B3B51)),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF8FBDF0),
              foregroundColor: const Color(0xFF10243D),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              overlayColor: const Color(0x1F8FBDF0),
              animationDuration: const Duration(milliseconds: 160),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF1F6FC),
              overlayColor: const Color(0x148FBDF0),
              animationDuration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: const BorderSide(color: Color(0xFF2B3B51)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          tabBarTheme: const TabBarThemeData(
            labelColor: Color(0xFF8FBDF0),
            unselectedLabelColor: Color(0xFFB3C1D2),
            indicatorColor: Color(0xFF8FBDF0),
            dividerColor: Color(0xFF26364B),
          ),
          listTileTheme: ListTileThemeData(
            iconColor: const Color(0xFF8FBDF0),
            selectedTileColor: const Color(0xFF1B2A40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF8FBDF0),
              overlayColor: const Color(0x148FBDF0),
              animationDuration: const Duration(milliseconds: 160),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              overlayColor: const Color(0x148FBDF0),
              animationDuration: const Duration(milliseconds: 160),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF101927),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2B3B51)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2B3B51)),
            ),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF8FBDF0), width: 1.5),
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

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _authSubscription;
  Session? _session;
  Object? _initializationError;
  bool _authReady = false;

  @override
  void initState() {
    super.initState();
    _initializeSupabase();
  }

  Future<void> _initializeSupabase() async {
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        publishableKey: _supabasePublishableKey,
      );
      if (!mounted) return;
      final auth = Supabase.instance.client.auth;
      _session = auth.currentSession;
      _authSubscription = auth.onAuthStateChange.listen((state) {
        if (mounted) setState(() => _session = state.session);
      });
      setState(() {
        _authReady = true;
        _initializationError = null;
      });
    } catch (error) {
      if (mounted) setState(() => _initializationError = error);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializationError != null) {
      return _StartupErrorScreen(onRetry: _initializeSupabase);
    }
    final session = _session;
    if (session != null) {
      return _ProfileGate(key: ValueKey(session.user.id));
    }
    return SignInScreen(
      url: _supabaseUrl,
      publicKey: _supabasePublishableKey,
      backendUrl: const bool.fromEnvironment('ENABLE_RECOVERY_LOOKUP') ? _backendUrl : null,
      authReady: _authReady,
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44),
            const SizedBox(height: 12),
            Text(
              'Could not connect securely',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text('Check your connection and try again.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    ),
  );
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
        final status = profile['approval_status']?.toString() ?? 'pending';
        final rejected = status == 'rejected';
        final deactivated = status == 'deactivated';
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    rejected ? Icons.block_outlined : Icons.hourglass_top,
                    size: 50,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    rejected
                        ? 'Account request rejected'
                        : deactivated
                            ? 'Account inactive'
                            : 'Waiting for approval',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    rejected
                        ? 'Hi ${profile['full_name'] ?? ''}, the admin rejected your sign-up request. Contact the Dean’s office if you think this is a mistake.'
                        : deactivated
                            ? 'Hi ${profile['full_name'] ?? ''}, your account is inactive. Contact the Dean’s office.'
                            : 'Hi ${profile['full_name'] ?? ''}, your account is waiting for the Dean’s approval. Please check again later.',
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
  static const Duration _pageTransitionDuration = Duration(milliseconds: 180);

  // Overview is the landing page; users can open AI from the rail or dashboard.
  String _page = 'Overview';
  String? _previousPage;
  final List<String> _visitedPages = ['Overview'];
  final Map<String, Widget> _screenWidgets = {};
  final Map<String, int> _pageVisits = {'Overview': 0};
  late final AnimationController _pageMotion = AnimationController(
    vsync: this,
    duration: _pageTransitionDuration,
  );
  late final Animation<Offset> _incomingPageSlide = Tween<Offset>(
    begin: const Offset(.025, 0),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _pageMotion, curve: Curves.easeOutCubic));
  late final Animation<double> _incomingPageFade = Tween<double>(
    begin: .92,
    end: 1,
  ).animate(CurvedAnimation(parent: _pageMotion, curve: Curves.easeOutCubic));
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
  bool _railExpanded = false;
  String? _pendingAiPrompt;
  int _unreadNotificationCount = 0;
  int _notificationReadRevision = 0;
  Timer? _notificationRefreshTimer;

  bool get _usesFeatureRail => MediaQuery.sizeOf(context).width >= 1000;

  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;

  void _startPageMotion() {
    if (_reduceMotion) {
      _pageMotion.value = 1;
    } else {
      _pageMotion.forward(from: 0);
    }
  }

  Future<void> _openGuideNavigation({required GlobalKey targetKey}) async {
    if (_usesFeatureRail) {
      if (_railExpanded) return;
      setState(() => _railExpanded = true);
      await _waitForNavigationMotion(targetKey: targetKey);
      return;
    }
    _scaffoldKey.currentState?.openDrawer();
    await _waitForNavigationMotion(targetKey: targetKey);
  }

  Future<void> _waitForNavigationMotion({GlobalKey? targetKey}) async {
    if (!_reduceMotion) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    if (mounted) await WidgetsBinding.instance.endOfFrame;
    if (mounted && targetKey != null) {
      setState(() => _guideMeasurementEpoch++);
    }
  }

  void _openDestination(String destination) {
    if (destination == 'Reset password') {
      final email = widget.service.client?.auth.currentUser?.email;
      if (email == null || email.isEmpty) return;
      Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => ResetPasswordScreen(
          url: _supabaseUrl,
          publicKey: _supabasePublishableKey,
          email: email,
          signedIn: true,
        )),
      );
      return;
    }
    if (_canNavigateTo(destination)) _navigateTo(destination);
  }

  void _navigateTo(String page, {String? prompt}) {
    if (prompt != null) _screenWidgets.remove('AI Assistant');
    if (page == _page) {
      if (prompt != null) {
        setState(() => _pendingAiPrompt = prompt);
      }
      return;
    }
    setState(() {
      _previousPage = _page;
      _page = page;
      if (!_visitedPages.contains(page)) _visitedPages.add(page);
      _pageVisits.update(page, (visits) => visits + 1, ifAbsent: () => 1);
      _screenWidgets.remove(page);
      _pendingAiPrompt = prompt;
    });
    _startPageMotion();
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

  Future<void> _showNotificationCenter() async {
    final announcements = widget.service.loadAnnouncements();
    final assignments = widget.service.demoMode
        ? Future.value(<Map<String, dynamic>>[])
        : widget.service.loadAssignments();
    var markedSeen = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_none_rounded),
            SizedBox(width: 10),
            Text('Updates'),
          ],
        ),
        content: SizedBox(
          width: math.max(
            0,
            math.min(520, MediaQuery.sizeOf(context).width - 56),
          ),
          child:
              FutureBuilder<
                (List<Map<String, dynamic>>, List<Map<String, dynamic>>)
              >(
                future: Future.wait([announcements, assignments])
                    .then((items) => (items[0], items[1])),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 140,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return const Text(
                      'Updates could not be loaded. Check your connection and try again.',
                    );
                  }
                  if (snapshot.hasData && !markedSeen) {
                    markedSeen = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      setState(() => _unreadNotificationCount = 0);
                      _markNotificationsSeen();
                    });
                  }
                  final updates = <_CampusUpdate>[];
                  for (final item
                      in snapshot.data?.$1 ?? const <Map<String, dynamic>>[]) {
                    updates.add(
                      _CampusUpdate(
                        title: item['title']?.toString() ?? 'Announcement',
                        description: item['body']?.toString() ?? '',
                        audience: _announcementAudience(item),
                        postedAt: _formatUpdateTime(item['created_at']),
                        sortAt:
                            DateTime.tryParse(
                              item['created_at']?.toString() ?? '',
                            ) ??
                            DateTime.fromMillisecondsSinceEpoch(0),
                        page: 'Announcements',
                        icon: Icons.campaign_outlined,
                      ),
                    );
                  }
                  for (final item
                      in snapshot.data?.$2 ?? const <Map<String, dynamic>>[]) {
                    updates.add(
                      _CampusUpdate(
                        title: item['title']?.toString() ?? 'Coursework',
                        description: item['description']?.toString() ?? '',
                        audience:
                            _nestedValue(item['courses'], 'code') ??
                            'Your coursework',
                        postedAt: 'Due ${_formatUpdateTime(item['due_at'])}',
                        sortAt:
                            DateTime.tryParse(
                              item['created_at']?.toString() ?? '',
                            ) ??
                            DateTime.fromMillisecondsSinceEpoch(0),
                        page: 'Coursework',
                        icon: Icons.assignment_outlined,
                      ),
                    );
                  }
                  updates.sort((a, b) => b.sortAt.compareTo(a.sortAt));
                  if (updates.isEmpty) {
                    return const Text(
                      'You’re all caught up. New announcements and coursework will appear here.',
                    );
                  }
                  return ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .55,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: updates
                          .take(20)
                          .map(
                            (item) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                isThreeLine: true,
                                leading: CircleAvatar(
                                  child: Icon(item.icon, size: 20),
                                ),
                                title: Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${item.audience} · ${item.postedAt}'
                                  '${item.description.isEmpty ? '' : '\n${item.description}'}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  Navigator.pop(dialogContext);
                                  if (item.page == 'Announcements') {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                          if (mounted) {
                                            _showAnnouncementDetails(item);
                                          }
                                        });
                                  } else {
                                    _navigateTo(item.page);
                                  }
                                },
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  );
                },
              ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  String _announcementAudience(Map<String, dynamic> announcement) {
    final course = _nestedValue(announcement['courses'], 'code');
    return course == null ? 'Everyone' : 'Course $course';
  }

  String? _nestedValue(dynamic value, String key) =>
      value is Map ? value[key]?.toString() : null;

  String _formatUpdateTime(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Time unavailable';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour < 12 ? 'AM' : 'PM';
    return '${months[date.month - 1]} ${date.day}, $hour:$minute $period';
  }

  void _showAnnouncementDetails(_CampusUpdate update) {
    showDialog<void>(
      context: context,
      builder: (detailContext) => AlertDialog(
        title: Text(update.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${update.audience} · ${update.postedAt}'),
              if (update.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(update.description),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(detailContext);
              _navigateTo('Announcements');
            },
            child: const Text('All announcements'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(detailContext),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  String get _notificationReadKey {
    final user = widget.profile['id'] ?? widget.profile['email'] ?? 'guest';
    return 'unisphere_notifications_seen_${user.toString().toLowerCase()}';
  }

  Future<void> _refreshUnreadNotifications() async {
    if (widget.service.demoMode) return;
    final revision = _notificationReadRevision;
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(_notificationReadKey);
      final now = DateTime.now().toUtc();
      // On first use, show updates from the last day so a newly signed-in user
      // can notice a campus announcement posted before opening the app.
      final seenAt =
          DateTime.tryParse(stored ?? '') ??
          now.subtract(const Duration(days: 1));
      final results = await Future.wait([
        widget.service.loadAnnouncements(),
        widget.service.loadAssignments(),
      ]);
      final unread = [...results[0], ...results[1]].where((item) {
        final createdAt = DateTime.tryParse(
          item['created_at']?.toString() ?? '',
        );
        return createdAt != null && createdAt.isAfter(seenAt);
      }).length;
      if (!mounted || revision != _notificationReadRevision) return;
      setState(() => _unreadNotificationCount = unread);
      if (stored == null &&
          preferences.getString(_notificationReadKey) == null &&
          revision == _notificationReadRevision) {
        await preferences.setString(
          _notificationReadKey,
          seenAt.toIso8601String(),
        );
      }
    } catch (_) {
      // Keep the last known badge value while the network is unavailable.
    }
  }

  Future<void> _markNotificationsSeen() async {
    _notificationReadRevision++;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _notificationReadKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {
      // The updates list remains available if local storage is unavailable.
    }
  }

  Widget _notificationIcon() => Stack(
    clipBehavior: Clip.none,
    children: [
      const Icon(Icons.notifications_none_rounded),
      if (_unreadNotificationCount > 0)
        Positioned(
          top: -7,
          right: -9,
          child: Container(
            constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: const BoxDecoration(
              color: Color(0xFFDA3448),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              _unreadNotificationCount > 99
                  ? '99+'
                  : '$_unreadNotificationCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
    ],
  );

  void _showContextHelp() {
    final details = switch (_page) {
      'Attendance' => (
        'Bluetooth attendance',
        'Teachers open a session for a class. Students enable Bluetooth and start broadcasting while the session is active. Keep the app open until check-in completes.',
      ),
      'AI Assistant' => (
        'AI assistant',
        'Ask about campus tasks in plain language. Review generated guidance before acting on important academic information.',
      ),
      'Coursework' => (
        'Coursework',
        'Open a course to review assignments and materials. Check due dates and follow the instructions provided by your instructor.',
      ),
      _ => (
        'Help for ${_pageLabel(_page, widget.profile['role']?.toString() ?? 'student')}',
        'Use the navigation menu to move between campus features. Search can find features, courses, assignments, and announcements.',
      ),
    };
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.help_outline_rounded),
        title: Text(details.$1),
        content: Text(details.$2),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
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
    _pageMotion.addStatusListener(_onPageMotionStatus);
    _pageMotion.value = 1;
    _refreshUnreadNotifications();
    _notificationRefreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshUnreadNotifications(),
    );
    _showGuideForFirstUse();
    _checkForUpdate();
  }

  @override
  void dispose() {
    _notificationRefreshTimer?.cancel();
    _pageMotion.removeStatusListener(_onPageMotionStatus);
    _pageMotion.dispose();
    super.dispose();
  }

  void _onPageMotionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _previousPage == null) return;
    setState(() {
      _visitedPages.removeWhere((page) => page != _page);
      _screenWidgets.removeWhere((page, _) => page != _page);
      _previousPage = null;
    });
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
    final drawerWasOpen =
        !_usesFeatureRail && (_scaffoldKey.currentState?.isDrawerOpen ?? false);
    if (!_usesFeatureRail) _scaffoldKey.currentState?.closeDrawer();
    if (drawerWasOpen) {
      await _waitForNavigationMotion(
        targetKey: _page == 'AI Assistant'
            ? _attendanceMenuTourKey
            : _aiMenuTourKey,
      );
    }
    if (!mounted) return;
    final pageChanged = _page != page;
    setState(() {
      _tourStep = step;
      _tourVisible = true;
      if (pageChanged) {
        _previousPage = _page;
        _page = page;
        if (!_visitedPages.contains(page)) _visitedPages.add(page);
        _pageVisits.update(page, (visits) => visits + 1, ifAbsent: () => 1);
        _screenWidgets.remove(page);
        _pendingAiPrompt = null;
      }
    });
    if (!pageChanged) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) setState(() => _guideMeasurementEpoch++);
      return;
    }
    if (_reduceMotion) {
      _pageMotion.value = 1;
    } else {
      try {
        await _pageMotion.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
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
      _railExpanded = false;
    });
    if (_page != 'Overview') _navigateTo('Overview');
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
    setState(() => _guideBusy = true);
    try {
      switch (step) {
        case 0:
          await _openGuideNavigation(targetKey: _aiMenuTourKey);
          if (mounted) setState(() => _tourStep = 1);
          return;
        case 1:
          await _moveGuideTo('AI Assistant', 2);
          return;
        case 2:
          await _openGuideNavigation(targetKey: _attendanceMenuTourKey);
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
    } catch (_) {
      if (!mounted) return;
      if (step + 1 >= _tourTargets.length) {
        await _finishGuide();
      } else {
        setState(() {
          _tourStep = step + 1;
          _tourVisible = true;
          _guideMeasurementEpoch++;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _guideBusy = false);
      } else {
        _guideBusy = false;
      }
    }
  }

  Future<void> _backGuide() async {
    if (_guideBusy) return;
    final step = _tourStep;
    if (step == null || step == 0) return;
    setState(() => _guideBusy = true);
    try {
      switch (step) {
        case 1:
          if (_usesFeatureRail) {
            setState(() => _railExpanded = false);
            await _waitForNavigationMotion(targetKey: _aiMenuTourKey);
            if (mounted) {
              setState(() {
                _tourStep = 0;
                _guideMeasurementEpoch++;
              });
            }
          } else {
            _scaffoldKey.currentState?.closeDrawer();
            setState(() => _tourStep = 0);
          }
          return;
        case 2:
          await _openGuideNavigation(targetKey: _aiMenuTourKey);
          if (mounted) setState(() => _tourStep = 1);
          return;
        case 3:
          await _moveGuideTo('AI Assistant', 2);
          return;
        case 4:
          await _openGuideNavigation(targetKey: _attendanceMenuTourKey);
          if (mounted) setState(() => _tourStep = 3);
          return;
        case 5:
          await _moveGuideTo('Attendance', 4);
          return;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _tourStep = step > 0 ? step - 1 : 0;
          _tourVisible = true;
          _guideMeasurementEpoch++;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _guideBusy = false);
      } else {
        _guideBusy = false;
      }
    }
  }

  Future<void> _checkForUpdate() async {
    if (supportsAppleUpdates) return checkAppleUpdates(context);
    final latest = await newerBuildAvailable();
    if (latest == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showMaterialBanner(
      MaterialBanner(
        leading: Icon(
          Icons.system_update,
          color: Theme.of(context).colorScheme.primary,
        ),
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
        onNavigate: _openDestination,
      );
    } else {
      screen = FeatureScreen(
        page: const {'Settings'}.contains(page) ? 'Unsupported' : page,
        profile: widget.profile,
        service: widget.service,
        attendanceActionTourKey: _attendanceActionTourKey,
        onNavigate: _openDestination,
      );
    }

    final keyedScreen = KeyedSubtree(
      key: ValueKey('screen:$page:${_pageVisits[page] ?? 0}'),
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

  Widget _cachedPageLayer(
    BuildContext context,
    String page, {
    required bool isTransitioning,
  }) {
    final isCurrent = page == _page;
    final isOutgoing = isTransitioning && page == _previousPage;
    final isVisible = isCurrent || isOutgoing;
    final screen = _screenWidgets.putIfAbsent(
      page,
      () => _screenFor(context, page),
    );
    Widget content = RepaintBoundary(child: screen);

    if (isCurrent) {
      content = IgnorePointer(
        ignoring: isTransitioning,
        child: FadeTransition(
          opacity: _incomingPageFade,
          child: SlideTransition(position: _incomingPageSlide, child: content),
        ),
      );
    } else if (isOutgoing) {
      content = IgnorePointer(
        child: AnimatedBuilder(
          animation: _pageMotion,
          child: content,
          builder: (context, child) => Opacity(
            opacity: 1 - (_pageMotion.value * .18),
            child: FractionalTranslation(
              translation: Offset(-.012 * _pageMotion.value, 0),
              child: child,
            ),
          ),
        ),
      );
    }

    return Offstage(
      key: ValueKey('cached-page:$page'),
      offstage: !isVisible,
      child: TickerMode(
        enabled: isCurrent,
        child: ExcludeSemantics(excluding: !isCurrent, child: content),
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
      if (role == 'admin') 'Manage Accounts',
      'Messages',
      'Profile',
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
    if (page == 'Profile') return 'Profile & settings';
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
        icon: Icons.auto_awesome_rounded,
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

  Widget _featureRail(BuildContext context, String role) {
    final colors = Theme.of(context).colorScheme;
    final extended = _railExpanded;
    final pages = ['Overview', ..._pages.where((page) => page != 'Overview')];

    Widget utilityTile(String label, IconData icon, VoidCallback onTap) {
      final tile = ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -2),
        minLeadingWidth: 40,
        contentPadding: EdgeInsets.symmetric(horizontal: extended ? 14 : 16),
        leading: Icon(icon),
        title: extended ? Text(label, maxLines: 1) : null,
        onTap: onTap,
      );
      return extended ? tile : Tooltip(message: label, child: tile);
    }

    return Material(
      color: colors.surface,
      child: AnimatedContainer(
        duration: _reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeInOutCubic,
        width: extended ? 248 : 76,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (extended && constraints.maxWidth >= 220) {
                      return Padding(
                        padding: const EdgeInsets.only(left: 16, right: 8),
                        child: Row(
                          children: [
                            const UniverzeLogoMark(size: 32),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: UniverzeWordmark(fontSize: 19),
                                ),
                              ),
                            ),
                            IconButton(
                              key: _menuTourKey,
                              tooltip: 'Collapse navigation',
                              onPressed: () =>
                                  setState(() => _railExpanded = false),
                              icon: const Icon(Icons.menu_open_rounded),
                            ),
                          ],
                        ),
                      );
                    }
                    return Center(
                      child: IconButton(
                        key: _menuTourKey,
                        tooltip: extended
                            ? 'Collapse navigation'
                            : 'Expand navigation',
                        onPressed: () =>
                            setState(() => _railExpanded = !_railExpanded),
                        icon: Icon(
                          extended
                              ? Icons.menu_open_rounded
                              : Icons.menu_rounded,
                        ),
                      ),
                    );
                  },
                ),
              ),
              Divider(height: 1, color: colors.outlineVariant),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  itemExtent: 42,
                  itemCount: pages.length,
                  itemBuilder: (context, index) {
                    final page = pages[index];
                    final selected = _page == page;
                    final label = _pageLabel(page, role);
                    final tile = Material(
                      color: selected
                          ? colors.primaryContainer
                          : Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      animationDuration: _reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: ListTile(
                        key: page == 'AI Assistant'
                            ? _aiMenuTourKey
                            : page == 'Attendance'
                            ? _attendanceMenuTourKey
                            : null,
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -2),
                        minLeadingWidth: 40,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: extended ? 14 : 8,
                        ),
                        leading: Icon(
                          _iconFor(page),
                          color: selected ? colors.primary : null,
                        ),
                        title: extended
                            ? Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            : null,
                        selected: selected,
                        selectedTileColor: Colors.transparent,
                        onTap: () => _navigateTo(page),
                      ),
                    );
                    return extended
                        ? tile
                        : Tooltip(message: label, child: tile);
                  },
                ),
              ),
              Divider(height: 1, color: colors.outlineVariant),
              utilityTile('App guide', Icons.help_outline_rounded, _openGuide),
              if (!widget.demoMode)
                utilityTile(
                  'Sign out',
                  Icons.logout_rounded,
                  () => Supabase.instance.client.auth.signOut(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.profile['full_name']?.toString() ?? 'Univerze user';
    final role = widget.profile['role']?.toString() ?? 'student';
    final wide = MediaQuery.sizeOf(context).width >= 620;
    final desktop = _usesFeatureRail;
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final scaffold = Scaffold(
      key: _scaffoldKey,
      drawer: desktop
          ? null
          : Drawer(
              backgroundColor: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: Column(
                  children: [
                    ListTile(
                      leading: const UniverzeLogoMark(size: 34),
                      title: const UniverzeWordmark(fontSize: 22),
                    ),
                    ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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
                                    ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                    : Colors.transparent,
                                surfaceTintColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                clipBehavior: Clip.antiAlias,
                                animationDuration: const Duration(
                                  milliseconds: 220,
                                ),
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
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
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
                        Future<void>.delayed(
                          const Duration(milliseconds: 260),
                          () {
                            if (mounted) _openGuide();
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
      appBar: AppBar(
        leading: desktop
            ? null
            : Builder(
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
        leadingWidth: desktop ? 0 : 56,
        title: _page == 'Overview'
            ? const UniverzeBrand(markSize: 38, fontSize: 22)
            : _FeatureTitle(
                title: _pageLabel(_page, role),
                icon: _iconFor(_page),
              ),
        actions: [
          if (wide) ...[
            IconButton(
              tooltip: 'Notifications and updates',
              iconSize: 21,
              onPressed: _showNotificationCenter,
              icon: _notificationIcon(),
            ),
            IconButton(
              tooltip: 'Help for this page',
              iconSize: 21,
              onPressed: _showContextHelp,
              icon: const Icon(Icons.help_outline_rounded),
            ),
          ] else
            PopupMenuButton<String>(
              tooltip: 'More options',
              onSelected: (action) {
                if (action == 'updates') _showNotificationCenter();
                if (action == 'help') _showContextHelp();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'updates',
                  child: ListTile(
                    leading: _notificationIcon(),
                    title: Text('Updates'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'help',
                  child: ListTile(
                    leading: Icon(Icons.help_outline_rounded),
                    title: Text('Help'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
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
        ],
      ),
      body: AnimatedBuilder(
        animation: _pageMotion,
        builder: (context, _) {
          final isTransitioning = _pageMotion.status == AnimationStatus.forward;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final page in _visitedPages)
                  _cachedPageLayer(
                    context,
                    page,
                    isTransitioning: isTransitioning,
                  ),
              ],
            ),
          );
        },
      ),
    );
    final appShell = desktop
        ? Row(
            children: [
              _featureRail(context, role),
              Expanded(child: scaffold),
            ],
          )
        : scaffold;
    return Stack(
      fit: StackFit.expand,
      children: [
        appShell,
        if (_tourStep != null)
          _SpotlightTour(
            target: _tourTargets[_tourStep!],
            visible: _tourVisible,
            snapTargetOnUpdate: false,
            measurementEpoch: _guideMeasurementEpoch,
            step: _tourStep! + 1,
            totalSteps: _tourTargets.length,
            busy: _guideBusy,
            onBack: _tourStep == 0 ? null : _backGuide,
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

class _CampusUpdate {
  const _CampusUpdate({
    required this.title,
    required this.description,
    required this.audience,
    required this.postedAt,
    required this.sortAt,
    required this.page,
    required this.icon,
  });

  final String title;
  final String description;
  final String audience;
  final String postedAt;
  final DateTime sortAt;
  final String page;
  final IconData icon;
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
    required this.busy,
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
  final bool busy;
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
    duration: const Duration(milliseconds: 240),
  );
  Rect? _fromTargetRect;
  Rect? _targetRect;
  bool _targetReady = false;
  Size? _lastOverlaySize;

  @override
  void initState() {
    super.initState();
    _measureTarget();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _transition.duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240);
  }

  @override
  void didUpdateWidget(covariant _SpotlightTour oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.key != widget.target.key ||
        oldWidget.measurementEpoch != widget.measurementEpoch) {
      _measureTarget();
    }
  }

  void _measureTarget({int retry = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final render = widget.target.key.currentContext?.findRenderObject();
      final overlay = _overlayKey.currentContext?.findRenderObject();
      if (overlay is! RenderBox || !overlay.hasSize || overlay.size.isEmpty) {
        if (retry < 8) {
          WidgetsBinding.instance.scheduleFrame();
          _measureTarget(retry: retry + 1);
        }
        _setFallbackTarget(MediaQuery.sizeOf(context));
        return;
      }
      if (render is! RenderBox || !render.hasSize || render.size.isEmpty) {
        if (retry < 8) {
          WidgetsBinding.instance.scheduleFrame();
          _measureTarget(retry: retry + 1);
        }
        _setFallbackTarget(overlay.size);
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

  void _setFallbackTarget(Size size) {
    if (_targetReady) return;
    final fallback = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 2,
      height: 2,
    );
    setState(() {
      _fromTargetRect = fallback;
      _targetRect = fallback;
      _targetReady = true;
      _transition.value = 1;
    });
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  Rect _cardRectFor(Rect target, Size size) {
    const gap = 14.0;
    final cardHeight = math.min(400.0, size.height - 32.0).toDouble();
    final cardWidth = math.min(400.0, size.width - 32.0).toDouble();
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
      final reduceMotion = MediaQuery.of(context).disableAnimations;
      if (_lastOverlaySize != null && _lastOverlaySize != size) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _measureTarget();
        });
      }
      _lastOverlaySize = size;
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
        opacity: widget.visible ? 1 : 0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: IgnorePointer(
          // Keep the tour controls interactive while the target geometry is
          // being measured. The card is useful even during that brief frame,
          // and gating the whole overlay on measurement can make taps fall
          // through to the page during route and rail transitions.
          ignoring: !widget.visible,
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
                duration: reduceMotion ? Duration.zero : _transition.duration!,
                curve: Curves.easeInOutCubic,
                left: cardRect.left,
                top: cardRect.top,
                width: cardRect.width,
                child: _TourCard(
                  target: widget.target,
                  step: widget.step,
                  total: widget.totalSteps,
                  reduceMotion: reduceMotion,
                  busy: widget.busy,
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
    required this.reduceMotion,
    required this.busy,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
  });
  final _TourTarget target;
  final int step;
  final int total;
  final bool reduceMotion;
  final bool busy;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math
              .min(400, MediaQuery.sizeOf(context).height - 32)
              .toDouble(),
        ),
        child: Card(
          elevation: 18,
          shadowColor: Colors.black.withValues(alpha: .3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: SingleChildScrollView(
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
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: .9, end: 1)
                                      .animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              ),
                          child: Icon(
                            target.icon,
                            key: ValueKey(target.icon),
                            color: colors.primary,
                          ),
                        ),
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
                  AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, .035),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Column(
                      key: ValueKey(step),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 17),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: (step - 1) / total,
                        end: step / total,
                      ),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      builder: (context, progress, _) =>
                          LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                          ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      TextButton(
                        onPressed: busy ? null : onSkip,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 40),
                        ),
                        child: const Text('Skip tour'),
                      ),
                      const Spacer(),
                      if (onBack != null)
                        IconButton(
                          onPressed: busy ? null : onBack,
                          tooltip: 'Previous step',
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      const SizedBox(width: 5),
                      FilledButton.icon(
                        onPressed: busy ? null : onNext,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(0, 40),
                        ),
                        icon: busy
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                step == total
                                    ? Icons.check_rounded
                                    : Icons.arrow_forward_rounded,
                              ),
                        label: Text(
                          busy
                              ? 'Moving…'
                              : step == total
                              ? 'Finish'
                              : 'Next',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
                'BACKEND_URL is needed for the AI assistant and admin account approvals. Do not put server secrets in Flutter.',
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
      return Icons.auto_awesome_rounded;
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
    case 'Manage Accounts':
      return Icons.manage_accounts_outlined;
    case 'Messages':
      return Icons.mail_outline;
    case 'Profile':
      return Icons.person_outline;
    default:
      return Icons.settings_outlined;
  }
}

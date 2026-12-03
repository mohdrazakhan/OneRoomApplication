// lib/app.dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/rooms_provider.dart';
import 'services/navigation_service.dart';
import 'services/notification_service.dart';
import 'services/subscription_service.dart';
import 'services/deep_link_service.dart';

// Screens (adjust imports if your paths differ)
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/auth/account_recovery_screen.dart';
import 'screens/home/dashboard_screen.dart';
import 'screens/home/create_room_screen.dart';
import 'screens/home/join_room_screen.dart';
import 'screens/expenses/expenses_list_screen.dart';
import 'screens/subscription/subscription_screen.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static const String routeLogin = '/login';
  static const String routeSignup = '/signup';
  static const String routeDashboard = '/dashboard';
  static const String routeCreateRoom = '/create-room';
  static const String routeJoinRoom = '/join-room';
  static const String routeRoomExpenses = '/room-expenses';
  static const String routeSubscription = '/subscription';

  @override
  Widget build(BuildContext context) {
    // Modern Material 3 theme with beautiful colors
    final lightColorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6366F1), // Indigo
      brightness: Brightness.light,
      primary: const Color(0xFF6366F1),
      secondary: const Color(0xFF8B5CF6),
      tertiary: const Color(0xFFEC4899),
    );

    final baseTheme = ThemeData(
      colorScheme: lightColorScheme,
      useMaterial3: true,
      fontFamily: 'SF Pro Display',

      // AppBar theme
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: Colors.transparent,
        // Ensure icons and default foreground content are clearly visible on light backgrounds
        foregroundColor: lightColorScheme.onSurface,
        // Explicitly set title color to avoid white titles on transparent app bars
        titleTextStyle: TextStyle(
          color: lightColorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: lightColorScheme.onSurface),
        actionsIconTheme: IconThemeData(color: lightColorScheme.onSurface),
      ),

      // Card theme
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
      ),

      // Elevated button theme
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),

      // Input decoration theme
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightColorScheme.surfaceContainerHighest.withValues(
          alpha: 0.3,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: lightColorScheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: lightColorScheme.error, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),

      // FloatingActionButton theme
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: lightColorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );

    return MaterialApp(
      title: 'One Room',
      debugShowCheckedModeBanner: false,
      theme: baseTheme,
      navigatorKey: NavigationService().navigatorKey,

      // The top-level navigator uses AuthWrapper to decide initial screen based on auth state.
      home: const AuthWrapper(),

      // Named routes for convenience
      routes: {
        routeLogin: (_) => const LoginScreen(),
        routeSignup: (_) => const SignupScreen(),
        routeDashboard: (_) => const DashboardScreen(),
        routeCreateRoom: (_) => const CreateRoomScreen(),
        routeSubscription: (_) => const SubscriptionScreen(),
      },

      // onGenerateRoute handles routes that need arguments (e.g., room id + name)
      onGenerateRoute: (settings) {
        // Join room with optional roomId from deep link (/join-room or /join/{code})
        if (settings.name == routeJoinRoom) {
          final args = settings.arguments as Map<String, dynamic>?;
          final roomId = args?['roomId'] as String?;
          return MaterialPageRoute(
            builder: (_) => JoinRoomScreen(roomId: roomId),
          );
        }

        if (settings.name != null) {
          final uri = Uri.tryParse(settings.name!);
          String? deepLinkRoomId;
          if (uri != null) {
            if (uri.scheme == 'oneroom' &&
                uri.host == 'join' &&
                uri.pathSegments.isNotEmpty) {
              deepLinkRoomId = uri.pathSegments.first;
            } else if (uri.pathSegments.isNotEmpty &&
                uri.pathSegments.first == 'join' &&
                uri.pathSegments.length > 1) {
              deepLinkRoomId = uri.pathSegments[1];
            }
          }
          if (deepLinkRoomId != null && deepLinkRoomId.isNotEmpty) {
            return MaterialPageRoute(
              builder: (_) => JoinRoomScreen(roomId: deepLinkRoomId),
            );
          }
        }

        if (settings.name == routeRoomExpenses) {
          final args = settings.arguments;
          if (args is Map<String, dynamic>) {
            final roomId = args['roomId'] as String;
            final roomName = args['roomName'] as String? ?? 'Room';
            return MaterialPageRoute(
              builder: (_) =>
                  ExpensesListScreen(roomId: roomId, roomName: roomName),
            );
          }
        }

        // Handle Firebase Auth deep links (verification)
        if (settings.name != null && settings.name!.startsWith('/link')) {
          debugPrint('🔗 Handling Firebase Auth link: ${settings.name}');
          return MaterialPageRoute(
            settings:
                settings, // IMPORTANT: Pass settings so we can identify and pop this route later
            builder: (context) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    const Text('Verifying...'),
                    const SizedBox(height: 32),
                    // Fail-safe close button
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // Unknown route
        debugPrint('🚫 Page not found: ${settings.name}');
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(child: Text('Page not found: ${settings.name}')),
          ),
        );
      },
    );
  }
}

/// AuthWrapper:
/// - Shows loading while auth state initializes
/// - Shows LoginScreen when not signed in
/// - Shows DashboardScreen when signed in
///
/// Also automatically starts/stops RoomsProvider listening so you don't leak listeners.
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  String? _initializedForUid;
  String? _promptedNameForUid;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final roomsProvider = Provider.of<RoomsProvider>(context, listen: false);
    final uid = auth.firebaseUser?.uid;

    // Start listening when user signs in
    if (uid != null && _initializedForUid != uid) {
      _initializedForUid = uid;

      if (!roomsProvider.isListeningTo(uid)) {
        debugPrint('🔐 AuthWrapper: Initializing listener for $uid');

        // Use SchedulerBinding to ensure this runs after the current build phase
        SchedulerBinding.instance.addPostFrameCallback((_) {
          roomsProvider.startListening(uid);

          // Defer non-blocking startup services slightly so first dashboard frame renders immediately
          Future.delayed(const Duration(milliseconds: 300), () {
            if (!mounted) return;
            Provider.of<SubscriptionService>(context, listen: false).init(uid);
            NotificationService().saveTokenForCurrentUser();
            NotificationService().initialize();
            NavigationService().processPendingNotification();
            DeepLinkService().initialize(context);
          });
        });
      }
    } else if (uid == null && _initializedForUid != null) {
      // User signed out
      _initializedForUid = null;
      _promptedNameForUid = null;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        roomsProvider.stopListening();
      });
    }
  }

  void _maybePromptForName(BuildContext context, AuthProvider auth) {
    final uid = auth.firebaseUser?.uid;
    if (uid == null || !auth.needsDisplayName || _promptedNameForUid == uid) {
      return;
    }
    _promptedNameForUid = uid;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showDisplayNamePromptDialog(context, auth);
    });
  }

  Future<void> _showDisplayNamePromptDialog(
    BuildContext context,
    AuthProvider auth,
  ) async {
    final ctrl = TextEditingController();
    String? validationError;
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Row(
            children: [
              Icon(Icons.waving_hand_rounded, color: Color(0xFF6366F1)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'What should we call you?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your name so roommates recognize you in rooms and chats.',
                style: TextStyle(fontSize: 13.5, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 30,
                decoration: InputDecoration(
                  hintText: 'Your name',
                  counterText: '',
                  errorText: validationError,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      final randomName = AuthProvider.generateGenZName();
                      try {
                        await auth.updateDisplayName(randomName);
                      } catch (_) {}
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
              child: const Text('Skip'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = ctrl.text.trim();
                      if (name.length < 2) {
                        setDialogState(
                          () => validationError = 'Please enter at least 2 characters',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        validationError = null;
                      });
                      try {
                        await auth.updateDisplayName(name);
                      } catch (_) {}
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);

    debugPrint(
      '🔐 AuthWrapper build: isLoading=${auth.isLoading}, user=${auth.firebaseUser?.uid}',
    );

    if (auth.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (auth.firebaseUser == null) {
      return const LoginScreen();
    }

    final userProfile = auth.profile;
    if (userProfile != null && userProfile.isDeleted) {
      return AccountRecoveryScreen(
        profile: userProfile,
        authProvider: auth,
      );
    }

    // User is signed in, show dashboard (and prompt for name if phone login lacks one)
    _maybePromptForName(context, auth);
    return const DashboardScreen();
  }
}

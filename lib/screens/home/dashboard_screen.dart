import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'dart:ui' as ui;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/rooms_provider.dart';

import '../../widgets/safe_web_image.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/room_card.dart';
import '../../services/subscription_service.dart';
import '../../services/firestore_service.dart';

import '../expenses/expenses_list_screen.dart';
import '../tasks/tasks_home_screen.dart';
import '../tasks/my_tasks_dashboard.dart';
import '../profile/profile_screen.dart';
import '../profile/report_bug_screen.dart';
import '../profile/about_screen.dart';
import 'create_room_screen.dart';
import 'join_room_screen.dart';
import 'enhanced_room_settings_screen.dart';
import '../chat/chat_screen.dart';
import 'all_members_screen.dart';
import '../../widgets/premium_avatar_wrapper.dart';
import '../personal/personal_expenses_list_screen.dart';
import '../../widgets/ad_banner_widget.dart';
import '../community/community_hub_screen.dart';
import '../../services/community_service.dart';
import '../../widgets/dashboard_tutorial_overlay.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _showRoomOptions = false;
  bool _isOpeningCommunity = false;
  bool _showTutorial = false;
  int _adInsertIndex = 1;
  Future<int>? _tasksCountFuture;
  String? _tasksCountUid;

  // Coach-mark target keys for first-time user tutorial
  final GlobalKey _avatarKey = GlobalKey();
  final GlobalKey _statsKey = GlobalKey();
  final GlobalKey _navRoomsKey = GlobalKey();
  final GlobalKey _navComingSoonKey = GlobalKey();
  final GlobalKey _navWalletKey = GlobalKey();
  final GlobalKey _navCommunityKey = GlobalKey();
  final GlobalKey _navMoreKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndShowFirstTimeTutorial();
    });
  }

  Future<void> _checkAndShowFirstTimeTutorial() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool('dashboard_tutorial_seen_$uid') ?? false;
    if (!seen && mounted) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) {
        setState(() => _showTutorial = true);
      }
    }
  }

  Future<void> _dismissTutorial() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    if (mounted) {
      setState(() => _showTutorial = false);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dashboard_tutorial_seen_$uid', true);
  }

  Future<int> _getTasksCountFuture(String uid) {
    if (uid.isEmpty) return Future.value(0);
    if (_tasksCountFuture == null || _tasksCountUid != uid) {
      _tasksCountUid = uid;
      _tasksCountFuture = FirestoreService().getTotalTasksCount(uid);
    }
    return _tasksCountFuture!;
  }

  void _toggleRoomOptions() {
    setState(() {
      _showRoomOptions = !_showRoomOptions;
    });
  }

  Future<void> _showViralRateDialog() async {
    int selectedStars = 5;

    String reactionText(int stars) {
      switch (stars) {
        case 5:
          return 'Absolute Legend! Roommate MVP';
        case 4:
          return 'Awesome! Almost zero bill drama';
        case 3:
          return 'Good, but we can do better!';
        default:
          return 'Uh oh — tell us what broke so we fix it!';
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final isHappy = selectedStars >= 4;
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFF),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: const Color(0xFFE6ECF7),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    offset: const Offset(0, 12),
                    blurRadius: 28,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 140,
                    height: 92,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFF3EBFB), Color(0xFFE5F1FF)],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9),
                        width: 1.5,
                      ),
                    ),
                    child: CustomPaint(
                      painter: _RoommateCheerVectorPainter(
                        isHappy: isHappy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Saved a friendship over rent?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1A1F36),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'If One Room stopped at least one "who owes for Wi-Fi?" or "who forgot the dishes?" fight, drop us a rating on Play Store and help more roommates live drama-free!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF5E667A),
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final starNum = index + 1;
                      final active = starNum <= selectedStars;
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedStars = starNum),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            active
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: 36,
                            color: active
                                ? const Color(0xFFFFB300)
                                : const Color(0xFFD0D8EC),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FA),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      reactionText(selectedStars),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6C63FF),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(dialogCtx);
                        if (isHappy) {
                          final uri = Uri.parse(
                            'https://play.google.com/store/apps/details?id=com.oneroom.app',
                          );
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ReportBugScreen(),
                            ),
                          );
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6C63FF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: Icon(
                        isHappy
                            ? Icons.shop_rounded
                            : Icons.bug_report_outlined,
                        size: 18,
                      ),
                      label: Text(
                        isHappy
                            ? 'Rate Us on Play Store'
                            : 'Tell Us What to Fix',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF5E667A),
                    ),
                    child: const Text('Maybe Later'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showComingSoonDialog() async {
    final colorScheme = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    colorScheme.primary.withValues(alpha: 0.15),
                    colorScheme.secondary.withValues(alpha: 0.15),
                  ],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 36,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'New Feature Coming Soon!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'We are working on something exciting for this space. Stay tuned!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCommunityPool() async {
    if (_isOpeningCommunity) return;
    _isOpeningCommunity = true;
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.firebaseUser ??
          FirebaseAuth.instance.currentUser;

      if (user == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to enter the Lounge')),
          );
        }
        return;
      }

      final communityService = CommunityService();
      // Automatically add/ensure user is in global pool with their profile
      final profile = await communityService.getOrCreateProfile(
        uid: user.uid,
        displayName: authProvider.profile?.displayName ??
            user.displayName ??
            'Roomie',
        avatarUrl: authProvider.profile?.photoUrl ?? user.photoURL,
      );

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CommunityHubScreen(userProfile: profile),
        ),
      );
    } catch (e) {
      debugPrint('Error in _openCommunityPool: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening Lounge: $e')),
        );
      }
    } finally {
      _isOpeningCommunity = false;
    }
  }

  Future<void> _showMoreOptionsSheet() async {
    final colorScheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colorScheme.primary.withValues(alpha: 0.14),
                        colorScheme.secondary.withValues(alpha: 0.10),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, color: colorScheme.primary),
                      const SizedBox(width: 10),
                      const Text(
                        'More Options',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildMoreOptionTile(
                  icon: Icons.star_rate_rounded,
                  title: 'Love One Room? Rate Us!',
                  subtitle: 'Drop 5 stars & help roommates find us',
                  onTap: () {
                    Navigator.pop(ctx);
                    _showViralRateDialog();
                  },
                ),
                _buildMoreOptionTile(
                  icon: Icons.bug_report_rounded,
                  title: 'Report a Bug',
                  subtitle: 'Tell us what went wrong',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ReportBugScreen(),
                      ),
                    );
                  },
                ),
                _buildMoreOptionTile(
                  icon: Icons.code_rounded,
                  title: 'Developer',
                  subtitle: 'App and developer details',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AboutScreen()),
                    );
                  },
                ),
                _buildMoreOptionTile(
                  icon: Icons.person_rounded,
                  title: 'Profile',
                  subtitle: 'Manage your account',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProfileScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMoreOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = Provider.of<RoomsProvider>(context);
    final authProvider = Provider.of<AuthProvider>(context);
    final isPremium = Provider.of<SubscriptionService>(context).isPremium;
    final user = authProvider.firebaseUser;
    final profile = authProvider.profile;

    return Stack(
      children: [
        Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity < -350 && !_showRoomOptions) {
                _openCommunityPool();
              }
            },
            child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
                  Theme.of(
                    context,
                  ).colorScheme.secondary.withValues(alpha: 0.05),
                ],
              ),
            ),
            child: SafeArea(
              bottom: false, // Allow content to extend behind navbar
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Modern Header
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      MediaQuery.sizeOf(context).width < 380 ? 16.0 : 20.0,
                      MediaQuery.sizeOf(context).width < 380 ? 14.0 : 18.0,
                      MediaQuery.sizeOf(context).width < 380 ? 16.0 : 20.0,
                      8.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getGreeting(),
                                    style: TextStyle(
                                      fontSize:
                                          MediaQuery.sizeOf(context).width < 380
                                          ? 14
                                          : 16,
                                      color: Colors.grey[600],
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Builder(
                                    builder: (context) {
                                      final displayName =
                                          profile?.displayName ??
                                          user?.displayName ??
                                          'Roommate';
                                      final isSmall =
                                          MediaQuery.sizeOf(context).width <
                                          380;
                                      return Text(
                                        displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: isSmall ? 23 : 28,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            PopupMenuButton<String>(
                              offset: const Offset(0, 58),
                              color: Colors.white,
                              surfaceTintColor: Colors.transparent,
                              elevation: 10,
                              shadowColor: Colors.black.withValues(alpha: 0.14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.12),
                                ),
                              ),
                              onSelected: (value) async {
                                if (value == 'logout') {
                                  try {
                                    await authProvider.signOut();
                                    if (!context.mounted) return;
                                    Navigator.of(
                                      context,
                                    ).popUntil((route) => route.isFirst);
                                  } catch (e) {
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Logout failed: $e'),
                                      ),
                                    );
                                  }
                                } else if (value == 'profile') {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ProfileScreen(),
                                    ),
                                  );
                                } else if (value == 'premium') {
                                  Navigator.pushNamed(context, '/subscription');
                                }
                              },
                              itemBuilder: (context) {
                                final isPremium =
                                    Provider.of<SubscriptionService>(
                                      context,
                                      listen: false,
                                    ).isPremium;
                                final colorScheme = Theme.of(
                                  context,
                                ).colorScheme;
                                final displayName =
                                    profile?.displayName ??
                                    user?.displayName ??
                                    'Roommate';
                                final email =
                                    profile?.email ?? user?.email ?? '';

                                return [
                                  PopupMenuItem<String>(
                                    enabled: false,
                                    height: 54,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                        if (email.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            email,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const PopupMenuDivider(height: 1),
                                  PopupMenuItem<String>(
                                    value: 'profile',
                                    height: 50,
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: colorScheme.primary
                                                .withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.person_rounded,
                                            size: 18,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        const Expanded(
                                          child: Text(
                                            'Profile',
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: Colors.grey[400],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!isPremium)
                                    PopupMenuItem<String>(
                                      value: 'premium',
                                      height: 50,
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: Colors.orange.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: const Icon(
                                              Icons.workspace_premium_rounded,
                                              size: 18,
                                              color: Colors.orange,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          const Text(
                                            'Go Premium',
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              color: Colors.orange,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  PopupMenuItem<String>(
                                    value: 'logout',
                                    height: 50,
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withValues(
                                              alpha: 0.1,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.logout_rounded,
                                            size: 18,
                                            color: Colors.red,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        const Text(
                                          'Sign Out',
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.red,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ];
                              },
                              child: PremiumAvatarWrapper(
                                key: _avatarKey,
                                isPremium: isPremium,
                                size: 28,
                                child: Container(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.3),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Builder(
                                    builder: (context) {
                                      final fallbackInitials = _getInitials(
                                        profile?.displayName ??
                                            user?.displayName ??
                                            'R',
                                      );

                                      final avatarUrl =
                                          (profile?.photoUrl?.isNotEmpty == true)
                                              ? profile!.photoUrl!
                                              : user?.photoURL;

                                      return CircleAvatar(
                                        radius: 28,
                                        backgroundColor: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        child: (avatarUrl != null &&
                                                avatarUrl.isNotEmpty)
                                            ? ClipOval(
                                                child: SafeWebImage(
                                                  avatarUrl,
                                                  fit: BoxFit.cover,
                                                  width: 56,
                                                  height: 56,
                                                  errorBuilder:
                                                      (
                                                        context,
                                                        error,
                                                        stackTrace,
                                                      ) {
                                                        return Center(
                                                          child: Text(
                                                            fallbackInitials,
                                                            style:
                                                                const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize: 20,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                ),
                                                          ),
                                                        );
                                                      },
                                                ),
                                              )
                                            : Center(
                                                child: Text(
                                                  fallbackInitials,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        // Stats Row
                        KeyedSubtree(
                          key: _statsKey,
                          child: _buildStatsRow(context, roomsProvider),
                        ),
                      ],
                    ),
                  ),

                  // Content
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        final uid = Provider.of<AuthProvider>(
                          context,
                          listen: false,
                        ).firebaseUser?.uid;
                        if (uid != null && uid.isNotEmpty) {
                          setState(() {
                            _tasksCountFuture =
                                FirestoreService().getTotalTasksCount(uid);
                          });
                        }
                        await roomsProvider.refresh();
                      },
                      child: roomsProvider.isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : roomsProvider.error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      size: 48,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'Failed to load rooms',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      roomsProvider.error!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.grey[600]),
                                    ),
                                    const SizedBox(height: 24),
                                    FilledButton.icon(
                                      onPressed: () => roomsProvider.refresh(),
                                      icon: const Icon(Icons.refresh_rounded),
                                      label: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : roomsProvider.rooms.isEmpty
                          ? _buildEmptyState(context)
                          : _buildRoomsList(context, roomsProvider),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
          extendBody: true, // Allows body to scroll behind the navbar
          floatingActionButton: null,
          bottomNavigationBar: Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            height: 75,
            decoration: BoxDecoration(
              color: Colors.transparent, // Background handled by child Display
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: Container(
                color: Theme.of(
                  context,
                ).colorScheme.surface.withValues(alpha: 0.94),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // 1. Join/Create Room
                      KeyedSubtree(
                        key: _navRoomsKey,
                        child: _buildNavItem(
                          context,
                          icon: Icons.add_home_work_rounded,
                          tooltip: 'Rooms',
                          onTap: _toggleRoomOptions,
                        ),
                      ),

                      // 2. Coming Soon
                      KeyedSubtree(
                        key: _navComingSoonKey,
                        child: _buildNavItem(
                          context,
                          icon: Icons.auto_awesome_rounded,
                          tooltip: 'Coming Soon',
                          onTap: _showComingSoonDialog,
                        ),
                      ),

                      // 3. Center: Personal Expenses (Prominent)
                      GestureDetector(
                        key: _navWalletKey,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PersonalExpensesListScreen(),
                            ),
                          );
                        },
                        child: Container(
                          width: 55,
                          height: 55,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.4),
                                blurRadius: 15,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.account_balance_wallet_rounded,
                            color: Theme.of(context).colorScheme.onPrimary,
                            size: 28,
                          ),
                        ),
                      ),

                      // 4. One Community
                      KeyedSubtree(
                        key: _navCommunityKey,
                        child: _buildNavItem(
                          context,
                          icon: Icons.groups_rounded,
                          tooltip: 'One Community',
                          badgeText: 'NEW',
                          onTap: _openCommunityPool,
                        ),
                      ),

                      // 5. More
                      KeyedSubtree(
                        key: _navMoreKey,
                        child: _buildNavItem(
                          context,
                          icon: Icons.grid_view_rounded,
                          tooltip: 'More',
                          onTap: _showMoreOptionsSheet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Blur Overlay Background (Excluding Navbar with ClipPath)
        if (_showRoomOptions)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 0,
            child: GestureDetector(
              onTap: () => setState(() => _showRoomOptions = false),
              child: ClipPath(
                clipper: _NavbarExclusionClipper(),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(color: Colors.black.withValues(alpha: 0.2)),
                ),
              ),
            ),
          ),
        // Transparent Tap Zone for Navbar Area (No Blur)
        if (_showRoomOptions)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 160,
            child: GestureDetector(
              onTap: () => setState(() => _showRoomOptions = false),
              child: Container(color: Colors.transparent),
            ),
          ),

        // Circular Icon Dropdown Menu (No Background Card)
        if (_showRoomOptions)
          Positioned(
            left: MediaQuery.of(context).size.width * 0.08,
            bottom: MediaQuery.of(context).size.height * 0.13,
            child: AnimatedOpacity(
              opacity: _showRoomOptions ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 300),
              child: AnimatedSlide(
                offset: _showRoomOptions ? Offset.zero : const Offset(0, 0.3),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Join Room
                    GestureDetector(
                      onTap: () {
                        setState(() => _showRoomOptions = false);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const JoinRoomScreen(),
                          ),
                        );
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.3),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.group_add_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Join Room',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Join an existing room',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                      fontSize: 11,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Create Room
                    GestureDetector(
                      onTap: () {
                        setState(() => _showRoomOptions = false);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CreateRoomScreen(),
                          ),
                        );
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.3),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Create Room',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Start a new room',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                      fontSize: 11,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_showTutorial)
          Positioned.fill(
            child: DashboardTutorialOverlay(
              onComplete: _dismissTutorial,
              onSkip: _dismissTutorial,
              steps: [
                DashboardTutorialStep(
                  targetKey: _avatarKey,
                  icon: Icons.person_outline_rounded,
                  title: 'Profile & Account',
                  description:
                      'Tap your avatar anytime to edit your profile, manage notification alerts, view Premium access, or sign out.',
                  borderRadius: 32,
                ),
                DashboardTutorialStep(
                  targetKey: _statsKey,
                  icon: Icons.analytics_outlined,
                  title: 'Your Live Overview',
                  description:
                      'See your total Rooms, Members across rooms, and assigned Tasks at a glance. Tap any counter to open it.',
                  borderRadius: 22,
                ),
                DashboardTutorialStep(
                  targetKey: _navRoomsKey,
                  icon: Icons.add_home_work_rounded,
                  title: 'Create or Join Rooms',
                  description:
                      'Tap here to create a new room for your roommates or join an existing room using a code or QR.',
                  borderRadius: 18,
                ),
                DashboardTutorialStep(
                  targetKey: _navComingSoonKey,
                  icon: Icons.auto_awesome_rounded,
                  title: 'Upcoming Features',
                  description:
                      'Check here for upcoming One Room tools and new features coming soon.',
                  borderRadius: 18,
                ),
                DashboardTutorialStep(
                  targetKey: _navWalletKey,
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Personal Wallet',
                  description:
                      'Track your private daily expenses, Udhaar (lend/borrow), Fixed Bills, and sync your room share automatically.',
                  borderRadius: 32,
                ),
                DashboardTutorialStep(
                  targetKey: _navCommunityKey,
                  icon: Icons.groups_rounded,
                  title: 'One Community (NEW)',
                  description:
                      'Join the public Lounge chat, buy or sell items in the Flea Market, and message friends 1-on-1.',
                  borderRadius: 18,
                ),
                DashboardTutorialStep(
                  targetKey: _navMoreKey,
                  icon: Icons.grid_view_rounded,
                  title: 'More Options',
                  description:
                      'Quickly open Profile, Help & Support, Report a Bug, User Guide, and About One Room.',
                  borderRadius: 18,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildNavItem(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
    String? badgeText,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconWidget = Icon(
      icon,
      color: colorScheme.onSurfaceVariant,
      size: 26,
    );

    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: badgeText == null
          ? iconWidget
          : Stack(
              clipBehavior: Clip.none,
              children: [
                iconWidget,
                Positioned(
                  top: -6,
                  right: -12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [colorScheme.primary, colorScheme.secondary],
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStatsRow(BuildContext context, RoomsProvider roomsProvider) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.firebaseUser;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary,
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            context,
            Icons.home_rounded,
            '${roomsProvider.rooms.length}',
            'Rooms',
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AllMembersScreen()),
              );
            },
            child: _buildStatItem(
              context,
              Icons.people_rounded,
              _getTotalMembers(roomsProvider).toString(),
              'Members',
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          FutureBuilder<int>(
            future: _getTasksCountFuture(user?.uid ?? ''),
            builder: (context, snapshot) {
              final taskCount = snapshot.data ?? 0;
              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MyTasksDashboard()),
                  );
                },
                child: _buildStatItem(
                  context,
                  Icons.task_alt_rounded,
                  '$taskCount',
                  'Tasks',
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context,
    IconData icon,
    String value,
    String label,
  ) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 28),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset + 100),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: SizedBox(
                width: constraints.maxWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
          // Welcome Hero
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colorScheme.primary.withValues(alpha: 0.14),
                  colorScheme.secondary.withValues(alpha: 0.14),
                ],
              ),
              shape: BoxShape.circle,
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.18),
                width: 1.5,
              ),
            ),
            child: Icon(
              Icons.home_work_rounded,
              size: 40,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Welcome to One Room!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.3,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Create a space for your roommates or\njoin an existing room with a code.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),

          // Compact feature highlights
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _buildFeatureChip(
                context,
                Icons.receipt_long_rounded,
                'Split Expenses',
              ),
              _buildFeatureChip(
                context,
                Icons.task_alt_rounded,
                'Shared Tasks',
              ),
              _buildFeatureChip(
                context,
                Icons.sync_rounded,
                'Real-time Sync',
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Primary Action: Create New Room
          _buildActionCard(
            context,
            icon: Icons.add_circle_rounded,
            color: colorScheme.primary,
            title: 'Create New Room',
            subtitle: 'Start fresh & get a shareable room code',
            isPrimary: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateRoomScreen()),
              );
            },
          ),
          const SizedBox(height: 12),

          // Secondary Action: Join Existing Room
          _buildActionCard(
            context,
            icon: Icons.group_add_rounded,
            color: colorScheme.secondary,
            title: 'Join Existing Room',
            subtitle: 'Enter a room code to sync with roommates',
            isPrimary: false,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
              );
            },
          ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeatureChip(BuildContext context, IconData icon, String label) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool isPrimary,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: isPrimary ? null : Colors.white,
            gradient: isPrimary
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, color.withValues(alpha: 0.85)],
                  )
                : null,
            borderRadius: BorderRadius.circular(20),
            border: isPrimary
                ? null
                : Border.all(color: color.withValues(alpha: 0.28), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: isPrimary ? 0.25 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isPrimary
                      ? Colors.white.withValues(alpha: 0.2)
                      : color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 26,
                  color: isPrimary ? Colors.white : color,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isPrimary ? Colors.white : color,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isPrimary
                            ? Colors.white.withValues(alpha: 0.88)
                            : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isPrimary
                      ? Colors.white.withValues(alpha: 0.2)
                      : color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: isPrimary ? Colors.white : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoomsList(BuildContext context, RoomsProvider roomsProvider) {
    final rooms = roomsProvider.rooms;

    // Ensure _adInsertIndex is valid
    if (_adInsertIndex > rooms.length) {
      _adInsertIndex = rooms.length;
    }

    // Total items = rooms (+ 1 ad card on mobile)
    final showAdCard = !kIsWeb && rooms.isNotEmpty;
    final totalItems = showAdCard ? rooms.length + 1 : rooms.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'My Rooms',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                onPressed: _toggleRoomOptions,
                style: TextButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
                icon: const Icon(Icons.add_home_work_rounded, size: 18),
                label: const Text('Add / Join Room'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 180),
            itemCount: totalItems,
            onReorderItem: (oldIndex, newIndex) {
              setState(() {
                if (oldIndex == _adInsertIndex) {
                  // Moving the ad
                  _adInsertIndex = newIndex;
                } else {
                  // Moving a room
                  final roomOldIndex = oldIndex < _adInsertIndex
                      ? oldIndex
                      : oldIndex - 1;
                  final roomNewIndex = newIndex <= _adInsertIndex
                      ? newIndex
                      : newIndex - 1;

                  roomsProvider.reorderRooms(roomOldIndex, roomNewIndex);

                  // Update adInsertIndex if a room moved past it
                  if (oldIndex < _adInsertIndex && newIndex >= _adInsertIndex) {
                    _adInsertIndex--;
                  } else if (oldIndex > _adInsertIndex &&
                      newIndex <= _adInsertIndex) {
                    _adInsertIndex++;
                  }
                }
              });
            },
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (BuildContext context, Widget? childWidget) {
                  return Material(
                    elevation: 8.0,
                    borderRadius: BorderRadius.circular(20),
                    color: Colors.transparent,
                    child: childWidget,
                  );
                },
                child: child,
              );
            },
            itemBuilder: (context, virtualIndex) {
              // Insert ad card at _adInsertIndex on mobile
              if (showAdCard && virtualIndex == _adInsertIndex) {
                return Container(
                  key: const ValueKey('ad_card_widget'),
                  margin: const EdgeInsets.only(
                    bottom: 12,
                    left: 16,
                    right: 16,
                  ),
                  child: const AdCardWidget(),
                );
              }

              // Map virtual index back to real room index
              final roomIndex =
                  (showAdCard && virtualIndex > _adInsertIndex)
                      ? virtualIndex - 1
                      : virtualIndex;

              if (roomIndex >= rooms.length) return const SizedBox.shrink();
              final room = rooms[roomIndex];

              return Container(
                key: ValueKey(room.id),
                margin: const EdgeInsets.only(bottom: 12, left: 16, right: 16),
                child: RoomCard(
                  room: room,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpensesListScreen(
                          roomId: room.id,
                          roomName: room.name,
                        ),
                      ),
                    );
                  },
                  onTasksTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TasksHomeScreen(
                          roomId: room.id,
                          roomName: room.name,
                        ),
                      ),
                    );
                  },
                  onChatTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ChatScreen(roomId: room.id, roomName: room.name),
                      ),
                    );
                  },
                  onMorePressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EnhancedRoomSettingsScreen(room: room),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'R';
    if (parts.length == 1) {
      return parts[0].isNotEmpty ? parts[0][0].toUpperCase() : 'R';
    }
    final first = parts[0].isNotEmpty ? parts[0][0] : '';
    final second = parts.length > 1 && parts[1].isNotEmpty ? parts[1][0] : '';
    if (first.isEmpty) return 'R';
    return (first + second).toUpperCase();
  }

  int _getTotalMembers(RoomsProvider roomsProvider) {
    final uniqueMembers = <String>{};
    for (var room in roomsProvider.rooms) {
      uniqueMembers.addAll(room.members);
    }
    return uniqueMembers.length;
  }
}

// Custom Clipper to exclude rounded navbar from blur
class _RoommateCheerVectorPainter extends CustomPainter {
  final bool isHappy;

  const _RoommateCheerVectorPainter({required this.isHappy});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Soft pastel backdrop circle
    final bgCircle = Paint()
      ..color = const Color(0xFF6C63FF).withValues(alpha: 0.12);
    canvas.drawCircle(Offset(cx, cy + 4), 34, bgCircle);

    // Draw two cute stylized roommate characters side-by-side
    _drawCharacter(
      canvas,
      center: Offset(cx - 22, cy + 6),
      shirtColor: const Color(0xFF6C63FF),
      skinColor: const Color(0xFFFFD8BE),
      hairColor: const Color(0xFF2D3250),
      isHappy: isHappy,
      tiltLeft: true,
    );
    _drawCharacter(
      canvas,
      center: Offset(cx + 22, cy + 6),
      shirtColor: const Color(0xFF8E7CFF),
      skinColor: const Color(0xFFF5C7A9),
      hairColor: const Color(0xFF424769),
      isHappy: isHappy,
      tiltLeft: false,
    );

    // Floating heart/star badge between them when happy
    if (isHappy) {
      final starPaint = Paint()..color = const Color(0xFFFFB300);
      canvas.drawCircle(Offset(cx, cy - 24), 4.5, starPaint);
      canvas.drawCircle(
        Offset(cx - 44, cy - 18),
        3,
        Paint()..color = const Color(0xFF6C63FF).withValues(alpha: 0.45),
      );
      canvas.drawCircle(
        Offset(cx + 44, cy - 16),
        3.5,
        Paint()..color = const Color(0xFFFF8FAB).withValues(alpha: 0.65),
      );
    }
  }

  void _drawCharacter(
    Canvas canvas, {
    required Offset center,
    required Color shirtColor,
    required Color skinColor,
    required Color hairColor,
    required bool isHappy,
    required bool tiltLeft,
  }) {
    // Shoulders / body
    final bodyPaint = Paint()..color = shirtColor;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 22),
        width: 30,
        height: 22,
      ),
      const Radius.circular(11),
    );
    canvas.drawRRect(bodyRect, bodyPaint);

    // Raised cheering arm when happy
    if (isHappy) {
      final armPaint = Paint()
        ..color = shirtColor
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      final armEndX = tiltLeft ? center.dx + 16 : center.dx - 16;
      canvas.drawLine(
        Offset(center.dx + (tiltLeft ? 10 : -10), center.dy + 16),
        Offset(armEndX, center.dy - 2),
        armPaint,
      );
      canvas.drawCircle(
        Offset(armEndX, center.dy - 3),
        3.2,
        Paint()..color = skinColor,
      );
    }

    // Hair / cap back
    final hairPaint = Paint()..color = hairColor;
    canvas.drawCircle(Offset(center.dx, center.dy - 4), 14.5, hairPaint);

    // Head
    final skinPaint = Paint()..color = skinColor;
    canvas.drawCircle(Offset(center.dx, center.dy), 12.5, skinPaint);

    // Bangs / hair top
    final hairArc = Path()
      ..addArc(
        Rect.fromCircle(center: Offset(center.dx, center.dy - 1), radius: 13),
        3.2,
        2.9,
      );
    canvas.drawPath(hairArc, hairPaint);

    // Eyes
    final eyePaint = Paint()..color = const Color(0xFF1A1F36);
    canvas.drawCircle(Offset(center.dx - 4, center.dy - 1), 1.5, eyePaint);
    canvas.drawCircle(Offset(center.dx + 4, center.dy - 1), 1.5, eyePaint);

    // Smile or worried mouth
    final mouthPaint = Paint()
      ..color = const Color(0xFF1A1F36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    if (isHappy) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(center.dx, center.dy + 3.5),
          width: 8,
          height: 5,
        ),
        0.1,
        2.9,
        false,
        mouthPaint,
      );
    } else {
      canvas.drawLine(
        Offset(center.dx - 3.5, center.dy + 5),
        Offset(center.dx + 3.5, center.dy + 5),
        mouthPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoommateCheerVectorPainter oldDelegate) {
    return oldDelegate.isHappy != isHappy;
  }
}

class _NavbarExclusionClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();

    // Add the entire screen to the path
    path.addRect(Rect.fromLTRB(0, 0, size.width, size.height));

    // Cut out the rounded navbar shape at the bottom
    // Navbar: margin 20px from sides and bottom, height 75px, radius 30px
    final navbarRect = RRect.fromLTRBR(
      20, // left margin
      size.height - 95, // top (height - navbar height - bottom margin)
      size.width - 20, // right margin
      size.height - 20, // bottom margin
      const Radius.circular(30), // border radius
    );

    path.addRRect(navbarRect);
    path.fillType = PathFillType.evenOdd; // This creates a cutout

    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

// lib/screens/community/community_hub_screen.dart
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../../widgets/safe_web_image.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

import '../../models/community_profile.dart';
import '../../widgets/empty_state_illustration.dart';
import '../../models/community_message.dart';
import '../../models/market_item.dart';
import '../../models/friend_request.dart';
import '../../models/direct_chat_thread.dart';
import '../../models/community_role.dart';
import '../../models/community_block.dart';
import '../../models/mod_application.dart';
import '../../services/community_service.dart';
import '../../providers/auth_provider.dart';
import 'post_market_item_sheet.dart';
import 'direct_chat_screen.dart';
import 'market_item_detail_screen.dart';
import '../../widgets/dashboard_tutorial_overlay.dart';

class CommunityHubScreen extends StatefulWidget {
  final CommunityProfile userProfile;
  final int initialTabIndex;

  const CommunityHubScreen({
    super.key,
    required this.userProfile,
    this.initialTabIndex = 0,
  });

  @override
  State<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends State<CommunityHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _communityService = CommunityService();

  // Active Profile State (supports dynamic avatar & locked gender updates)
  late CommunityProfile _currentProfile;

  // Dark Mode Toggle State (Default is LIGHT mode as requested)
  bool _isDarkMode = false;

  // Public Chat Controller
  final _poolMsgController = TextEditingController();
  final _poolScrollController = ScrollController();
  bool _isSendingPoolMsg = false;

  // Swipe to Reply, Delete & WhatsApp-style Selection State
  CommunityMessage? _replyingTo;
  Set<String> _deletedForMeMessageIds = {};
  Map<String, String> _hiddenUsers = {};
  final Set<String> _selectedMessageIds = {};
  List<CommunityMessage> _latestPublicMessages = [];
  bool get _isSelectionMode => _selectedMessageIds.isNotEmpty;

  // Live Role, Block & Appeal State
  StreamSubscription<CommunityBlock?>? _blockSub;
  StreamSubscription<CommunityProfile?>? _profileSub;
  StreamSubscription<ModApplication?>? _myModAppSub;
  StreamSubscription<Map<String, String>>? _staffRolesSub;
  CommunityBlock? _activeBlock;
  ModApplication? _myModApplication;
  Map<String, String> _liveStaffRoles = {};
  bool _staffRolesLoaded = false;
  final Map<String, String?> _liveAvatars = {};
  final Set<String> _avatarFetchAttempted = {};

  String? _resolveLiveAvatar(
    String uid, {
    String? fallback,
    bool isGhost = false,
  }) {
    if (isGhost || uid.isEmpty) return fallback;
    if (_liveAvatars.containsKey(uid)) {
      final live = _liveAvatars[uid];
      if (live != null && live.isNotEmpty) return live;
      return fallback;
    }
    if (!_avatarFetchAttempted.contains(uid)) {
      _avatarFetchAttempted.add(uid);
      unawaited(() async {
        try {
          String? liveUrl;
          final commSnap = await FirebaseFirestore.instance
              .collection('community_profiles')
              .doc(uid)
              .get();
          if (commSnap.exists) {
            liveUrl = commSnap.data()?['avatarUrl'] as String?;
          }
          if (liveUrl == null || liveUrl.isEmpty) {
            final userSnap = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get();
            if (userSnap.exists) {
              liveUrl = (userSnap.data()?['photoUrl'] ??
                  userSnap.data()?['photoURL']) as String?;
            }
          }
          if (mounted) {
            setState(() {
              _liveAvatars[uid] = liveUrl;
            });
          }
        } catch (_) {
          // Keep fallback on error
        }
      }());
    }
    return fallback;
  }

  String _resolveLiveRole(String uid, {String fallback = 'user'}) {
    if (fallback.toLowerCase().trim() == 'creator') return 'creator';
    if (!_staffRolesLoaded) return fallback;
    return _liveStaffRoles[uid] ?? 'user';
  }

  CommunityRole get _currentUserRole {
    final email = FirebaseAuth.instance.currentUser?.email;
    return parseCommunityRole(_currentProfile.role, email: email);
  }

  // Flea Market Search & Filters
  String _selectedCategory = 'All';
  String _selectedCondition = 'All';
  String _selectedSort = 'Newest';
  bool _onlyAvailable = false;
  bool _onlyMyListings = false;
  bool _userHasPostedMarketItem = false;
  final Set<String> _deliveredChatSignatures = {};

  // First-time Community coach-mark tutorial
  bool _showCommunityTutorial = false;
  final GlobalKey _communityThemeKey = GlobalKey();
  final GlobalKey _communityProfileKey = GlobalKey();
  final GlobalKey _communityTabChatKey = GlobalKey();
  final GlobalKey _communityTabMarketKey = GlobalKey();
  final GlobalKey _communityTabFriendsKey = GlobalKey();
  final GlobalKey _communityInputKey = GlobalKey();
  final TextEditingController _marketSearchController = TextEditingController();
  String _marketSearchQuery = '';
  Set<String> _favoriteMarketIds = {};
  String? _userCityHint;
  String? _userPinHint;
  bool _isDetectingNearest = false;

  final List<String> _categories = [
    'All',
    'Saved',
    'Furniture',
    'Appliances',
    'Kitchen',
    'Electronics',
    'Bedding',
    'Other',
  ];

  static const List<String> _marketConditions = [
    'All',
    'Like New',
    'Gently Used',
    'Fair',
    'Worst',
  ];

  static const List<String> _marketSortOptions = [
    'Newest',
    'Price: Low to High',
    'Price: High to Low',
    'Nearest to Me',
  ];

  // Preset 3D / Lounge Avatars for quick selection
  static const List<String> _presetAvatars = [
    'https://api.dicebear.com/7.x/bottts/png?seed=Rocket',
    'https://api.dicebear.com/7.x/bottts/png?seed=Vibes',
    'https://api.dicebear.com/7.x/bottts/png?seed=RoomieSpark',
    'https://api.dicebear.com/7.x/bottts/png?seed=CyberFox',
    'https://api.dicebear.com/7.x/adventurer/png?seed=Felix',
    'https://api.dicebear.com/7.x/adventurer/png?seed=Aneka',
    'https://api.dicebear.com/7.x/adventurer/png?seed=Milo',
    'https://api.dicebear.com/7.x/adventurer/png?seed=Zoe',
    'https://api.dicebear.com/7.x/micah/png?seed=Leo',
    'https://api.dicebear.com/7.x/micah/png?seed=Luna',
    'https://api.dicebear.com/7.x/micah/png?seed=Oliver',
    'https://api.dicebear.com/7.x/micah/png?seed=Ruby',
  ];

  static const _securityChannel =
      MethodChannel('com.oneroom.app/screen_security');
  int _lastSeenPoolChatMs = 0;

  Future<void> _loadLastSeenPoolChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'community_pool_last_seen_${_currentProfile.uid}';
      final saved = prefs.getInt(key);
      if (saved != null) {
        if (mounted) setState(() => _lastSeenPoolChatMs = saved);
      } else {
        await _markPoolChatSeen();
      }
    } catch (_) {}
  }

  Future<void> _markPoolChatSeen() async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (mounted) {
      setState(() => _lastSeenPoolChatMs = nowMs);
    } else {
      _lastSeenPoolChatMs = nowMs;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        'community_pool_last_seen_${_currentProfile.uid}',
        nowMs,
      );
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    // Enforce screenshot and screen recording protection in Lounge
    _securityChannel.invokeMethod('enableSecureMode').catchError((e) {
      debugPrint('Screen security error: $e');
    });

    _currentProfile = widget.userProfile;
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _tabController.addListener(() {
      if (_tabController.index == 0) {
        _markPoolChatSeen();
      }
      if (_tabController.index != 0 && _selectedMessageIds.isNotEmpty) {
        setState(() => _selectedMessageIds.clear());
      }
    });

    _loadLastSeenPoolChat();
    if (_tabController.index == 0) {
      _markPoolChatSeen();
    }

    // Load persistent theme preference (Light by default)
    _loadThemePreference();

    // Load deleted-for-me messages, hidden users, and market favorites
    _loadDeletedMessages();
    _loadHiddenUsers();
    _loadMarketFavorites();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndShowCommunityTutorial();
    });

    // Listen to real-time profile updates (role changes, moderation status)
    _profileSub = _communityService
        .streamProfile(_currentProfile.uid)
        .listen((updatedProfile) {
      if (updatedProfile != null && mounted) {
        setState(() => _currentProfile = updatedProfile);
      }
    });

    // Listen to real-time chat blocks & appeals
    _blockSub = _communityService
        .streamActiveBlockForUser(_currentProfile.uid)
        .listen((block) {
      if (mounted) {
        setState(() => _activeBlock = block);
      }
    });

    // Listen to real-time user moderator application status
    _myModAppSub = _communityService
        .streamUserModApplication(_currentProfile.uid)
        .listen((app) {
      if (mounted) {
        setState(() => _myModApplication = app);
      }
    });

    // Listen to live staff roles so all messages show each sender's current role
    _staffRolesSub = _communityService.streamStaffRoles().listen((roles) {
      if (mounted) {
        setState(() {
          _liveStaffRoles = roles;
          _staffRolesLoaded = true;
        });
      }
    });

    // Check if new user needs to select gender (mandatory one-time selection)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_currentProfile.gender.toLowerCase() == 'unspecified' ||
          _currentProfile.gender.trim().isEmpty) {
        _showMandatoryGenderDialog();
      }
      _communityService.syncAcceptedConnections(_currentProfile);
    });
  }

  @override
  void dispose() {
    // Release screenshot & screen recording protection upon exiting Lounge
    _securityChannel.invokeMethod('disableSecureMode').catchError((_) {});
    _blockSub?.cancel();
    _profileSub?.cancel();
    _myModAppSub?.cancel();
    _staffRolesSub?.cancel();
    _tabController.dispose();
    _poolMsgController.dispose();
    _poolScrollController.dispose();
    _marketSearchController.dispose();
    super.dispose();
  }

  // ==========================================
  // PERSISTENT THEME PREFERENCE
  // ==========================================
  Future<void> _loadThemePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDark = prefs.getBool('roomie_lounge_dark_mode');
      if (savedDark != null && mounted) {
        setState(() {
          _isDarkMode = savedDark;
        });
      }
    } catch (e) {
      debugPrint('Error loading theme preference: $e');
    }
  }

  Future<void> _toggleTheme() async {
    final newMode = !_isDarkMode;
    setState(() => _isDarkMode = newMode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('roomie_lounge_dark_mode', newMode);
    } catch (e) {
      debugPrint('Error saving theme preference: $e');
    }
  }

  // ==========================================
  // CLAYMORPHISM & CLEAN THEME PALETTE HELPERS
  // Pitch Black Neutral Dark Mode (No Blue Tint)
  // ==========================================
  Color get _bgColor =>
      _isDarkMode ? const Color(0xFF000000) : const Color(0xFFF8FAFC);

  Color get _surfaceColor =>
      _isDarkMode ? const Color(0xFF101010) : const Color(0xFFFFFFFF);

  Color get _surfaceVariant =>
      _isDarkMode ? const Color(0xFF181818) : const Color(0xFFF1F5F9);

  Color get _borderColor =>
      _isDarkMode ? const Color(0xFF262626) : const Color(0xFFE2E8F0);

  Color get _shadowDark => _isDarkMode
      ? const Color(0xCC000000)
      : const Color(0x18475569);

  Color get _shadowLight => _isDarkMode
      ? const Color(0x0CFFFFFF)
      : const Color(0xFFFFFFFF);

  Color get _textPrimary =>
      _isDarkMode ? const Color(0xFFFFFFFF) : const Color(0xFF0F172A);

  Color get _textSecondary =>
      _isDarkMode ? const Color(0xFF9E9E9E) : const Color(0xFF64748B);

  Color get _accentColor =>
      _isDarkMode ? const Color(0xFF6366F1) : const Color(0xFF4F46E5);

  String _getGenderBadge(String gender) {
    switch (gender.toLowerCase()) {
      case 'male':
        return '♂️';
      case 'female':
        return '♀️';
      default:
        return '👤';
    }
  }

  // ==========================================
  // CLAY CONTAINER BUILDER
  // ==========================================
  Widget _buildClayContainer({
    required Widget child,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
    double borderRadius = 20,
    Color? color,
    Border? border,
    VoidCallback? onTap,
    double depth = 4,
  }) {
    final effectiveColor = color ?? _surfaceColor;
    final content = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: effectiveColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: border ?? Border.all(color: _borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _shadowDark,
            offset: Offset(depth, depth),
            blurRadius: depth * 2.2,
            spreadRadius: 0.2,
          ),
          BoxShadow(
            color: _shadowLight,
            offset: Offset(-depth * 0.7, -depth * 0.7),
            blurRadius: depth * 1.8,
            spreadRadius: 0.2,
          ),
        ],
      ),
      child: child,
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      );
    }
    return content;
  }

  // ==========================================
  // MANDATORY GENDER SELECTION (FIRST TIME)
  // ==========================================
  void _showMandatoryGenderDialog() {
    String? selectedGender;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          void exitToHome() {
            Navigator.pop(ctx);
            if (mounted) {
              Navigator.pop(this.context);
            }
          }

          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) exitToHome();
            },
            child: Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: _borderColor.withValues(alpha: 0.6),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      offset: const Offset(0, 14),
                      blurRadius: 32,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Minimal Header
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _accentColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.groups_rounded,
                        color: _accentColor,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Join One Community',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select your gender to continue',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: _textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Modern Gender Cards
                    Row(
                      children: [
                        Expanded(
                          child: _buildGenderChoiceCard(
                            label: 'Male',
                            icon: Icons.male_rounded,
                            accent: const Color(0xFF3B82F6),
                            isSelected: selectedGender == 'male',
                            onTap: () =>
                                setDlgState(() => selectedGender = 'male'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildGenderChoiceCard(
                            label: 'Female',
                            icon: Icons.female_rounded,
                            accent: const Color(0xFFEC4899),
                            isSelected: selectedGender == 'female',
                            onTap: () =>
                                setDlgState(() => selectedGender = 'female'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Minimal lock notice (no yellow background)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 14,
                          color: _textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Set once • cannot be changed later',
                          style: TextStyle(
                            fontSize: 12,
                            color: _textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Continue Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: selectedGender == null
                            ? null
                            : () async {
                                final gen = selectedGender!;
                                final messenger = ScaffoldMessenger.of(context);
                                Navigator.pop(ctx);
                                await _communityService.lockGender(
                                    _currentProfile.uid, gen);
                                setState(() {
                                  _currentProfile =
                                      _currentProfile.copyWith(gender: gen);
                                });
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Gender set to ${gen == 'male' ? 'Male' : 'Female'}',
                                    ),
                                  ),
                                );
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: _accentColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      height: 40,
                      child: TextButton(
                        onPressed: exitToHome,
                        child: Text(
                          'Back to Home',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary,
                          ),
                        ),
                      ),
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

  Widget _buildGenderChoiceCard({
    required String label,
    required IconData icon,
    required Color accent,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: 0.1)
              : _surfaceVariant.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? accent : _borderColor.withValues(alpha: 0.7),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isSelected ? 0.18 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: accent),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isSelected ? accent : _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // LOUNGE-ONLY AVATAR PICKER SHEET
  // ==========================================
  void _showLoungeAvatarPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(color: _borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: _shadowDark,
              offset: const Offset(0, -6),
              blurRadius: 24,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: _textSecondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Icon(Icons.face_retouching_natural_rounded,
                    color: _accentColor, size: 24),
                const SizedBox(width: 10),
                Text(
                  'Choose Community Avatar',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'This avatar will only be used inside One Community.',
              style: TextStyle(fontSize: 12.5, color: _textSecondary),
            ),
            const SizedBox(height: 16),

            // Option 1: Use or Set OneRoom Profile Photo
            Builder(
              builder: (innerContext) {
                final authProvider =
                    Provider.of<AuthProvider>(context, listen: false);
                final mainPhoto = authProvider.profile?.photoUrl ??
                    FirebaseAuth.instance.currentUser?.photoURL;
                if (mainPhoto != null && mainPhoto.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildClayContainer(
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(ctx);
                        await _communityService.updateLoungeAvatar(
                          _currentProfile.uid,
                          mainPhoto,
                        );
                        if (mounted) {
                          setState(() {
                            _currentProfile =
                                _currentProfile.copyWith(avatarUrl: mainPhoto);
                          });
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('✅ Community avatar set to your profile photo!'),
                            ),
                          );
                        }
                      },
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      borderRadius: 18,
                      child: Row(
                        children: [
                          _buildCommunityAvatar(
                            avatarUrl: mainPhoto,
                            displayName: _currentProfile.displayName,
                            radius: 18,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Use My Profile Photo',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: _textPrimary,
                                  ),
                                ),
                                Text(
                                  'Sync with your OneRoom / Google photo',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.check_circle_outline_rounded,
                              color: _accentColor, size: 20),
                        ],
                      ),
                    ),
                  );
                } else {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildClayContainer(
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(ctx);
                        final picker = ImagePicker();
                        final picked = await picker.pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1024,
                          maxHeight: 1024,
                          imageQuality: 80,
                        );
                        if (picked != null) {
                          final file = File(picked.path);
                          final url = await _communityService.uploadLoungeAvatar(
                            uid: _currentProfile.uid,
                            imageFile: file,
                          );
                          if (url != null && mounted) {
                            setState(() {
                              _currentProfile =
                                  _currentProfile.copyWith(avatarUrl: url);
                            });
                            try {
                              await authProvider.uploadProfilePhoto(picked);
                            } catch (_) {}
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('✅ Profile photo updated for Community & OneRoom!'),
                              ),
                            );
                          }
                        }
                      },
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      borderRadius: 18,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _accentColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.account_circle_outlined,
                                color: _accentColor, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Upload Profile Photo from Gallery',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: _textPrimary,
                                  ),
                                ),
                                Text(
                                  'Set your real photo for OneRoom & Community',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.add_a_photo_rounded,
                              color: _accentColor, size: 20),
                        ],
                      ),
                    ),
                  );
                }
              },
            ),

            // Option: Use Name Initial (Reset Avatar)
            if (_currentProfile.avatarUrl != null &&
                _currentProfile.avatarUrl!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildClayContainer(
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    Navigator.pop(ctx);
                    await _communityService.updateLoungeAvatar(
                      _currentProfile.uid,
                      '',
                    );
                    if (mounted) {
                      setState(() {
                        _currentProfile =
                            _currentProfile.copyWith(avatarUrl: '');
                      });
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('✅ Community avatar reset to Name Initial!'),
                        ),
                      );
                    }
                  },
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  borderRadius: 18,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.text_fields_rounded,
                            color: Colors.orange, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Use Name Initial',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: _textPrimary,
                              ),
                            ),
                            Text(
                              'Show your initial badge instead of a picture',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.refresh_rounded,
                          color: _textSecondary, size: 20),
                    ],
                  ),
                ),
              ),

            // Upload from Device Option
            _buildClayContainer(
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                final picker = ImagePicker();
                final picked = await picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1024,
                  maxHeight: 1024,
                  imageQuality: 80,
                );
                if (picked != null) {
                  final file = File(picked.path);
                  final url = await _communityService.uploadLoungeAvatar(
                    uid: _currentProfile.uid,
                    imageFile: file,
                  );
                  if (url != null && mounted) {
                    setState(() {
                      _currentProfile =
                          _currentProfile.copyWith(avatarUrl: url);
                    });
                    messenger.showSnackBar(
                      const SnackBar(
                          content: Text('✅ Custom Community avatar updated!')),
                    );
                  }
                }
              },
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              borderRadius: 18,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.add_photo_alternate_rounded,
                        color: _accentColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Upload from Gallery',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: _textSecondary),
                ],
              ),
            ),
            const SizedBox(height: 18),

            Text(
              'Or Choose a Roomie Character',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 10),

            // Grid of preset avatars
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _presetAvatars.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemBuilder: (context, index) {
                final url = _presetAvatars[index];
                final isSelected = _currentProfile.avatarUrl == url;

                return GestureDetector(
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    Navigator.pop(ctx);
                    await _communityService.updateLoungeAvatar(
                        _currentProfile.uid, url);
                    setState(() {
                      _currentProfile =
                          _currentProfile.copyWith(avatarUrl: url);
                    });
                    messenger.showSnackBar(
                      const SnackBar(content: Text('✅ Community avatar updated!')),
                    );
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? _accentColor : _borderColor,
                        width: isSelected ? 3 : 1.2,
                      ),
                    ),
                    child: _buildCommunityAvatar(
                      avatarUrl: url,
                      displayName: 'R',
                      radius: 24,
                      backgroundColor: _surfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SEND PUBLIC MESSAGE (With WhatsApp-style Reply)
  // ==========================================
  Future<void> _sendPublicMessage() async {
    final text = _poolMsgController.text.trim();
    if (text.isEmpty) return;

    if (_activeBlock != null && _activeBlock!.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '⛔ You are restricted from sending messages: ${_activeBlock!.reason}'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final replying = _replyingTo;
    _poolMsgController.clear();
    setState(() {
      _isSendingPoolMsg = true;
      _replyingTo = null;
    });

    final isGhost = _currentProfile.isGhostMode;
    try {
      await _communityService.sendPublicMessage(
        senderUid: _currentProfile.uid,
        senderName: isGhost
            ? (_currentProfile.ghostName ?? 'Ghost')
            : _currentProfile.displayName,
        senderGender: isGhost ? 'hidden' : _currentProfile.gender,
        senderAvatar:
            isGhost ? _currentProfile.ghostAvatar : _currentProfile.avatarUrl,
        text: text,
        replyToId: replying?.id,
        replyToText: replying?.text,
        replyToSender: replying != null
            ? (replying.senderUid == _currentProfile.uid
                ? 'You'
                : replying.senderName)
            : null,
        senderRole: isGhost ? 'user' : _currentUserRole.name,
        isGhost: isGhost,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to post message: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingPoolMsg = false);
    }
  }

  // ==========================================
  // SWIPE-TO-REPLY & MESSAGE OPTIONS HELPERS
  // ==========================================
  void _startReply(CommunityMessage msg) {
    HapticFeedback.lightImpact();
    setState(() {
      _replyingTo = msg;
    });
  }

  void _cancelReply() {
    setState(() {
      _replyingTo = null;
    });
  }

  Future<void> _loadDeletedMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list =
          prefs.getStringList('deleted_for_me_${_currentProfile.uid}') ?? [];
      if (mounted) {
        setState(() {
          _deletedForMeMessageIds = list.toSet();
        });
      }
    } catch (e) {
      debugPrint('Error loading deleted messages: $e');
    }
  }

  Future<void> _deleteMessagesForMe(Iterable<String> messageIds) async {
    setState(() {
      _deletedForMeMessageIds.addAll(messageIds);
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'deleted_for_me_${_currentProfile.uid}',
        _deletedForMeMessageIds.toList(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '🗑️ Deleted ${messageIds.length == 1 ? "message" : "${messageIds.length} messages"} for you'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting messages for me: $e');
    }
  }

  Future<void> _loadHiddenUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('lounge_hidden_users_${_currentProfile.uid}');
      if (raw != null && raw.isNotEmpty && mounted) {
        final decoded = Map<String, dynamic>.from(jsonDecode(raw));
        setState(() {
          _hiddenUsers = decoded.map((k, v) => MapEntry(k, v.toString()));
        });
      }
    } catch (e) {
      debugPrint('Error loading hidden users: $e');
    }
  }

  Future<void> _saveHiddenUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'lounge_hidden_users_${_currentProfile.uid}',
        jsonEncode(_hiddenUsers),
      );
    } catch (e) {
      debugPrint('Error saving hidden users: $e');
    }
  }

  Future<void> _hideUserLocally(String uid, String name) async {
    setState(() {
      _hiddenUsers[uid] = name;
    });
    await _saveHiddenUsers();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '🙈 $name\'s messages are now hidden for you. Unhide anytime in your Profile.'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _unhideUserLocally(String uid) async {
    final removedName = _hiddenUsers[uid] ?? 'User';
    setState(() {
      _hiddenUsers.remove(uid);
    });
    await _saveHiddenUsers();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('👁️ $removedName\'s messages are visible again.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showHiddenAndBlockedUsersSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          height: MediaQuery.of(context).size.height * 0.72,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _borderColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.visibility_off_rounded,
                      color: _accentColor, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    'Hidden & Blocked Users',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Unhide users in Public Chat or unblock friends',
                style: TextStyle(fontSize: 11.5, color: _textSecondary),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hidden in Public Chat (${_hiddenUsers.length})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_hiddenUsers.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _surfaceVariant,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderColor),
                          ),
                          child: Text(
                            'No hidden users. Long-press any message or open a profile to hide their messages for you.',
                            style: TextStyle(
                                fontSize: 12, color: _textSecondary),
                          ),
                        )
                      else
                        ..._hiddenUsers.entries.map(
                          (entry) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: _surfaceVariant,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _borderColor),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.person_off_rounded,
                                    color: _textSecondary, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.value,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () async {
                                    await _unhideUserLocally(entry.key);
                                    setSheetState(() {});
                                  },
                                  icon: const Icon(Icons.visibility_rounded,
                                      size: 16),
                                  label: const Text('Unhide'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Text(
                        'Blocked Friends (1-on-1 Chat)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      StreamBuilder<List<DirectChatThread>>(
                        stream: _communityService
                            .streamDirectChats(_currentProfile.uid),
                        builder: (context, snap) {
                          final blockedChats = (snap.data ?? [])
                              .where((c) => c.isBlockedBy(_currentProfile.uid))
                              .toList();
                          if (blockedChats.isEmpty) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: _surfaceVariant,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _borderColor),
                              ),
                              child: Text(
                                'No blocked friends.',
                                style: TextStyle(
                                    fontSize: 12, color: _textSecondary),
                              ),
                            );
                          }
                          return Column(
                            children: blockedChats.map((chat) {
                              final otherName =
                                  chat.getOtherUserName(_currentProfile.uid);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: _surfaceVariant,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: _borderColor),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.block_rounded,
                                        color: Colors.orangeAccent, size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        otherName,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _textPrimary,
                                        ),
                                      ),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.green,
                                      ),
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(this.context);
                                        await _communityService
                                            .toggleBlockDirectChat(
                                          chatId: chat.id,
                                          currentUid: _currentProfile.uid,
                                          block: false,
                                        );
                                        messenger.showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  '✅ $otherName unblocked')),
                                        );
                                      },
                                      icon: const Icon(Icons.lock_open_rounded,
                                          size: 16),
                                      label: const Text('Unblock'),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleMessageSelection(CommunityMessage msg) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedMessageIds.contains(msg.id)) {
        _selectedMessageIds.remove(msg.id);
      } else {
        _selectedMessageIds.add(msg.id);
      }
    });
  }

  void _clearSelection() {
    if (_selectedMessageIds.isEmpty) return;
    setState(() => _selectedMessageIds.clear());
  }

  bool get _areAllSelected =>
      _latestPublicMessages.isNotEmpty &&
      _latestPublicMessages.every((m) => _selectedMessageIds.contains(m.id));

  void _selectAllMessages() {
    if (_latestPublicMessages.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_areAllSelected) {
        _selectedMessageIds.clear();
      } else {
        _selectedMessageIds
          ..clear()
          ..addAll(_latestPublicMessages.map((m) => m.id));
      }
    });
  }

  List<CommunityMessage> get _selectedMessages => _latestPublicMessages
      .where((m) => _selectedMessageIds.contains(m.id))
      .toList();

  void _copySelectedMessages() {
    final selected = _selectedMessages;
    if (selected.isEmpty) return;
    final text = selected.reversed.map((m) => m.text).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    _clearSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            '📋 Copied ${selected.length == 1 ? "message" : "${selected.length} messages"} to clipboard'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showWhatsAppDeleteDialog() {
    final selected = _selectedMessages;
    if (selected.isEmpty) return;
    final canDeleteForEveryone = selected.every((m) =>
        !m.isDeleted &&
        (m.senderUid == _currentProfile.uid || _currentUserRole.isStaff));

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: _surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _borderColor),
        ),
        title: Text(
          'Delete ${selected.length == 1 ? "message" : "${selected.length} messages"}?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: _textPrimary,
          ),
        ),
        content: Text(
          canDeleteForEveryone
              ? 'Choose whether to remove from your view only or for everyone in One Community.'
              : 'Remove selected message(s) from your view.',
          style: TextStyle(fontSize: 13.5, color: _textSecondary),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: _textSecondary)),
          ),
          TextButton(
            onPressed: () {
              final ids = selected.map((m) => m.id).toList();
              Navigator.pop(dialogCtx);
              _clearSelection();
              _deleteMessagesForMe(ids);
            },
            child: Text(
              'Delete for me',
              style: TextStyle(
                color: Colors.orangeAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (canDeleteForEveryone)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                _clearSelection();
                for (final msg in selected) {
                  await _communityService.softDeletePublicMessage(
                    messageId: msg.id,
                    deletedByUid: _currentProfile.uid,
                    deletedByRole: _currentUserRole.name,
                  );
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '🗑️ Deleted ${selected.length == 1 ? "message" : "${selected.length} messages"} for everyone'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text(
                'Delete for everyone',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _restoreMessage(CommunityMessage msg) async {
    try {
      await _communityService.restorePublicMessage(messageId: msg.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔄 Message restored by Developer'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to restore message: $e')),
        );
      }
    }
  }

  Widget _buildContextActionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 👤 ROBUST COMMUNITY AVATAR HELPER
  // ==========================================
  Widget _buildCommunityAvatar({
    required String? avatarUrl,
    required String displayName,
    required double radius,
    Color? backgroundColor,
    Color? textColor,
    double? fontSize,
  }) {
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'R';
    final bg = backgroundColor ?? _accentColor.withValues(alpha: 0.15);
    final fg = textColor ?? _accentColor;
    final fSize = fontSize ?? (radius * 0.85);

    Widget fallbackInitial() {
      return Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: TextStyle(
            fontSize: fSize,
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      );
    }

    if (avatarUrl == null || avatarUrl.trim().isEmpty) {
      return fallbackInitial();
    }

    final url = avatarUrl.trim();

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      final file = File(url);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallbackInitial(),
          ),
        );
      }
      return fallbackInitial();
    }

    return ClipOval(
      child: SafeWebImage(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallbackInitial(),
        loadingBuilder: (context, child, loadingProgress) => fallbackInitial(),
      ),
    );
  }

// ==========================================
  // 👑 ROLE BADGE HELPER
  // ==========================================
  Widget _buildRoleBadge(String? roleStr, {String? email}) {
    final role = parseCommunityRole(roleStr, email: email);
    if (role == CommunityRole.user) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: role.displayName,
        child: Text(
          role.symbol,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }

  // ==========================================
  // ⛔ BLOCK USER DIALOG (WITH TIME OPTIONS & MANDATORY REASON)
  // ==========================================
  void _showBlockUserDialog(String targetUid, String targetName) {
    if (_currentProfile.moderationSuspended &&
        _currentUserRole != CommunityRole.creator) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _surfaceColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _borderColor),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 28),
              SizedBox(width: 10),
              Text('Moderation Suspended',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text(
            'You failed to reply to a user appeal within the mandatory time limit. You are restricted from blocking any users until the Developer restores your privileges.',
            style: TextStyle(fontSize: 13.5),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _accentColor),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      return;
    }

    final isModOnly = _currentUserRole == CommunityRole.moderator;
    final List<Map<String, dynamic>> durations = isModOnly
        ? [
            {'label': '1 Hour', 'minutes': 60},
            {'label': '3 Hours', 'minutes': 180},
            {'label': '6 Hours', 'minutes': 360},
          ]
        : [
            {'label': '1 Hour', 'minutes': 60},
            {'label': '3 Hours', 'minutes': 180},
            {'label': '6 Hours', 'minutes': 360},
            {'label': '1 Day', 'minutes': 1440},
            {'label': '3 Days', 'minutes': 4320},
            {'label': 'Until Unblocked', 'minutes': -1},
          ];

    int selectedDuration = durations[0]['minutes'] as int;
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: _surfaceColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _borderColor),
          ),
          title: Row(
            children: [
              const Icon(Icons.block_flipped, color: Colors.redAccent, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Block $targetName',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select Block Duration:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: durations.map((d) {
                    final isSel = selectedDuration == d['minutes'];
                    return ChoiceChip(
                      label: Text(d['label'] as String),
                      selected: isSel,
                      selectedColor: _accentColor.withValues(alpha: 0.25),
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        color: isSel ? _accentColor : _textPrimary,
                      ),
                      onSelected: (_) {
                        setDialogState(
                            () => selectedDuration = d['minutes'] as int);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Reason for Block (Mandatory):',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  style: TextStyle(color: _textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Explain why this user is being blocked...',
                    hintStyle: TextStyle(color: _textSecondary, fontSize: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _accentColor),
                    ),
                    filled: true,
                    fillColor: _surfaceVariant,
                    contentPadding: const EdgeInsets.all(10),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: _textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please provide a reason for the block')),
                  );
                  return;
                }
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(dialogCtx);
                try {
                  await _communityService.blockUser(
                    blockedUid: targetUid,
                    blockedName: targetName,
                    blockedByUid: _currentProfile.uid,
                    blockedByName: _currentProfile.displayName,
                    blockedByRole: _currentUserRole,
                    reason: reason,
                    durationMinutes: selectedDuration,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                        content: Text(
                            '⛔ $targetName has been blocked from chat')),
                  );
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text('Error blocking user: $e')),
                  );
                }
              },
              child: const Text('Block User',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 📝 SUBMIT APPEAL DIALOG (BLOCKED USER)
  // ==========================================
  void _showSubmitAppealDialog(CommunityBlock block) {
    final appealController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: _surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _borderColor),
        ),
        title: Row(
          children: [
            Icon(Icons.assignment_turned_in_rounded,
                color: _accentColor, size: 24),
            const SizedBox(width: 8),
            Text(
              'Submit Block Appeal',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You were blocked by ${parseCommunityRole(block.blockedByRole).displayName.toUpperCase()} ${block.blockedByName}.\nReason: "${block.reason}"',
              style: TextStyle(fontSize: 12.5, color: _textSecondary),
            ),
            const SizedBox(height: 12),
            Text(
              'Your explanation or appeal message:',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: appealController,
              maxLines: 4,
              style: TextStyle(color: _textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Explain why your block should be lifted...',
                hintStyle: TextStyle(color: _textSecondary, fontSize: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _borderColor),
                ),
                filled: true,
                fillColor: _surfaceVariant,
                contentPadding: const EdgeInsets.all(10),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ℹ️ Mandatory SLA: Moderator must reply within 1h, Admin within 3h. If they miss the SLA, you will be auto-unblocked.',
              style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: _accentColor),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: _textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _accentColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final text = appealController.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dialogCtx);
              try {
                await _communityService.submitAppeal(
                    blockId: block.id, appealText: text);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text(
                            '✅ Appeal submitted successfully! Staff notified.')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to submit appeal: $e')),
                  );
                }
              }
            },
            child: const Text('Submit Appeal',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 🛡️ STAFF BLOCKS & APPEALS MANAGEMENT SHEET
  // ==========================================
  void _showStaffAppealsAndBlocksSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: _borderColor, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.gavel_rounded, color: _accentColor, size: 24),
                const SizedBox(width: 10),
                Text(
                  'Active Blocks & Appeals',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Review user appeals before SLA expires (Mod: 1h, Admin: 3h)',
              style: TextStyle(fontSize: 12, color: _textSecondary),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<CommunityBlock>>(
                stream: _communityService.streamStaffBlocks(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final blocks = snapshot.data ?? [];
                  final activeBlocks = blocks.where((b) => b.isActive).toList();

                  if (activeBlocks.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle_outline_rounded,
                              size: 40, color: Colors.green),
                          const SizedBox(height: 8),
                          Text(
                            'No active blocks or pending appeals',
                            style:
                                TextStyle(fontSize: 14, color: _textSecondary),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: activeBlocks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final b = activeBlocks[index];
                      final isAppealed = b.status == 'appealed';

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isAppealed
                                ? Colors.amber.withValues(alpha: 0.6)
                                : _borderColor,
                            width: isAppealed ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    b.blockedName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isAppealed
                                        ? Colors.amber.withValues(alpha: 0.2)
                                        : Colors.redAccent
                                            .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isAppealed ? 'APPEAL PENDING' : 'BLOCKED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isAppealed
                                          ? Colors.amber
                                          : Colors.redAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Reason: "${b.reason}" (by ${parseCommunityRole(b.blockedByRole).displayName}: ${b.blockedByName})',
                              style: TextStyle(
                                  fontSize: 12, color: _textSecondary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              () {
                                final blockedStr = DateFormat('MMM d, yyyy • h:mm a')
                                    .format(b.blockedAt);
                                final String durStr;
                                if (b.durationMinutes == -1) {
                                  durStr = 'Permanent';
                                } else if (b.durationMinutes >= 1440) {
                                  final days = b.durationMinutes ~/ 1440;
                                  durStr = '$days day${days == 1 ? '' : 's'}';
                                } else if (b.durationMinutes >= 60) {
                                  final hrs = b.durationMinutes ~/ 60;
                                  durStr = '$hrs hour${hrs == 1 ? '' : 's'}';
                                } else {
                                  durStr = '${b.durationMinutes} min';
                                }
                                final rem = b.remainingDuration;
                                if (rem != null && rem > Duration.zero) {
                                  final remStr = rem.inHours >= 1
                                      ? '${rem.inHours}h ${rem.inMinutes % 60}m left'
                                      : '${rem.inMinutes}m left';
                                  return '🕒 $blockedStr • $durStr ($remStr)';
                                }
                                return '🕒 $blockedStr • $durStr';
                              }(),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _textSecondary,
                              ),
                            ),
                            if (isAppealed) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: Colors.amber
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Appeal message:',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber[700],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      b.appealText ?? '',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          color: _textPrimary),
                                    ),
                                    if (b.remainingSlaDuration != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        '⏳ SLA Deadline: ${b.remainingSlaDuration!.inMinutes}m remaining before auto-unblock!',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.redAccent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_currentUserRole.canUnblockBlockBy(
                                      parseCommunityRole(b.blockedByRole)) &&
                                  (_currentUserRole == CommunityRole.creator ||
                                      b.blockedUid != _currentProfile.uid))
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.redAccent,
                                          side: const BorderSide(
                                              color: Colors.redAccent),
                                        ),
                                        onPressed: () async {
                                          final messenger =
                                              ScaffoldMessenger.of(context);
                                          try {
                                            await _communityService
                                                .reviewAppeal(
                                              blockId: b.id,
                                              reviewerUid: _currentProfile.uid,
                                              reviewerName:
                                                  _currentProfile.displayName,
                                              reviewerRole: _currentUserRole,
                                              accept: false,
                                              reply:
                                                  'Appeal rejected upon review.',
                                            );
                                          } catch (e) {
                                            messenger.showSnackBar(
                                              SnackBar(
                                                  content: Text(e.toString())),
                                            );
                                          }
                                        },
                                        child: const Text('Reject Appeal'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () async {
                                          final messenger =
                                              ScaffoldMessenger.of(context);
                                          try {
                                            await _communityService
                                                .reviewAppeal(
                                              blockId: b.id,
                                              reviewerUid: _currentProfile.uid,
                                              reviewerName:
                                                  _currentProfile.displayName,
                                              reviewerRole: _currentUserRole,
                                              accept: true,
                                              reply:
                                                  'Appeal accepted. Welcome back!',
                                            );
                                          } catch (e) {
                                            messenger.showSnackBar(
                                              SnackBar(
                                                  content: Text(e.toString())),
                                            );
                                          }
                                        },
                                        child: const Text('Accept & Unblock'),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Text(
                                  b.blockedUid == _currentProfile.uid
                                      ? '🔒 You cannot review your own appeal.'
                                      : '🔒 Only ${parseCommunityRole(b.blockedByRole) == CommunityRole.creator ? 'Developer' : 'Admin or Developer'} can review this appeal.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontStyle: FontStyle.italic,
                                    color: _textSecondary,
                                  ),
                                ),
                            ] else ...[
                              const SizedBox(height: 8),
                              if (_currentUserRole.canUnblockBlockBy(
                                      parseCommunityRole(b.blockedByRole)) &&
                                  (_currentUserRole == CommunityRole.creator ||
                                      b.blockedUid != _currentProfile.uid))
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    icon: const Icon(Icons.lock_open_rounded,
                                        size: 16),
                                    label: const Text('Unblock User'),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      try {
                                        await _communityService.unblockUser(
                                          b.id,
                                          unblockerRole: _currentUserRole,
                                          unblockerUid: _currentProfile.uid,
                                        );
                                        messenger.showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  '✅ ${b.blockedName} unblocked')),
                                        );
                                      } catch (e) {
                                        messenger.showSnackBar(
                                          SnackBar(
                                              content: Text(e.toString())),
                                        );
                                      }
                                    },
                                  ),
                                )
                              else
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    b.blockedUid == _currentProfile.uid
                                        ? '🔒 You cannot unblock yourself'
                                        : '🔒 Only ${parseCommunityRole(b.blockedByRole) == CommunityRole.creator ? 'Developer' : 'Admin or Developer'} can unblock',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontStyle: FontStyle.italic,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // ⏳ PENDING MODERATOR APPLICATION DETAILS DIALOG
  // ==========================================
  void _showPendingModAppDetailsDialog(ModApplication app) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: _surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: _borderColor),
        ),
        title: Row(
          children: const [
            Icon(Icons.hourglass_top_rounded, color: Colors.amber, size: 26),
            SizedBox(width: 10),
            Text('Application Pending',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.4), width: 1),
              ),
              child: Row(
                children: const [
                  Icon(Icons.check_circle_outline_rounded,
                      color: Colors.amber, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your moderator application is currently under review by Admins & Developer.',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Your Reason:',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _textSecondary),
            ),
            const SizedBox(height: 3),
            Text(
              app.reason,
              style: TextStyle(fontSize: 13.5, color: _textPrimary),
            ),
            const SizedBox(height: 12),
            Text(
              'Your Experience:',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _textSecondary),
            ),
            const SizedBox(height: 3),
            Text(
              app.experience,
              style: TextStyle(fontSize: 13.5, color: _textPrimary),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _accentColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ⚔️ APPLY FOR MODERATOR DIALOG (FOR REGULAR USERS)
  // ==========================================
  // GENDER CHANGE REQUEST DIALOG & ADMIN REVIEW
  // ==========================================
  void _showRequestGenderChangeDialog() {
    final current = _currentProfile.gender.toLowerCase();
    final options = ['male', 'female', 'other']
        .where((g) => g != current)
        .toList();
    String selectedGender = options.first;
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: _surfaceColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _borderColor),
          ),
          title: Row(
            children: [
              Icon(Icons.wc_rounded, color: _accentColor, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Request Gender Change',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current gender: ${_getGenderBadge(_currentProfile.gender)} ${_currentProfile.gender.toUpperCase()}',
                  style: TextStyle(fontSize: 12.5, color: _textSecondary),
                ),
                const SizedBox(height: 12),
                Text(
                  'Select New Gender:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: options.map((g) {
                    final isSel = selectedGender == g;
                    final label =
                        '${_getGenderBadge(g)} ${g[0].toUpperCase()}${g.substring(1)}';
                    return ChoiceChip(
                      label: Text(label),
                      selected: isSel,
                      selectedColor: _accentColor.withValues(alpha: 0.25),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        color: isSel ? _accentColor : _textPrimary,
                      ),
                      onSelected: (_) {
                        setDialogState(() => selectedGender = g);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Reason for Change (Required):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  style: TextStyle(color: _textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Explain why you want to change your gender...',
                    hintStyle: TextStyle(color: _textSecondary, fontSize: 12),
                    filled: true,
                    fillColor: _surfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: _borderColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: TextStyle(color: _textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a reason for your request.'),
                    ),
                  );
                  return;
                }
                final messenger = ScaffoldMessenger.of(this.context);
                Navigator.pop(dialogCtx);
                try {
                  await _communityService.submitGenderChangeRequest(
                    user: _currentProfile,
                    requestedGender: selectedGender,
                    reason: reason,
                  );
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                          '✅ Gender change request sent to Admins & Developer!'),
                    ),
                  );
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(e.toString())),
                  );
                }
              },
              child: const Text('Send Request',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showReviewGenderRequestsSheet() {
    if (_currentUserRole != CommunityRole.creator &&
        _currentUserRole != CommunityRole.admin) {
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.72,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: _borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _borderColor,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.wc_rounded, color: Colors.teal, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Gender Change Requests',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Only visible to Admins & Developer',
              style: TextStyle(fontSize: 11.5, color: _textSecondary),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _communityService.streamPendingGenderRequests(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final reqs = snapshot.data ?? [];
                  if (reqs.isEmpty) {
                    return Center(
                      child: Text(
                        'No pending gender change requests 🎉',
                        style: TextStyle(color: _textSecondary, fontSize: 14),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: reqs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final r = reqs[i];
                      final reqId = (r['id'] ?? '').toString();
                      final targetUid = (r['uid'] ?? '').toString();
                      final userName = (r['userName'] ?? 'Roomie').toString();
                      final currG = (r['currentGender'] ?? 'unspecified').toString();
                      final reqG = (r['requestedGender'] ?? 'other').toString();
                      final reason = (r['reason'] ?? '').toString();

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    userName,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${_getGenderBadge(currG)} $currG → ${_getGenderBadge(reqG)} $reqG',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Reason: $reason',
                              style: TextStyle(
                                  fontSize: 12.5, color: _textPrimary),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.redAccent,
                                      side: const BorderSide(
                                          color: Colors.redAccent),
                                    ),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(this.context);
                                      await _communityService
                                          .reviewGenderChangeRequest(
                                        requestId: reqId,
                                        targetUid: targetUid,
                                        requestedGender: reqG,
                                        accept: false,
                                        reviewerUid: _currentProfile.uid,
                                        reviewerName:
                                            _currentProfile.displayName,
                                      );
                                      messenger.showSnackBar(
                                        const SnackBar(
                                            content: Text('Request rejected')),
                                      );
                                    },
                                    child: const Text('Reject'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF10B981),
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(this.context);
                                      await _communityService
                                          .reviewGenderChangeRequest(
                                        requestId: reqId,
                                        targetUid: targetUid,
                                        requestedGender: reqG,
                                        accept: true,
                                        reviewerUid: _currentProfile.uid,
                                        reviewerName:
                                            _currentProfile.displayName,
                                      );
                                      messenger.showSnackBar(
                                        SnackBar(
                                            content: Text(
                                                '✅ Updated $userName\'s gender to $reqG')),
                                      );
                                    },
                                    child: const Text('Approve'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  void _showModApplicationDialog() {
    if (_myModApplication != null && _myModApplication!.status == 'pending') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              '⏳ You already have an active moderator application under review.'),
        ),
      );
      _showPendingModAppDetailsDialog(_myModApplication!);
      return;
    }
    final reasonController = TextEditingController();
    final expController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: _surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _borderColor),
        ),
        title: Row(
          children: [
            const Icon(Icons.security_rounded,
                color: Color(0xFF10B981), size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Apply for Moderator',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Help keep One Community clean, safe, and positive for all roommates.',
                style: TextStyle(fontSize: 12.5, color: _textSecondary),
              ),
              const SizedBox(height: 12),
              Text(
                'Why do you want to become a moderator?',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: reasonController,
                maxLines: 3,
                style: TextStyle(color: _textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Share your motivation and goals...',
                  hintStyle: TextStyle(color: _textSecondary, fontSize: 12),
                  filled: true,
                  fillColor: _surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _borderColor),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Experience & Availability:',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: expController,
                maxLines: 2,
                style: TextStyle(color: _textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'How active are you daily in the community?',
                  hintStyle: TextStyle(color: _textSecondary, fontSize: 12),
                  filled: true,
                  fillColor: _surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _borderColor),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: _textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final reason = reasonController.text.trim();
              final exp = expController.text.trim();
              if (reason.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content:
                          Text('Please fill out the application fields')),
                );
                return;
              }
              Navigator.pop(dialogCtx);
              try {
                await _communityService.applyForModerator(
                  applicantUid: _currentProfile.uid,
                  applicantName: _currentProfile.displayName,
                  applicantGender: _currentProfile.gender,
                  applicantAvatar: _currentProfile.avatarUrl,
                  applicantEmail:
                      FirebaseAuth.instance.currentUser?.email,
                  reason: reason,
                  experience: exp,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '🎉 Application submitted! Admins will review shortly.'),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Submission failed: $e')),
                  );
                }
              }
            },
            child: const Text('Submit Application',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 📋 REVIEW MODERATOR APPLICATIONS (ADMIN/CREATOR)
  // ==========================================
  void _showReviewModApplicationsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: _borderColor, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.how_to_reg_rounded,
                    color: _accentColor, size: 24),
                const SizedBox(width: 10),
                Text(
                  'Moderator Applications',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Appoint new community moderators from active roommates',
              style: TextStyle(fontSize: 12, color: _textSecondary),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<ModApplication>>(
                stream: _communityService.streamPendingModApplications(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final apps = snapshot.data ?? [];
                  if (apps.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inbox_rounded,
                              size: 40, color: _textSecondary),
                          const SizedBox(height: 8),
                          Text(
                            'No pending moderator applications',
                            style: TextStyle(
                                fontSize: 14, color: _textSecondary),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: apps.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final app = apps[index];
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _buildCommunityAvatar(
                                  avatarUrl: app.applicantAvatar,
                                  displayName: app.applicantName,
                                  radius: 18,
                                  backgroundColor:
                                      _accentColor.withValues(alpha: 0.15),
                                  textColor: _accentColor,
                                  fontSize: 14,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        app.applicantName,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: _textPrimary,
                                        ),
                                      ),
                                      Text(
                                        'Gender: ${app.applicantGender}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: _textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Motivation:',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: _textPrimary,
                              ),
                            ),
                            Text(app.reason,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: _textSecondary)),
                            if (app.experience.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Experience & Availability:',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: _textPrimary,
                                ),
                              ),
                              Text(app.experience,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: _textSecondary)),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.redAccent,
                                      side: const BorderSide(
                                          color: Colors.redAccent),
                                    ),
                                    onPressed: () async {
                                      await _communityService
                                          .reviewModApplication(
                                        applicationId: app.id,
                                        targetUid: app.applicantUid,
                                        accept: false,
                                        reviewerUid: _currentProfile.uid,
                                        reviewerName:
                                            _currentProfile.displayName,
                                      );
                                    },
                                    child: const Text('Decline'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor:
                                          const Color(0xFF10B981),
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      await _communityService
                                          .reviewModApplication(
                                        applicationId: app.id,
                                        targetUid: app.applicantUid,
                                        accept: true,
                                        reviewerUid: _currentProfile.uid,
                                        reviewerName:
                                            _currentProfile.displayName,
                                      );
                                      messenger.showSnackBar(
                                        SnackBar(
                                            content: Text(
                                                '🎉 ${app.applicantName} is now a Moderator!')),
                                      );
                                    },
                                    child: const Text('Approve & Appoint'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 👑 USER ROLE MANAGEMENT SHEET (CREATOR & ADMIN)
  // ==========================================
  void _showUserRoleManagementDialog(
    String targetUid,
    String targetName,
    String currentRole,
    bool isSuspended,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: _borderColor, width: 1.2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Manage Role: $targetName',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
            Text(
              'Current Role: ${currentRole.toUpperCase()}',
              style: TextStyle(fontSize: 12, color: _textSecondary),
            ),
            const SizedBox(height: 16),

            // Creator only: Make Admin
            if (_currentUserRole == CommunityRole.creator &&
                currentRole != 'admin')
              _buildContextActionTile(
                icon: Icons.shield_rounded,
                color: const Color(0xFF6366F1),
                title: 'Make Admin',
                subtitle:
                    'Grant Admin privileges to manage moderators and chat',
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await _communityService.setUserRole(
                    targetUid: targetUid,
                    newRole: 'admin',
                    operatorUid: _currentProfile.uid,
                    operatorRole: _currentUserRole,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('🛡️ $targetName is now an Admin')),
                    );
                  }
                },
              ),

            // Creator or Admin: Make Moderator
            if (_currentUserRole.canMakeModerator &&
                currentRole != 'moderator')
              _buildContextActionTile(
                icon: Icons.security_rounded,
                color: const Color(0xFF10B981),
                title: 'Make Moderator',
                subtitle:
                    'Allow user to moderate chat and issue temporary blocks',
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await _communityService.setUserRole(
                    targetUid: targetUid,
                    newRole: 'moderator',
                    operatorUid: _currentProfile.uid,
                    operatorRole: _currentUserRole,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('⚔️ $targetName is now a Moderator')),
                    );
                  }
                },
              ),

            // Demote to Member
            if ((_currentUserRole == CommunityRole.creator &&
                    currentRole != 'user') ||
                (_currentUserRole == CommunityRole.admin &&
                    currentRole == 'moderator'))
              _buildContextActionTile(
                icon: Icons.person_remove_rounded,
                color: Colors.orangeAccent,
                title: 'Demote to Roommate',
                subtitle:
                    'Revoke staff permissions and restore regular member role',
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await _communityService.setUserRole(
                    targetUid: targetUid,
                    newRole: 'user',
                    operatorUid: _currentProfile.uid,
                    operatorRole: _currentUserRole,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content:
                              Text('👤 $targetName demoted to regular member')),
                    );
                  }
                },
              ),

            // Creator only: Restore moderation privileges if suspended
            if (_currentUserRole == CommunityRole.creator && isSuspended)
              _buildContextActionTile(
                icon: Icons.restart_alt_rounded,
                color: Colors.amber,
                title: 'Restore Moderation Privileges',
                subtitle: 'Clear SLA penalty suspension for this staff member',
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await _communityService.restoreModeratorPrivilege(targetUid);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(
                              '🔄 Moderation privileges restored for $targetName')),
                    );
                  }
                },
              ),

            // Block user from chat (respecting role hierarchy)
            if (_currentUserRole.canBlockRole(
                    parseCommunityRole(currentRole)) &&
                targetUid != _currentProfile.uid)
              _buildContextActionTile(
                icon: Icons.block_flipped,
                color: Colors.redAccent,
                title: 'Block from Chat',
                subtitle: 'Restrict from sending messages in One Community',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _showBlockUserDialog(targetUid, targetName);
                },
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TOGGLE GHOST MODE (PUBLIC CHAT ONLY)
  // ==========================================
  Future<void> _toggleGhostMode(bool enable) async {
    try {
      final res = await _communityService.toggleGhostMode(
        uid: _currentProfile.uid,
        enable: enable,
      );
      if (!mounted) return;
      setState(() {
        _currentProfile = CommunityProfile(
          uid: _currentProfile.uid,
          displayName: _currentProfile.displayName,
          gender: _currentProfile.gender,
          avatarUrl: _currentProfile.avatarUrl,
          bio: _currentProfile.bio,
          city: _currentProfile.city,
          isOptedIn: _currentProfile.isOptedIn,
          createdAt: _currentProfile.createdAt,
          lastActive: _currentProfile.lastActive,
          role: _currentProfile.role,
          moderationSuspended: _currentProfile.moderationSuspended,
          isGhostMode: res['isGhostMode'] == true,
          ghostName: res['ghostName'] as String?,
          ghostAvatar: res['ghostAvatar'] as String?,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enable
                ? '👻 Ghost Mode ON! Public chat identity: ${res['ghostName']}'
                : '🟢 Ghost Mode OFF! You are back to your normal identity.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('Error toggling ghost mode: $e');
    }
  }

  // ==========================================
  // PROFILE & DEVELOPER HELP SHEET
  // ==========================================
  void _showProfileAndHelpSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: _surfaceColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
              border: Border.all(color: _borderColor, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: _shadowDark,
                  offset: const Offset(0, -6),
                  blurRadius: 24,
                ),
              ],
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Drag bar
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: _textSecondary.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Header with Avatar & Edit Avatar badge
                  Row(
                    children: [
                      Stack(
                        children: [
                          _buildClayContainer(
                            padding: const EdgeInsets.all(4),
                            borderRadius: 36,
                            child: _buildCommunityAvatar(
                              avatarUrl: _currentProfile.isGhostMode
                                  ? _currentProfile.ghostAvatar
                                  : _currentProfile.avatarUrl,
                              displayName: _currentProfile.isGhostMode
                                  ? (_currentProfile.ghostName ?? 'Ghost')
                                  : _currentProfile.displayName,
                              radius: 30,
                              backgroundColor:
                                  _accentColor.withValues(alpha: 0.15),
                              textColor: _accentColor,
                              fontSize: 24,
                            ),
                          ),
                          if (!_currentProfile.isGhostMode)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _showLoungeAvatarPicker();
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: _accentColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: _surfaceColor, width: 2),
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded,
                                      size: 13, color: Colors.white),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _currentProfile.isGhostMode
                                        ? '👻 ${_currentProfile.ghostName ?? 'Ghost'}'
                                        : _currentProfile.displayName,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: _textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!_currentProfile.isGhostMode) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    _getGenderBadge(_currentProfile.gender),
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                  _buildRoleBadge(
                                    _currentProfile.role,
                                    email: FirebaseAuth
                                        .instance.currentUser?.email,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (_currentProfile.isGhostMode)
                              Text(
                                'Temp Gen-Z identity • Public chat only',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.amber[700],
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else ...[
                              StreamBuilder<Map<String, dynamic>?>(
                                stream: _communityService
                                    .streamMyPendingGenderRequest(
                                        _currentProfile.uid),
                                builder: (context, reqSnap) {
                                  final pendingReq = reqSnap.data;
                                  if (pendingReq != null) {
                                    return Row(
                                      children: [
                                        Icon(Icons.hourglass_top_rounded,
                                            size: 13, color: Colors.amber[700]),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Gender change request pending',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.amber[700],
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    );
                                  }
                                  return GestureDetector(
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _showRequestGenderChangeDialog();
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.edit_rounded,
                                            size: 13, color: _accentColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Request Gender Change',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: _accentColor,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 4),
                              GestureDetector(
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _showLoungeAvatarPicker();
                                },
                                child: Text(
                                  'Change Community Avatar',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Ghost Mode Toggle (Public Chat Only)
                  _buildClayContainer(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    borderRadius: 16,
                    child: Row(
                      children: [
                        Icon(
                          _currentProfile.isGhostMode
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: _currentProfile.isGhostMode
                              ? Colors.amber
                              : _accentColor,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ghost Mode',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: _textPrimary,
                                ),
                              ),
                              Text(
                                _currentProfile.isGhostMode
                                    ? 'Active: ${_currentProfile.ghostName ?? 'Ghost'} (Public only)'
                                    : 'Anonymous Gen-Z identity in Public Chat',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Transform.scale(
                          scale: 0.85,
                          child: Switch.adaptive(
                            value: _currentProfile.isGhostMode,
                            activeTrackColor:
                                Colors.amber.withValues(alpha: 0.45),
                            activeThumbColor: Colors.amber[700],
                            onChanged: (val) async {
                              await _toggleGhostMode(val);
                              setSheetState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Hidden & Blocked Users (Unhide / Unblock)
                  _buildClayContainer(
                    onTap: () {
                      Navigator.pop(ctx);
                      _showHiddenAndBlockedUsersSheet();
                    },
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    borderRadius: 16,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.orangeAccent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.visibility_off_rounded,
                              color: Colors.orangeAccent, size: 19),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hidden & Blocked Users',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: _textPrimary,
                                ),
                              ),
                              Text(
                                _hiddenUsers.isEmpty
                                    ? 'Unhide chat users or unblock friends'
                                    : '${_hiddenUsers.length} hidden • Manage blocked',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: _textSecondary,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Help & Developer Queries Button
                  _buildClayContainer(
                    onTap: () {
                      Navigator.pop(ctx);
                      _showDeveloperQueryDialog();
                    },
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    borderRadius: 16,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _accentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.support_agent_rounded,
                            color: _accentColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Help & Developer Support',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: _textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Send query or report profile/app issues directly',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: _textSecondary,
                        ),
                      ],
                    ),
                  ),

                  // Apply for Moderator OR Show Request Pending
                  if (!_currentUserRole.isStaff) ...[
                    const SizedBox(height: 14),
                    if (_myModApplication != null &&
                        _myModApplication!.status == 'pending')
                      _buildClayContainer(
                        onTap: () {
                          Navigator.pop(ctx);
                          _showPendingModAppDetailsDialog(_myModApplication!);
                        },
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        borderRadius: 20,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.hourglass_top_rounded,
                                  color: Colors.amber, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'Moderator Request Pending',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: _textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color:
                                              Colors.amber.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: Colors.amber, width: 0.8),
                                        ),
                                        child: const Text(
                                          'Pending',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.amber,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Your application is under review by Admins',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.info_outline_rounded,
                              color: Colors.amber,
                              size: 20,
                            ),
                          ],
                        ),
                      )
                    else
                      _buildClayContainer(
                        onTap: () {
                          Navigator.pop(ctx);
                          _showModApplicationDialog();
                        },
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        borderRadius: 20,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.shield_rounded,
                                  color: Colors.blue, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Apply to be a Moderator',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Help keep One Community friendly & safe',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: _textSecondary,
                            ),
                          ],
                        ),
                      ),
                  ],

                  // Staff Review: Moderator Applications & Gender Requests (Creator & Admin ONLY)
                  if (_currentUserRole == CommunityRole.creator ||
                      _currentUserRole == CommunityRole.admin) ...[
                    const SizedBox(height: 14),
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: _communityService.streamPendingGenderRequests(),
                      builder: (context, gSnap) {
                        final pendingCount = gSnap.data?.length ?? 0;
                        return _buildClayContainer(
                          onTap: () {
                            Navigator.pop(ctx);
                            _showReviewGenderRequestsSheet();
                          },
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          borderRadius: 20,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.teal.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.wc_rounded,
                                    color: Colors.teal, size: 22),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Gender Change Requests',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: _textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (pendingCount > 0) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.teal,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '$pendingCount',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Review user gender change requests',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: _textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: _textSecondary,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _buildClayContainer(
                      onTap: () {
                        Navigator.pop(ctx);
                        _showReviewModApplicationsSheet();
                      },
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      borderRadius: 20,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.purple.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.rate_review_rounded,
                                color: Colors.purple, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Moderator Applications',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: _textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Review applications to appoint moderators',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: _textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Staff: Active Blocks & Appeals Management
                  if (_currentUserRole.isStaff) ...[
                    const SizedBox(height: 14),
                    _buildClayContainer(
                      onTap: () {
                        Navigator.pop(ctx);
                        _showStaffAppealsAndBlocksSheet();
                      },
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      borderRadius: 20,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.gavel_rounded,
                                color: Colors.redAccent, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Active Blocks & Appeals',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: _textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Review appeals & manage restricted users',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: _textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Security note
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.shield_outlined,
                          size: 14, color: _textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        'Your mobile number and email remain 100% private.',
                        style: TextStyle(
                          fontSize: 11,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // DEVELOPER QUERY / SUPPORT DIALOG
  // ==========================================
  void _showDeveloperQueryDialog() {
    final subjectController = TextEditingController();
    final messageController = TextEditingController();
    final contactController = TextEditingController();
    String selectedCategory = 'Profile Issue';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _surfaceColor,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border.all(color: _borderColor, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: _shadowDark,
                    offset: const Offset(0, -6),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: _textSecondary.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Icon(Icons.help_center_rounded,
                            color: _accentColor, size: 26),
                        const SizedBox(width: 10),
                        Text(
                          'Contact OneRoom Developers',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Have an issue with your profile, community features, or need support? Write to us below.',
                      style: TextStyle(fontSize: 12.5, color: _textSecondary),
                    ),
                    const SizedBox(height: 18),

                    // Category Selector
                    Text(
                      'Query Type',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        'Profile Issue',
                        'Bug Report',
                        'Community Query',
                        'Feature Idea',
                      ].map((cat) {
                        final isSel = selectedCategory == cat;
                        return ChoiceChip(
                          label: Text(cat),
                          selected: isSel,
                          onSelected: (val) {
                            if (val) {
                              setDialogState(() => selectedCategory = cat);
                            }
                          },
                          selectedColor: _accentColor.withValues(alpha: 0.2),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                isSel ? FontWeight.bold : FontWeight.normal,
                            color: isSel ? _accentColor : _textSecondary,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // Subject
                    Text(
                      'Subject',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: subjectController,
                      style: TextStyle(color: _textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. Cannot update my name or gender badge',
                        hintStyle: TextStyle(
                            color: _textSecondary.withValues(alpha: 0.6)),
                        filled: true,
                        fillColor: _surfaceVariant,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Detailed Message
                    Text(
                      'Describe your issue or query',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: messageController,
                      maxLines: 4,
                      style: TextStyle(color: _textPrimary),
                      decoration: InputDecoration(
                        hintText:
                            'Tell us what happened or what you need assistance with...',
                        hintStyle: TextStyle(
                            color: _textSecondary.withValues(alpha: 0.6)),
                        filled: true,
                        fillColor: _surfaceVariant,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Optional Contact Info
                    Text(
                      'Contact Info (Optional)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: contactController,
                      style: TextStyle(color: _textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Email or phone for follow-up (optional)',
                        hintStyle: TextStyle(
                            color: _textSecondary.withValues(alpha: 0.6)),
                        filled: true,
                        fillColor: _surfaceVariant,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: _borderColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final subj = subjectController.text.trim();
                                final msg = messageController.text.trim();
                                if (subj.isEmpty || msg.length < 5) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Please enter a subject and at least 5 characters description'),
                                    ),
                                  );
                                  return;
                                }

                                setDialogState(() => isSubmitting = true);
                                final messenger = ScaffoldMessenger.of(context);
                                final nav = Navigator.of(ctx);
                                try {
                                  await _communityService.submitDeveloperQuery(
                                    uid: _currentProfile.uid,
                                    userName: _currentProfile.displayName,
                                    category: selectedCategory,
                                    subject: subj,
                                    message: msg,
                                    contact: contactController.text.trim(),
                                  );
                                  nav.pop();
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          '✅ Query sent to OneRoom developers! We will review it shortly.'),
                                    ),
                                  );
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                        content: Text('Failed to submit: $e')),
                                  );
                                } finally {
                                  if (mounted) {
                                    setDialogState(() => isSubmitting = false);
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accentColor,
                          foregroundColor: Colors.white,
                          elevation: 3,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Send to Developers',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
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

  // ==========================================
  // USER ACTION SHEET (SEND FRIEND REQUEST)
  // ==========================================
  void _showUserActionSheet({
    required String uid,
    required String name,
    required String gender,
    String? avatar,
    String? targetRole,
  }) {
    if (uid == _currentProfile.uid) return;

    final Future<CommunityRole> targetRoleFuture = targetRole != null
        ? Future.value(parseCommunityRole(targetRole))
        : _communityService.getProfile(uid).then(
            (p) => parseCommunityRole(p?.role),
          );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24.0),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          border: Border.all(color: _borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: _shadowDark,
              offset: const Offset(0, -6),
              blurRadius: 20,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildClayContainer(
              padding: const EdgeInsets.all(4),
              borderRadius: 40,
              child: _buildCommunityAvatar(
                avatarUrl: avatar,
                displayName: name,
                radius: 34,
                backgroundColor: _accentColor.withValues(alpha: 0.15),
                textColor: _accentColor,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(_getGenderBadge(gender),
                    style: const TextStyle(fontSize: 16)),
              ],
            ),
            FutureBuilder<CommunityRole>(
              initialData:
                  targetRole != null ? parseCommunityRole(targetRole) : null,
              future: targetRoleFuture,
              builder: (context, roleSnap) {
                final resolvedRole = roleSnap.data;
                if (resolvedRole == null ||
                    resolvedRole == CommunityRole.user) {
                  return const SizedBox.shrink();
                }
                final Color badgeColor = switch (resolvedRole) {
                  CommunityRole.creator => Colors.amber,
                  CommunityRole.admin => const Color(0xFF6366F1),
                  CommunityRole.moderator => const Color(0xFF10B981),
                  CommunityRole.user => _textSecondary,
                };
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      resolvedRole.badgeText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Text(
              '🔒 Phone and email are hidden for privacy',
              style: TextStyle(fontSize: 12, color: _textSecondary),
            ),
            const SizedBox(height: 20),
            FutureBuilder<RelationshipInfo>(
              future:
                  _communityService.getRelationshipInfo(_currentProfile.uid, uid),
              builder: (context, relSnap) {
                if (relSnap.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 48,
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }

                final rel = relSnap.data ??
                    const RelationshipInfo(state: RelationshipState.none);

                switch (rel.state) {
                  case RelationshipState.incomingPending:
                    final req = rel.incomingRequest!;
                    return Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                Navigator.pop(ctx);
                                await _communityService.respondToFriendRequest(
                                  request: req,
                                  currentUser: _currentProfile,
                                  accept: true,
                                );
                                messenger.showSnackBar(
                                  SnackBar(
                                      content: Text(
                                          '✅ You and $name are now connected!')),
                                );
                              },
                              icon: const Icon(Icons.check_circle_rounded),
                              label: const Text('Confirm Request'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              Navigator.pop(ctx);
                              await _communityService.respondToFriendRequest(
                                request: req,
                                currentUser: _currentProfile,
                                accept: false,
                              );
                              messenger.showSnackBar(
                                const SnackBar(
                                    content: Text('Request declined')),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              side: const BorderSide(color: Colors.redAccent),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text('Decline'),
                          ),
                        ),
                      ],
                    );

                  case RelationshipState.outgoingPending:
                    return SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(ctx);
                          if (rel.outgoingRequestId != null) {
                            await _communityService
                                .cancelSentRequest(rel.outgoingRequestId!);
                            messenger.showSnackBar(
                              const SnackBar(
                                  content: Text('Friend request cancelled')),
                            );
                          }
                        },
                        icon: const Icon(Icons.hourglass_top_rounded),
                        label: const Text('Request Sent (Tap to Cancel)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amber[700],
                          side: BorderSide(
                              color: Colors.amber.withValues(alpha: 0.6)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    );

                  case RelationshipState.connected:
                    return SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          final chat = rel.chatThread!;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DirectChatScreen(
                                chatId: chat.id,
                                currentUid: _currentProfile.uid,
                                otherUserName: name,
                                otherUserGender: gender,
                                otherUserAvatar: avatar,
                                otherUid: uid,
                                currentUserName: _currentProfile.displayName,
                                currentUserGender: _currentProfile.gender,
                                currentUserAvatar: _currentProfile.avatarUrl,
                                isDarkMode: _isDarkMode,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.chat_bubble_rounded),
                        label: const Text('Open Private Chat'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    );

                  case RelationshipState.blockedByMe:
                    return SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(ctx);
                          if (rel.chatThread != null) {
                            await _communityService.toggleBlockDirectChat(
                              chatId: rel.chatThread!.id,
                              currentUid: _currentProfile.uid,
                              block: false,
                            );
                            messenger.showSnackBar(
                              SnackBar(content: Text('✅ $name unblocked')),
                            );
                          }
                        },
                        icon: const Icon(Icons.lock_open_rounded),
                        label: const Text('Blocked (Tap to Unblock)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.orangeAccent,
                          side: const BorderSide(color: Colors.orangeAccent),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    );

                  case RelationshipState.blockedByOther:
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 14),
                      decoration: BoxDecoration(
                        color: _surfaceVariant,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _borderColor),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.block_rounded,
                              size: 18, color: _textSecondary),
                          const SizedBox(width: 8),
                          Text(
                            'Private chat & requests unavailable',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );

                  case RelationshipState.none:
                    return SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(this.context);
                          Navigator.pop(ctx);
                          final res = await _communityService.sendFriendRequest(
                            sender: _currentProfile,
                            toUid: uid,
                            toName: name,
                          );
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(content: Text(res)),
                            );
                          }
                        },
                        icon: const Icon(Icons.person_add_rounded),
                        label: const Text('Send Friend / Chat Request'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accentColor,
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    );
                }
              },
            ),

            // Any User: Hide / Unhide this user's messages (personal only)
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orangeAccent,
                  side: const BorderSide(
                      color: Colors.orangeAccent, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: Icon(
                  _hiddenUsers.containsKey(uid)
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  size: 18,
                ),
                label: Text(
                  _hiddenUsers.containsKey(uid)
                      ? 'Unhide User\'s Messages'
                      : 'Hide User\'s Messages',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (_hiddenUsers.containsKey(uid)) {
                    await _unhideUserLocally(uid);
                  } else {
                    await _hideUserLocally(uid, name);
                  }
                },
              ),
            ),

            // Staff Only: Block from Lounge Chat (respecting role hierarchy)
            if (_currentUserRole.isStaff)
              FutureBuilder<CommunityRole>(
                initialData: targetRole != null
                    ? parseCommunityRole(targetRole)
                    : null,
                future: targetRoleFuture,
                builder: (context, roleSnap) {
                  final resolvedRole = roleSnap.data;
                  if (resolvedRole == null ||
                      !_currentUserRole.canBlockRole(resolvedRole)) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(
                                color: Colors.redAccent, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.block_flipped, size: 18),
                          label: const Text('Block from Lounge Chat',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showBlockUserDialog(uid, name);
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),

            // Creator & Admin: Manage Role (strictly respecting role hierarchy)
            if (_currentUserRole == CommunityRole.creator ||
                _currentUserRole == CommunityRole.admin)
              FutureBuilder<CommunityRole>(
                initialData: targetRole != null
                    ? parseCommunityRole(targetRole)
                    : null,
                future: targetRoleFuture,
                builder: (context, roleSnap) {
                  final resolvedRole = roleSnap.data;
                  if (resolvedRole == null ||
                      !_currentUserRole.canManageRoleOf(resolvedRole)) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF6366F1),
                            side: const BorderSide(
                                color: Color(0xFF6366F1), width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.admin_panel_settings_rounded,
                              size: 18),
                          label: Text(
                            _currentUserRole == CommunityRole.creator
                                ? 'Manage Role (Developer)'
                                : 'Manage Role (Admin)',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final targetProf =
                                await _communityService.getProfile(uid);
                            if (targetProf != null && mounted) {
                              _showUserRoleManagementDialog(
                                uid,
                                name,
                                targetProf.role,
                                targetProf.moderationSuspended,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkAndShowCommunityTutorial() async {
    final uid = _currentProfile.uid.isNotEmpty ? _currentProfile.uid : 'guest';
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool('community_tutorial_seen_$uid') ?? false;
    if (!seen && mounted) {
      await Future.delayed(const Duration(milliseconds: 450));
      if (mounted) {
        setState(() => _showCommunityTutorial = true);
      }
    }
  }

  Future<void> _dismissCommunityTutorial() async {
    final uid = _currentProfile.uid.isNotEmpty ? _currentProfile.uid : 'guest';
    if (mounted) {
      setState(() => _showCommunityTutorial = false);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('community_tutorial_seen_$uid', true);
  }

  // ==========================================
  // BUILD MAIN SCREEN
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectionMode) {
          _clearSelection();
        }
      },
      child: Stack(
        children: [
          Scaffold(
        backgroundColor: _bgColor,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // WhatsApp-style Top Selection Action Bar OR Normal Top App Bar Header
              if (_isSelectionMode)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  color: _surfaceColor,
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_rounded,
                            color: _textPrimary, size: 22),
                        onPressed: _clearSelection,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${_selectedMessageIds.length}',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      if (_selectedMessageIds.length == 1)
                        IconButton(
                          tooltip: 'Reply',
                          icon: Icon(Icons.reply_rounded, color: _textPrimary),
                          onPressed: () {
                            final msg = _selectedMessages.first;
                            _clearSelection();
                            _startReply(msg);
                          },
                        ),
                      IconButton(
                        tooltip: 'Copy',
                        icon: Icon(Icons.copy_rounded, color: _textPrimary),
                        onPressed: _copySelectedMessages,
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: Colors.redAccent),
                        onPressed: _showWhatsAppDeleteDialog,
                      ),
                      IconButton(
                        tooltip: _areAllSelected ? 'Deselect all' : 'Select all',
                        icon: Icon(
                          Icons.select_all_rounded,
                          color: _areAllSelected ? _accentColor : _textPrimary,
                        ),
                        onPressed: _selectAllMessages,
                      ),
                      if (_selectedMessageIds.length == 1 &&
                          ((_selectedMessages.first.isDeleted &&
                                  _currentUserRole == CommunityRole.creator) ||
                              (_selectedMessages.first.senderUid !=
                                      _currentProfile.uid &&
                                  !_selectedMessages.first.isGhost)))
                        PopupMenuButton<String>(
                          icon: Icon(Icons.more_vert_rounded,
                              color: _textPrimary),
                          color: _surfaceColor,
                          onSelected: (value) {
                            final msg = _selectedMessages.first;
                            _clearSelection();
                            if (value == 'restore') {
                              _restoreMessage(msg);
                            } else if (value == 'hide_user') {
                              _hideUserLocally(msg.senderUid, msg.senderName);
                            } else if (value == 'block') {
                              _showBlockUserDialog(
                                  msg.senderUid, msg.senderName);
                            }
                          },
                          itemBuilder: (_) {
                            final msg = _selectedMessages.first;
                            return [
                              if (msg.isDeleted &&
                                  _currentUserRole == CommunityRole.creator)
                                const PopupMenuItem(
                                  value: 'restore',
                                  child: Row(
                                    children: [
                                      Icon(Icons.restore_rounded,
                                          color: Colors.amber, size: 18),
                                      SizedBox(width: 8),
                                      Text('Restore Message'),
                                    ],
                                  ),
                                ),
                              if (!msg.isGhost &&
                                  msg.senderUid != _currentProfile.uid)
                                PopupMenuItem(
                                  value: 'hide_user',
                                  child: Row(
                                    children: [
                                      const Icon(Icons.visibility_off_rounded,
                                          color: Colors.orangeAccent, size: 18),
                                      const SizedBox(width: 8),
                                      Text('Hide ${msg.senderName}'),
                                    ],
                                  ),
                                ),
                              if (_currentUserRole.canBlockRole(
                                      parseCommunityRole(_resolveLiveRole(
                                          msg.senderUid,
                                          fallback: msg.senderRole))) &&
                                  msg.senderUid != _currentProfile.uid)
                                const PopupMenuItem(
                                  value: 'block',
                                  child: Row(
                                    children: [
                                      Icon(Icons.block_flipped,
                                          color: Colors.redAccent, size: 18),
                                      SizedBox(width: 8),
                                      Text('Block User from Chat'),
                                    ],
                                  ),
                                ),
                            ];
                          },
                        ),
                    ],
                  ),
                )
              else
                // Top App Bar Header (Safely below status bar & notch)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 16, 8),
                  color: _surfaceColor,
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_ios_new_rounded,
                            color: _textPrimary, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'One Community',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _textPrimary,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),

                      // Dark Mode / Light Mode Moon-Sun Toggle (Light default, remembers selection)
                      IconButton(
                        key: _communityThemeKey,
                        tooltip: _isDarkMode
                            ? 'Switch to Light Mode'
                            : 'Switch to Dark Mode',
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (child, anim) =>
                              RotationTransition(
                            turns: anim,
                            child: ScaleTransition(scale: anim, child: child),
                          ),
                          child: Icon(
                            _isDarkMode
                                ? Icons.wb_sunny_rounded
                                : Icons.nightlight_round,
                            key: ValueKey<bool>(_isDarkMode),
                            color: _isDarkMode
                                ? Colors.amberAccent
                                : Colors.indigo[400],
                            size: 22,
                          ),
                        ),
                        onPressed: _toggleTheme,
                      ),
                      const SizedBox(width: 4),

                      // Profile & Help Icon Button
                      GestureDetector(
                        key: _communityProfileKey,
                        onTap: _showProfileAndHelpSheet,
                        child: _buildCommunityAvatar(
                          avatarUrl: _currentProfile.avatarUrl,
                          displayName: _currentProfile.displayName,
                          radius: 17,
                          backgroundColor: _accentColor.withValues(alpha: 0.2),
                          textColor: _accentColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),

            // Claymorphic Tab Bar Track
            Container(
              color: _surfaceColor,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                height: 48,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _surfaceVariant,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _borderColor, width: 1),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: _isDarkMode ? Colors.white : _accentColor,
                  unselectedLabelColor: _textSecondary,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: _isDarkMode ? _accentColor : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: _shadowDark,
                        offset: const Offset(1, 2),
                        blurRadius: 5,
                      ),
                    ],
                  ),
                  dividerColor: Colors.transparent,
                  tabs: [
                    Tab(
                      key: _communityTabChatKey,
                      child: StreamBuilder<List<CommunityMessage>>(
                        stream: _communityService.streamPublicMessages(limit: 30),
                        builder: (context, snap) {
                          int unread = 0;
                          if (_tabController.index != 0 &&
                              _lastSeenPoolChatMs > 0) {
                            final msgs = snap.data ?? [];
                            for (final m in msgs) {
                              if (m.senderUid != _currentProfile.uid &&
                                  m.timestamp.millisecondsSinceEpoch >
                                      _lastSeenPoolChatMs) {
                                unread++;
                              }
                            }
                          }
                          return _buildTabWithBadge(
                            icon: Icons.forum_rounded,
                            label: 'Chat',
                            count: unread,
                          );
                        },
                      ),
                    ),
                    Tab(
                      key: _communityTabMarketKey,
                      child: StreamBuilder<int>(
                        stream: _communityService
                            .streamTotalUnreadDirectChatsCount(
                          _currentProfile.uid,
                          isMarket: true,
                        ),
                        builder: (context, snap) => _buildTabWithBadge(
                          icon: Icons.shopping_bag_rounded,
                          label: 'Market',
                          count: snap.data ?? 0,
                        ),
                      ),
                    ),
                    Tab(
                      key: _communityTabFriendsKey,
                      child: StreamBuilder<int>(
                        stream: _communityService
                            .streamTotalUnreadDirectChatsCount(
                          _currentProfile.uid,
                          isMarket: false,
                        ),
                        builder: (context, snap) => _buildTabWithBadge(
                          icon: Icons.people_alt_rounded,
                          label: 'Friends',
                          count: snap.data ?? 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Compact Ghost Mode Strip (when Ghost Mode is active)
            if (_currentProfile.isGhostMode)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.amber.withValues(alpha: 0.35),
                      width: 0.6,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    const Text('👻', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Ghost: ${_currentProfile.ghostName ?? 'Anonymous'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: _textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _toggleGhostMode(false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Turn Off',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: _isDarkMode
                                ? Colors.amber[300]
                                : Colors.amber[900],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildLoungeChatTab(),
                  _buildFleaMarketTab(),
                  _buildFriendsTab(),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
          if (_showCommunityTutorial)
            DashboardTutorialOverlay(
              steps: [
                DashboardTutorialStep(
                  targetKey: _communityTabChatKey,
                  icon: Icons.forum_rounded,
                  title: 'Community Chat',
                  description:
                      'Chat openly with OneRoom roommates, reply to messages, or tap any user to connect privately.',
                  borderRadius: 20,
                ),
                DashboardTutorialStep(
                  targetKey: _communityTabMarketKey,
                  icon: Icons.shopping_bag_rounded,
                  title: 'Flea Market',
                  description:
                      'Buy & sell furniture, appliances, and room essentials nearby. Filter by price, distance, or saved items.',
                  borderRadius: 20,
                ),
                DashboardTutorialStep(
                  targetKey: _communityTabFriendsKey,
                  icon: Icons.people_alt_rounded,
                  title: 'Friends & Requests',
                  description:
                      'Manage friend requests and chat privately 1-on-1 with roommates you connect with.',
                  borderRadius: 20,
                ),
                if (_tabController.index == 0)
                  DashboardTutorialStep(
                    targetKey: _communityInputKey,
                    icon: Icons.send_rounded,
                    title: 'Join the Conversation',
                    description:
                        'Type here to share a message with the community or ask roommates for recommendations.',
                    borderRadius: 24,
                  ),
                DashboardTutorialStep(
                  targetKey: _communityThemeKey,
                  icon: Icons.nightlight_round,
                  title: 'Light & Dark Mode',
                  description:
                      'Switch between Light and Dark themes anytime for comfortable reading day or night.',
                  borderRadius: 18,
                ),
                DashboardTutorialStep(
                  targetKey: _communityProfileKey,
                  icon: Icons.person_outline_rounded,
                  title: 'Profile, Ghost Mode & Help',
                  description:
                      'Customize your community avatar, toggle anonymous Ghost Mode, or reach Community Help & Rules.',
                  borderRadius: 20,
                ),
              ],
              onComplete: _dismissCommunityTutorial,
              onSkip: _dismissCommunityTutorial,
            ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1: LOUNGE CHAT (PUBLIC)
  // Left for others, Right for my messages!
  // ==========================================
  Widget _buildLoungeChatTab() {
    return Column(
      children: [
        // Compact Single-Line Privacy Strip
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: _isDarkMode
                ? const Color(0xFF101010)
                : _accentColor.withValues(alpha: 0.07),
            border: Border(
              bottom: BorderSide(
                color: _isDarkMode
                    ? _borderColor
                    : _accentColor.withValues(alpha: 0.15),
                width: 0.6,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.shield_outlined,
                  size: 12,
                  color: _isDarkMode ? Colors.white60 : _accentColor),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Tap any roommate to connect privately',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: _isDarkMode ? Colors.white60 : _accentColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Message List (My chat on right, others on left)
        Expanded(
          child: StreamBuilder<List<CommunityMessage>>(
            stream: _communityService.streamPublicMessages(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final allMessages = snapshot.data ?? [];
              final messages = allMessages
                  .where((m) =>
                      !_deletedForMeMessageIds.contains(m.id) &&
                      (m.isGhost || !_hiddenUsers.containsKey(m.senderUid)))
                  .toList();
              _latestPublicMessages = messages;
              if (messages.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildClayContainer(
                        padding: const EdgeInsets.all(20),
                        borderRadius: 32,
                        child: Icon(Icons.forum_rounded,
                            size: 48, color: _textSecondary),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'One Community is quiet right now',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Say hello and start a conversation with roommates!',
                        style: TextStyle(
                          fontSize: 13,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                controller: _poolScrollController,
                reverse: true,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final msg = messages[index];
                  final isMe = msg.senderUid == _currentProfile.uid;

                  Widget messageBody;

                  if (isMe) {
                    // ===================================
                    // MY MESSAGE (RIGHT-ALIGNED)
                    // ===================================
                    messageBody = Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const SizedBox(width: 48), // Indent from left
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                      right: 4, bottom: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        msg.isGhost
                                            ? 'You (👻 ${msg.senderName})'
                                            : 'You',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: _textSecondary,
                                        ),
                                      ),
                                      if (!msg.isGhost)
                                        _buildRoleBadge(_currentUserRole.name),
                                    ],
                                  ),
                                ),
                                _SwipeToReplyMessage(
                                  enabled: !_isSelectionMode,
                                  accentColor: _accentColor,
                                  onReply: () => _startReply(msg),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: _isDarkMode
                                          ? [
                                              const Color(0xFF4F46E5),
                                              const Color(0xFF6366F1),
                                            ]
                                          : [
                                              const Color(0xFF4338CA),
                                              const Color(0xFF4F46E5),
                                            ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(18),
                                      topRight: Radius.circular(4),
                                      bottomLeft: Radius.circular(18),
                                      bottomRight: Radius.circular(18),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF4F46E5)
                                            .withValues(alpha: 0.3),
                                        offset: const Offset(1, 3),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Quoted Reply Preview
                                      if (msg.replyToText != null &&
                                          msg.replyToText!.isNotEmpty)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 6),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.22),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: const Border(
                                              left: BorderSide(
                                                color: Colors.white,
                                                width: 3.5,
                                              ),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                msg.replyToSender ?? 'Roomie',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                msg.replyToText!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.85),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (msg.isDeleted)
                                        _currentUserRole == CommunityRole.creator
                                            ? Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.red.withValues(alpha: 0.35),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: const Text('🚫 DELETED (Developer View)',
                                                        style: TextStyle(color: Colors.amberAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    msg.text,
                                                    style: const TextStyle(
                                                      fontSize: 13.5,
                                                      color: Colors.white70,
                                                      fontStyle: FontStyle.italic,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  InkWell(
                                                    onTap: () => _restoreMessage(msg),
                                                    child: const Text(
                                                      '🔄 Restore this message',
                                                      style: TextStyle(
                                                        color: Colors.amber,
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.bold,
                                                        decoration: TextDecoration.underline,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Text(
                                                '🚫 This message was deleted',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontStyle: FontStyle.italic,
                                                  color: Colors.white.withValues(alpha: 0.7),
                                                ),
                                              )
                                      else
                                        Text(
                                          msg.text,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            color: Colors.white,
                                            height: 1.3,
                                          ),
                                        ),
                                      const SizedBox(height: 3),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Text(
                                            DateFormat('hh:mm a')
                                                .format(msg.timestamp),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.white70,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.done_all_rounded,
                                            size: 14,
                                            color: Colors.white70,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Small my avatar
                          _buildCommunityAvatar(
                            avatarUrl: msg.isGhost
                                ? msg.senderAvatar
                                : _currentProfile.avatarUrl,
                            displayName: msg.isGhost
                                ? msg.senderName
                                : _currentProfile.displayName,
                            radius: 14,
                            backgroundColor:
                                _accentColor.withValues(alpha: 0.2),
                            textColor: _accentColor,
                            fontSize: 10.5,
                          ),
                        ],
                      ),
                    );
                  } else {
                    // ===================================
                    // OTHERS' MESSAGE (LEFT-ALIGNED)
                    // ===================================
                    messageBody = Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Avatar (Tap to send friend request, unless Ghost Mode)
                          GestureDetector(
                            onTap: msg.isGhost
                                ? () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            '👻 ${msg.senderName} is in Ghost Mode — identity, gender & role are hidden.'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                : () => _showUserActionSheet(
                                      uid: msg.senderUid,
                                      name: msg.senderName,
                                      gender: msg.senderGender,
                                      avatar: _resolveLiveAvatar(
                                        msg.senderUid,
                                        fallback: msg.senderAvatar,
                                        isGhost: msg.isGhost,
                                      ),
                                      targetRole: _resolveLiveRole(
                                          msg.senderUid,
                                          fallback: msg.senderRole),
                                    ),
                            child: _buildCommunityAvatar(
                              avatarUrl: _resolveLiveAvatar(
                                msg.senderUid,
                                fallback: msg.senderAvatar,
                                isGhost: msg.isGhost,
                              ),
                              displayName: msg.senderName,
                              radius: 17,
                              backgroundColor: _surfaceVariant,
                              textColor: _textPrimary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 10),

                          // Message Bubble (Tap anywhere to view profile & send request)
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                      left: 2, bottom: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          msg.isGhost
                                              ? '👻 ${msg.senderName}'
                                              : msg.senderName,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: _textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (!msg.isGhost) ...[
                                        const SizedBox(width: 4),
                                        Text(
                                          _getGenderBadge(msg.senderGender),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        _buildRoleBadge(_resolveLiveRole(
                                            msg.senderUid,
                                            fallback: msg.senderRole)),
                                      ],
                                    ],
                                  ),
                                ),
                                _SwipeToReplyMessage(
                                  enabled: !_isSelectionMode,
                                  accentColor: _accentColor,
                                  onReply: () => _startReply(msg),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: _surfaceColor,
                                    border: Border.all(
                                        color: _borderColor, width: 1.1),
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(4),
                                      topRight: Radius.circular(18),
                                      bottomLeft: Radius.circular(18),
                                      bottomRight: Radius.circular(18),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _shadowDark,
                                        offset: const Offset(1, 2),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Quoted Reply Preview
                                      if (msg.replyToText != null &&
                                          msg.replyToText!.isNotEmpty)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 6),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: _isDarkMode
                                                ? Colors.white
                                                    .withValues(alpha: 0.08)
                                                : const Color(0xFFF1F5F9),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border(
                                              left: BorderSide(
                                                color: _accentColor,
                                                width: 3.5,
                                              ),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                msg.replyToSender ?? 'Roomie',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: _accentColor,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                msg.replyToText!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: _textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (msg.isDeleted)
                                        _currentUserRole == CommunityRole.creator
                                            ? Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.red.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: const Text('🚫 DELETED (Developer View)',
                                                        style: TextStyle(color: Colors.deepOrange, fontSize: 10, fontWeight: FontWeight.bold)),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    msg.text,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      color: _textSecondary,
                                                      fontStyle: FontStyle.italic,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  InkWell(
                                                    onTap: () => _restoreMessage(msg),
                                                    child: const Text(
                                                      '🔄 Restore this message',
                                                      style: TextStyle(
                                                        color: Colors.amber,
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.bold,
                                                        decoration: TextDecoration.underline,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Text(
                                                '🚫 This message was deleted',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontStyle: FontStyle.italic,
                                                  color: _textSecondary,
                                                ),
                                              )
                                      else
                                        Text(
                                          msg.text,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            color: _textPrimary,
                                            height: 1.3,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 48), // Indent from right
                        ],
                      ),
                    );
                  }

                  final isSelected = _selectedMessageIds.contains(msg.id);
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onLongPress: () => _toggleMessageSelection(msg),
                    onTap: _isSelectionMode
                        ? () => _toggleMessageSelection(msg)
                        : (!isMe
                            ? (msg.isGhost
                                ? () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            '👻 ${msg.senderName} is in Ghost Mode — identity, gender & role are hidden.'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                : () => _showUserActionSheet(
                                      uid: msg.senderUid,
                                      name: msg.senderName,
                                      gender: msg.senderGender,
                                      avatar: _resolveLiveAvatar(
                                        msg.senderUid,
                                        fallback: msg.senderAvatar,
                                        isGhost: msg.isGhost,
                                      ),
                                      targetRole: _resolveLiveRole(
                                          msg.senderUid,
                                          fallback: msg.senderRole),
                                    ))
                            : null),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _accentColor.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: messageBody,
                    ),
                  );
                },
              );
            },
          ),
        ),

        // WhatsApp-style Reply Preview Bar
        if (_replyingTo != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: _surfaceColor,
              border: Border(
                top: BorderSide(color: _borderColor, width: 1),
                left: BorderSide(color: _accentColor, width: 4),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.reply_rounded, color: _accentColor, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Replying to ${_replyingTo!.senderUid == _currentProfile.uid ? "You" : _replyingTo!.senderName}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _accentColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _replyingTo!.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: _textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: _textSecondary),
                  onPressed: _cancelReply,
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                ),
              ],
            ),
          ),

        // Blocked User Banner OR Bottom Input Bar
        if (_activeBlock != null && _activeBlock!.isActive)
          SafeArea(
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5), width: 1.2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.block_flipped, color: Colors.redAccent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'You are restricted from sending messages',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.redAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Reason: ${_activeBlock!.reason}\nDuration: ${_activeBlock!.durationLabel}',
                    style: TextStyle(fontSize: 12, color: _textSecondary),
                  ),
                  const SizedBox(height: 10),
                  if (_activeBlock!.status == 'appealed')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.hourglass_top_rounded, color: Colors.orange, size: 16),
                          SizedBox(width: 6),
                          Text(
                            'Appeal under review (Staff replying)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      icon: const Icon(Icons.rate_review_rounded, size: 16),
                      label: const Text('Submit Appeal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                      onPressed: () => _showSubmitAppealDialog(_activeBlock!),
                    ),
                ],
              ),
            ),
          )
        else
        // Bottom Input Bar (Clean, Crisp, High Contrast - No Blurry White)
        SafeArea(
          child: Container(
            key: _communityInputKey,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _surfaceColor,
              border: Border(top: BorderSide(color: _borderColor, width: 1)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: _surfaceVariant,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _borderColor, width: 1.2),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _poolMsgController,
                      style: TextStyle(color: _textPrimary, fontSize: 14.5),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Share a message with the Community...',
                        hintStyle: TextStyle(
                          color: _textSecondary.withValues(alpha: 0.7),
                          fontSize: 14,
                        ),
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 12),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendPublicMessage(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _sendPublicMessage,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _accentColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _accentColor.withValues(alpha: 0.35),
                          offset: const Offset(1, 3),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: Center(
                      child: _isSendingPoolMsg
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded,
                              color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 2: FLEA MARKET (BUY & SELL)
  // ==========================================
  Widget _buildFleaMarketTab() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _accentColor,
        foregroundColor: Colors.white,
        elevation: 4,
        onPressed: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (ctx) => PostMarketItemSheet(
              userProfile: _currentProfile,
            ),
          );
        },
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text('Sell Item',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          // Search Bar + Side Filter Button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: _buildClayContainer(
                      borderRadius: 14,
                      depth: 2,
                      color: _surfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Center(
                        child: TextField(
                          controller: _marketSearchController,
                          onChanged: (val) =>
                              setState(() => _marketSearchQuery = val.trim()),
                          style: TextStyle(color: _textPrimary, fontSize: 13),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 8),
                            hintText: 'Search items, city, PIN...',
                            hintStyle: TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: _textSecondary,
                              size: 18,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            suffixIcon: _marketSearchQuery.isNotEmpty
                                ? IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 28,
                                      minHeight: 28,
                                    ),
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: _textSecondary,
                                    ),
                                    onPressed: () {
                                      _marketSearchController.clear();
                                      setState(() => _marketSearchQuery = '');
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      height: 42,
                      child: _buildClayContainer(
                        borderRadius: 14,
                        depth: _hasActiveMarketFilters ? 4 : 2,
                        color: _hasActiveMarketFilters
                            ? _accentColor.withValues(
                                alpha: _isDarkMode ? 0.35 : 0.16,
                              )
                            : _surfaceVariant,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        onTap: _showMarketFilterSheet,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              color: _hasActiveMarketFilters
                                  ? _accentColor
                                  : _textPrimary,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Filter',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _hasActiveMarketFilters
                                    ? _accentColor
                                    : _textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_hasActiveMarketFilters)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _accentColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _surfaceColor,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Items Grid
          Expanded(
            child: StreamBuilder<List<MarketItem>>(
              stream: _communityService.streamMarketItems(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allItems = snapshot.data ?? const <MarketItem>[];
                _userHasPostedMarketItem = allItems.any(
                  (item) => item.sellerUid == _currentProfile.uid,
                );

                var items = List<MarketItem>.from(allItems);
                if (_selectedCategory == 'Saved') {
                  items = items
                      .where((item) => _favoriteMarketIds.contains(item.id))
                      .toList();
                } else if (_selectedCategory != 'All') {
                  items = items
                      .where((item) => item.category == _selectedCategory)
                      .toList();
                }
                if (_onlyMyListings && _userHasPostedMarketItem) {
                  items = items
                      .where((item) => item.sellerUid == _currentProfile.uid)
                      .toList();
                }
                if (_selectedCondition != 'All') {
                  items = items
                      .where((item) => item.condition == _selectedCondition)
                      .toList();
                }
                if (_onlyAvailable) {
                  items = items
                      .where((item) =>
                          !item.isSoldOut && item.status == 'Available')
                      .toList();
                }
                if (_marketSearchQuery.isNotEmpty) {
                  final q = _marketSearchQuery.toLowerCase();
                  items = items.where((item) {
                    return item.title.toLowerCase().contains(q) ||
                        item.description.toLowerCase().contains(q) ||
                        item.city.toLowerCase().contains(q) ||
                        item.category.toLowerCase().contains(q);
                  }).toList();
                }

                if (_selectedSort == 'Price: Low to High') {
                  items.sort((a, b) => a.price.compareTo(b.price));
                } else if (_selectedSort == 'Price: High to Low') {
                  items.sort((a, b) => b.price.compareTo(a.price));
                } else if (_selectedSort == 'Nearest to Me') {
                  items.sort(
                    (a, b) =>
                        _nearestScore(a.city).compareTo(_nearestScore(b.city)),
                  );
                }
                if (items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          EmptyStateIllustration(
                            kind: EmptyStateKind.market,
                            size: 136,
                            accentColor: _accentColor,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No items listed in this category',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Moving flats or shifting rooms? Tap "Sell Item" to list used items.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: _textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.74,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _buildMarketItemCard(item);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasActiveMarketFilters =>
      _selectedCategory != 'All' ||
      _selectedCondition != 'All' ||
      _selectedSort != 'Newest' ||
      _onlyAvailable ||
      (_onlyMyListings && _userHasPostedMarketItem);

  Future<void> _loadMarketFavorites() async {
    final ids = await _communityService.getFavoriteMarketItemIds(
      _currentProfile.uid,
    );
    if (mounted) {
      setState(() => _favoriteMarketIds = ids);
    }
  }

  Future<void> _toggleMarketFavorite(String itemId) async {
    final isNowFav = await _communityService.toggleFavoriteMarketItem(
      _currentProfile.uid,
      itemId,
    );
    if (!mounted) return;
    setState(() {
      if (isNowFav) {
        _favoriteMarketIds.add(itemId);
      } else {
        _favoriteMarketIds.remove(itemId);
      }
    });
  }

  Future<void> _detectUserLocationForSort() async {
    if (_isDetectingNearest) return;
    setState(() => _isDetectingNearest = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      var pos = await Geolocator.getLastKnownPosition();
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      final placemarks = await Geocoding().placemarkFromCoordinates(
        pos.latitude,
        pos.longitude,
      );
      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        final pin = (p.postalCode ?? '').replaceAll(RegExp(r'\D'), '').trim();
        final city = (p.locality ?? p.subLocality ?? p.administrativeArea ?? '')
            .trim()
            .toLowerCase();
        setState(() {
          if (pin.isNotEmpty) _userPinHint = pin;
          if (city.isNotEmpty) _userCityHint = city;
        });
      }
    } catch (e) {
      debugPrint('Nearest sort location error: $e');
    } finally {
      if (mounted) setState(() => _isDetectingNearest = false);
    }
  }

  int _nearestScore(String itemCity) {
    final lower = itemCity.toLowerCase();
    if (_userPinHint != null &&
        _userPinHint!.isNotEmpty &&
        lower.contains(_userPinHint!)) {
      return 0;
    }
    if (_userCityHint != null &&
        _userCityHint!.isNotEmpty &&
        lower.contains(_userCityHint!)) {
      return 1;
    }
    final userPinNum = int.tryParse(_userPinHint ?? '');
    final itemPinMatch = RegExp(r'\b(\d{5,6})\b').firstMatch(lower);
    final itemPinNum = itemPinMatch != null
        ? int.tryParse(itemPinMatch.group(1)!)
        : null;
    if (userPinNum != null && itemPinNum != null) {
      return 10 + (userPinNum - itemPinNum).abs();
    }
    return 9999999;
  }

  void _showMarketFilterSheet() {
    var tempCategory = _selectedCategory;
    var tempCondition = _selectedCondition;
    var tempSort = _selectedSort;
    var tempOnlyAvailable = _onlyAvailable;
    var tempOnlyMyListings = _onlyMyListings;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Filter',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, __) {
        final drawerWidth =
            (MediaQuery.of(ctx).size.width * 0.80).clamp(260.0, 330.0);
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: StatefulBuilder(
              builder: (ctx, setSheetState) {
                Widget buildSectionTitle(String title) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Text(
                      title.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w800,
                        color: _textSecondary,
                      ),
                    ),
                  );
                }

                Widget buildOptionTile({
                  required String label,
                  required bool selected,
                  required VoidCallback onTap,
                  IconData? icon,
                  Color? iconColor,
                }) {
                  return InkWell(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      color: selected
                          ? _accentColor.withValues(alpha: 0.08)
                          : Colors.transparent,
                      child: Row(
                        children: [
                          if (icon != null) ...[
                            Icon(
                              icon,
                              size: 18,
                              color: iconColor ??
                                  (selected ? _accentColor : _textSecondary),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected ? _accentColor : _textPrimary,
                              ),
                            ),
                          ),
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 19,
                            color: selected
                                ? _accentColor
                                : _textSecondary.withValues(alpha: 0.5),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                IconData sortIcon(String opt) {
                  switch (opt) {
                    case 'Price: Low to High':
                      return Icons.arrow_upward_rounded;
                    case 'Price: High to Low':
                      return Icons.arrow_downward_rounded;
                    case 'Nearest to Me':
                      return Icons.near_me_outlined;
                    default:
                      return Icons.schedule_rounded;
                  }
                }

                return Container(
                  width: drawerWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(24),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 20,
                        offset: const Offset(-4, 0),
                      ),
                    ],
                  ),
                  child: Material(
                    color: _surfaceColor,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(24),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SafeArea(
                    child: Column(
                      children: [
                        // Header
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
                          child: Row(
                            children: [
                              Icon(Icons.tune_rounded, color: _accentColor),
                              const SizedBox(width: 8),
                              Text(
                                'Sort & Filter',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: _textPrimary,
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () {
                                  tempCategory = 'All';
                                  tempCondition = 'All';
                                  tempSort = 'Newest';
                                  tempOnlyAvailable = false;
                                  tempOnlyMyListings = false;
                                  setSheetState(() {});
                                  setState(() {
                                    _selectedCategory = tempCategory;
                                    _selectedCondition = tempCondition;
                                    _selectedSort = tempSort;
                                    _onlyAvailable = tempOnlyAvailable;
                                    _onlyMyListings = tempOnlyMyListings;
                                  });
                                },
                                child: const Text('Reset'),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: _textSecondary,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          color: _textSecondary.withValues(alpha: 0.15),
                        ),

                        // Scrollable List Sections
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.only(bottom: 16),
                            children: [
                              buildSectionTitle('Sort By'),
                              ..._marketSortOptions.map(
                                (opt) => buildOptionTile(
                                  label: opt,
                                  icon: sortIcon(opt),
                                  selected: tempSort == opt,
                                  onTap: () {
                                    setSheetState(() => tempSort = opt);
                                    setState(() => _selectedSort = opt);
                                    if (opt == 'Nearest to Me') {
                                      _detectUserLocationForSort();
                                    }
                                  },
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: _textSecondary.withValues(alpha: 0.12),
                              ),
                              buildSectionTitle('Category / Type'),
                              ..._categories.map(
                                (cat) => buildOptionTile(
                                  label: cat == 'Saved' ? 'Saved Favorites' : cat,
                                  icon: cat == 'Saved'
                                      ? Icons.favorite_rounded
                                      : Icons.category_outlined,
                                  iconColor: cat == 'Saved'
                                      ? Colors.redAccent
                                      : null,
                                  selected: tempCategory == cat,
                                  onTap: () {
                                    setSheetState(() => tempCategory = cat);
                                    setState(() => _selectedCategory = cat);
                                  },
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: _textSecondary.withValues(alpha: 0.12),
                              ),
                              buildSectionTitle('Condition'),
                              ..._marketConditions.map(
                                (cond) => buildOptionTile(
                                  label: cond,
                                  selected: tempCondition == cond,
                                  onTap: () {
                                    setSheetState(() => tempCondition = cond);
                                    setState(() => _selectedCondition = cond);
                                  },
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: _textSecondary.withValues(alpha: 0.12),
                              ),
                              SwitchListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                title: Text(
                                  'Available items only',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _textPrimary,
                                  ),
                                ),
                                value: tempOnlyAvailable,
                                activeThumbColor: _accentColor,
                                onChanged: (val) {
                                  setSheetState(() => tempOnlyAvailable = val);
                                  setState(() => _onlyAvailable = val);
                                },
                              ),
                              if (_userHasPostedMarketItem)
                                SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  title: Text(
                                    'My listings only',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Show only products posted by you',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: _textSecondary,
                                    ),
                                  ),
                                  value: tempOnlyMyListings,
                                  activeThumbColor: _accentColor,
                                  onChanged: (val) {
                                    setSheetState(
                                      () => tempOnlyMyListings = val,
                                    );
                                    setState(() => _onlyMyListings = val);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ),
                );
              },
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, __, child) {
        final offsetAnim = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic));
        return SlideTransition(position: offsetAnim, child: child);
      },
    );
  }

  static const ColorFilter _grayscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0,      0,      0,      1, 0,
  ]);

  Widget _buildMarketItemCard(MarketItem item) {
    final isFav = _favoriteMarketIds.contains(item.id);
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MarketItemDetailScreen(
              item: item,
              currentProfile: _currentProfile,
              initialIsFavorite: isFav,
              onFavoriteChanged: (nextFav) {
                if (!mounted) return;
                setState(() {
                  if (nextFav) {
                    _favoriteMarketIds.add(item.id);
                  } else {
                    _favoriteMarketIds.remove(item.id);
                  }
                });
              },
              onChatWithSeller: () => _openMarketSellerChat(item),
              onShowBuyerChats: () => _showMarketBuyerChatsSheet(item),
            ),
          ),
        );
      },
      child: _buildClayContainer(
        borderRadius: 18,
        depth: 4,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image / Placeholder + Edit badge for owner
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColorFiltered(
                  colorFilter: item.isSoldOut
                      ? _grayscaleFilter
                      : const ColorFilter.mode(
                          Colors.transparent,
                          BlendMode.dst,
                        ),
                  child: ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(18)),
                    child: Container(
                      color: _surfaceVariant,
                      width: double.infinity,
                      child: item.allImages.length > 1
                          ? _MarketCardImageSlider(images: item.allImages)
                          : (item.imageUrl != null
                                ? SafeWebImage(
                                    item.imageUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Center(
                                      child: Icon(Icons.broken_image_rounded),
                                    ),
                                  )
                                : Center(
                                    child: Icon(
                                      Icons.weekend_rounded,
                                      size: 38,
                                      color: _textSecondary,
                                    ),
                                  )),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: GestureDetector(
                    onTap: () => _toggleMarketFavorite(item.id),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isFav
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 15,
                        color: isFav ? Colors.redAccent : Colors.white,
                      ),
                    ),
                  ),
                ),
                if (item.status != 'Available')
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: item.status == 'Sold Out'
                            ? Colors.redAccent.withValues(alpha: 0.9)
                            : Colors.orange.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.status,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (item.sellerUid == _currentProfile.uid)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => PostMarketItemSheet(
                            userProfile: _currentProfile,
                            existingItem: item,
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Edit',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(10.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        '₹${item.price.toStringAsFixed(0)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.condition,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on, size: 11, color: _textSecondary),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        item.city,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Contact Seller / Seller Buyer Chats
                SizedBox(
                  width: double.infinity,
                  height: 32,
                  child: StreamBuilder<int>(
                    stream: _communityService.streamUnreadForMarketItem(
                      itemId: item.id,
                      uid: _currentProfile.uid,
                    ),
                    builder: (context, unreadSnap) {
                      final unread = unreadSnap.data ?? 0;
                      if (item.sellerUid == _currentProfile.uid) {
                        return OutlinedButton(
                          onPressed: () => _showMarketBuyerChatsSheet(item),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _accentColor,
                            side: BorderSide(color: _accentColor),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.forum_outlined, size: 14),
                              const SizedBox(width: 4),
                              const Flexible(
                                child: Text(
                                  'Buyer Chats',
                                  style: TextStyle(fontSize: 11.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (unread > 0) ...[
                                const SizedBox(width: 5),
                                _buildUnreadPill(unread),
                              ],
                            ],
                          ),
                        );
                      }
                      return ElevatedButton(
                        onPressed: () => _openMarketSellerChat(item),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accentColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Flexible(
                              child: Text(
                                'Chat with Seller',
                                style: TextStyle(fontSize: 11.5),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (unread > 0) ...[
                              const SizedBox(width: 5),
                              _buildUnreadPill(unread),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildUnreadPill(int count) {
    final label = count > 99 ? '99+' : '$count';
    return Container(
      height: 18,
      constraints: const BoxConstraints(minWidth: 18, maxHeight: 18),
      padding: EdgeInsets.symmetric(horizontal: count > 9 ? 5 : 4),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444),
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          height: 1.0,
        ),
      ),
    );
  }

  Widget _buildTabWithBadge({
    required IconData icon,
    required String label,
    required int count,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
        if (count > 0) ...[
          const SizedBox(width: 5),
          _buildUnreadPill(count),
        ],
      ],
    );
  }

  Future<void> _openMarketSellerChat(MarketItem item) async {
    try {
      final chatId = await _communityService.getOrCreateMarketChat(
        item: item,
        buyer: _currentProfile,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DirectChatScreen(
            chatId: chatId,
            currentUid: _currentProfile.uid,
            otherUserName: item.sellerName,
            otherUserGender: item.sellerGender,
            otherUserAvatar: item.sellerAvatar,
            otherUid: item.sellerUid,
            currentUserName: _currentProfile.displayName,
            currentUserGender: _currentProfile.gender,
            currentUserAvatar: _currentProfile.avatarUrl,
            isDarkMode: _isDarkMode,
            marketItem: item,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open seller chat: $e')),
      );
    }
  }

  void _showMarketBuyerChatsSheet(MarketItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Buyer Chats • ${item.title}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<DirectChatThread>>(
                stream: _communityService.streamMarketChatsForItem(
                  itemId: item.id,
                  uid: _currentProfile.uid,
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final chats = snapshot.data ?? [];
                  if (chats.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'No buyer messages yet.',
                          style: TextStyle(color: _textSecondary),
                        ),
                      ),
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: chats.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final thread = chats[index];
                        final buyerUid = thread.memberUids.firstWhere(
                          (u) => u != _currentProfile.uid,
                          orElse: () => '',
                        );
                        final buyerName =
                            thread.getOtherUserName(_currentProfile.uid);
                        final buyerGender =
                            thread.getOtherUserGender(_currentProfile.uid);
                        final buyerAvatar =
                            thread.getOtherUserAvatar(_currentProfile.uid);
                        return StreamBuilder<int>(
                          stream: _communityService.streamDirectChatUnreadCount(
                            thread.id,
                            _currentProfile.uid,
                          ),
                          builder: (context, unreadSnap) {
                            final unread = unreadSnap.data ?? 0;
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    _accentColor.withValues(alpha: 0.14),
                                backgroundImage: buyerAvatar != null
                                    ? cachedImageProvider(buyerAvatar)
                                    : null,
                                child: buyerAvatar == null
                                    ? Text(
                                        buyerName.isNotEmpty
                                            ? buyerName[0].toUpperCase()
                                            : 'B',
                                        style: TextStyle(
                                          color: _accentColor,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      )
                                    : null,
                              ),
                              title: Text(
                                buyerName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: _textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                thread.lastMessage,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: unread > 0
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: unread > 0
                                      ? _textPrimary
                                      : _textSecondary,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (unread > 0) ...[
                                    _buildUnreadPill(unread),
                                    const SizedBox(width: 6),
                                  ],
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: _textSecondary,
                                  ),
                                ],
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DirectChatScreen(
                                      chatId: thread.id,
                                      currentUid: _currentProfile.uid,
                                      otherUserName: buyerName,
                                      otherUserGender: buyerGender,
                                      otherUserAvatar: buyerAvatar,
                                      otherUid: buyerUid,
                                      currentUserName:
                                          _currentProfile.displayName,
                                      currentUserGender: _currentProfile.gender,
                                      currentUserAvatar:
                                          _currentProfile.avatarUrl,
                                      isDarkMode: _isDarkMode,
                                      marketItem: item,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 3: FRIENDS & DIRECT CHATS
  // ==========================================
  Widget _buildFriendsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Compact Connection Requests Row (opens dedicated Received & Sent Requests page)
        StreamBuilder<List<FriendRequest>>(
          stream:
              _communityService.streamIncomingRequests(_currentProfile.uid),
          builder: (context, snapshot) {
            final pendingRequests = snapshot.data ?? [];
            final pendingCount = pendingRequests.length;

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildClayContainer(
                borderRadius: 18,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _ConnectionRequestsScreen(
                        currentProfile: _currentProfile,
                        communityService: _communityService,
                        isDarkMode: _isDarkMode,
                      ),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.person_add_alt_1_rounded,
                          color: Colors.amber, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Connection Requests',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: pendingCount > 0
                            ? Colors.amber
                            : _surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              pendingCount > 0 ? Colors.amber : _borderColor,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        '$pendingCount',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: pendingCount > 0
                              ? Colors.black
                              : _textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: _textSecondary),
                  ],
                ),
              ),
            );
          },
        ),

        // Direct Chats Section
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _accentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.chat_bubble_outline_rounded,
                  color: _accentColor, size: 18),
            ),
            const SizedBox(width: 10),
            Text(
              'Private Chats (1-on-1)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        StreamBuilder<List<DirectChatThread>>(
          stream: _communityService.streamDirectChats(_currentProfile.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final chats = snapshot.data ?? [];
            for (final chat in chats) {
              if (chat.lastSenderUid.isNotEmpty &&
                  chat.lastSenderUid != _currentProfile.uid) {
                final sig =
                    '${chat.id}:${chat.lastMessageTime.millisecondsSinceEpoch}';
                if (_deliveredChatSignatures.add(sig)) {
                  Future.microtask(
                    () => _communityService.markIncomingChatDelivered(
                      chatId: chat.id,
                      currentUid: _currentProfile.uid,
                    ),
                  );
                }
              }
            }
            if (chats.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36.0),
                  child: Column(
                    children: [
                      EmptyStateIllustration(
                        kind: EmptyStateKind.chat,
                        size: 130,
                        accentColor: _accentColor,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No private conversations yet',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Connect with roommates from Community or Market to chat here privately!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: chats.map((chat) {
                final otherName =
                    chat.getOtherUserName(_currentProfile.uid);
                final otherGender =
                    chat.getOtherUserGender(_currentProfile.uid);
                final otherAvatar =
                    chat.getOtherUserAvatar(_currentProfile.uid);
                final otherUid =
                    chat.getOtherUserId(_currentProfile.uid);

                final isBlockedByMe = chat.isBlockedBy(_currentProfile.uid);

                return Dismissible(
                  key: ValueKey('friend_swipe_${chat.id}'),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) async {
                    _showFriendSwipeActionsSheet(
                      chat: chat,
                      otherUid: otherUid,
                      otherName: otherName,
                    );
                    return false;
                  },
                  background: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.centerRight,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.block_rounded,
                            color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Block / Unfriend',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  child: _buildClayContainer(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    borderRadius: 18,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DirectChatScreen(
                            chatId: chat.id,
                            currentUid: _currentProfile.uid,
                            otherUserName: otherName,
                            otherUserGender: otherGender,
                            otherUserAvatar: otherAvatar,
                            otherUid: otherUid,
                            currentUserName: _currentProfile.displayName,
                            currentUserGender: _currentProfile.gender,
                            currentUserAvatar: _currentProfile.avatarUrl,
                            isDarkMode: _isDarkMode,
                          ),
                        ),
                      ).then((_) => _loadThemePreference());
                    },
                    child: StreamBuilder<int>(
                      stream: _communityService.streamDirectChatUnreadCount(
                        chat.id,
                        _currentProfile.uid,
                      ),
                      builder: (context, unreadSnap) {
                        final unreadCount = unreadSnap.data ?? 0;
                        return Row(
                          children: [
                            _buildCommunityAvatar(
                              avatarUrl: otherAvatar,
                              displayName: otherName,
                              radius: 22,
                              backgroundColor:
                                  _accentColor.withValues(alpha: 0.18),
                              textColor: _accentColor,
                              fontSize: 16,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          otherName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14.5,
                                            color: _textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(_getGenderBadge(otherGender)),
                                      if (isBlockedByMe) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.redAccent
                                                .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'Blocked',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    chat.lastMessage,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: unreadCount > 0
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: unreadCount > 0
                                          ? _textPrimary
                                          : _textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (unreadCount > 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                constraints: const BoxConstraints(minWidth: 22),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _accentColor,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  unreadCount > 99 ? '99+' : '$unreadCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded,
                                color: _textSecondary),
                          ],
                        );
                      },
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  void _showFriendSwipeActionsSheet({
    required DirectChatThread chat,
    required String otherUid,
    required String otherName,
  }) {
    final isBlockedByMe = chat.isBlockedBy(_currentProfile.uid);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: _borderColor, width: 1.2),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _borderColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                otherName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage your connection with this roommate',
                style: TextStyle(fontSize: 12.5, color: _textSecondary),
              ),
              const SizedBox(height: 14),
              _buildContextActionTile(
                icon: isBlockedByMe
                    ? Icons.lock_open_rounded
                    : Icons.block_flipped,
                color: isBlockedByMe ? Colors.green : Colors.orangeAccent,
                title: isBlockedByMe
                    ? 'Unblock $otherName'
                    : 'Block $otherName',
                subtitle: isBlockedByMe
                    ? 'Allow private messages between you again'
                    : 'Stop receiving or sending private messages',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(sheetCtx);
                  await _communityService.toggleBlockDirectChat(
                    chatId: chat.id,
                    currentUid: _currentProfile.uid,
                    block: !isBlockedByMe,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        isBlockedByMe
                            ? '🔓 Unblocked $otherName'
                            : '🚫 Blocked $otherName',
                      ),
                    ),
                  );
                },
              ),
              _buildContextActionTile(
                icon: Icons.person_remove_rounded,
                color: Colors.redAccent,
                title: 'Unfriend $otherName',
                subtitle: 'Remove from your Friends list & private chats',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  showDialog(
                    context: context,
                    builder: (dialogCtx) => AlertDialog(
                      backgroundColor: _surfaceColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: _borderColor),
                      ),
                      title: Text(
                        'Unfriend $otherName?',
                        style: TextStyle(
                          color: _textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      content: Text(
                        '$otherName will be removed from your Friends list. You can send a new friend request later if you change your mind.',
                        style: TextStyle(color: _textSecondary, fontSize: 13.5),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: Text('Cancel',
                              style: TextStyle(color: _textSecondary)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            Navigator.pop(dialogCtx);
                            await _communityService.unfriendDirectChat(
                              chatId: chat.id,
                              currentUid: _currentProfile.uid,
                              otherUid: otherUid,
                            );
                            messenger.showSnackBar(
                              SnackBar(
                                content:
                                    Text('👋 Unfriended $otherName'),
                              ),
                            );
                          },
                          child: const Text(
                            'Unfriend',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// CONNECTION REQUESTS SCREEN (RECEIVED & SENT)
// ============================================================================
class _ConnectionRequestsScreen extends StatefulWidget {
  final CommunityProfile currentProfile;
  final CommunityService communityService;
  final bool isDarkMode;

  const _ConnectionRequestsScreen({
    required this.currentProfile,
    required this.communityService,
    required this.isDarkMode,
  });

  @override
  State<_ConnectionRequestsScreen> createState() =>
      _ConnectionRequestsScreenState();
}

class _ConnectionRequestsScreenState extends State<_ConnectionRequestsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  Color get _bgColor =>
      widget.isDarkMode ? const Color(0xFF000000) : const Color(0xFFF8FAFC);
  Color get _surfaceColor =>
      widget.isDarkMode ? const Color(0xFF101010) : const Color(0xFFFFFFFF);
  Color get _surfaceVariant =>
      widget.isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFF1F5F9);
  Color get _borderColor =>
      widget.isDarkMode ? const Color(0xFF262626) : const Color(0xFFE2E8F0);
  Color get _textPrimary =>
      widget.isDarkMode ? const Color(0xFFFFFFFF) : const Color(0xFF0F172A);
  Color get _textSecondary =>
      widget.isDarkMode ? const Color(0xFF9E9E9E) : const Color(0xFF64748B);
  Color get _accentColor =>
      widget.isDarkMode ? const Color(0xFF6366F1) : const Color(0xFF4F46E5);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Widget _buildStatusPill(String status) {
    Color color;
    String label;
    switch (status.toLowerCase()) {
      case 'accepted':
        color = Colors.green;
        label = 'Accepted';
        break;
      case 'declined':
        color = Colors.redAccent;
        label = 'Declined';
        break;
      default:
        color = Colors.amber;
        label = 'Pending';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildAvatar(String? avatarUrl, String name) {
    final initial =
        name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'R';
    Widget fallback() => Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _accentColor.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: _accentColor,
            ),
          ),
        );

    if (avatarUrl == null || avatarUrl.trim().isEmpty) return fallback();
    return ClipOval(
      child: SafeWebImage(
        avatarUrl.trim(),
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
        loadingBuilder: (_, child, progress) => fallback(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: _textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Connection Requests',
          style: TextStyle(
            color: _textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: _accentColor,
              unselectedLabelColor: _textSecondary,
              indicatorColor: _accentColor,
              indicatorWeight: 2.5,
              labelStyle:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              tabs: const [
                Tab(text: 'Received'),
                Tab(text: 'Sent'),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildReceivedTab(),
          _buildSentTab(),
        ],
      ),
    );
  }

  Widget _buildReceivedTab() {
    return StreamBuilder<List<FriendRequest>>(
      stream: widget.communityService
          .streamAllIncomingRequests(widget.currentProfile.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final requests = snapshot.data ?? [];
        final pendingCount =
            requests.where((r) => r.status == 'pending').length;
        final acceptedCount =
            requests.where((r) => r.status == 'accepted').length;

        if (requests.isEmpty) {
          return Center(
            child: Text(
              'No received requests yet',
              style: TextStyle(color: _textSecondary, fontSize: 14),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _surfaceVariant,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text(
                    'Total: ${requests.length}',
                    style: TextStyle(
                        color: _textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                  Text(
                    'Pending: $pendingCount',
                    style: const TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                  Text(
                    'Accepted: $acceptedCount',
                    style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                ],
              ),
            ),
            ...requests.map((req) {
              final isPending = req.status == 'pending';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _borderColor),
                ),
                child: Row(
                  children: [
                    _buildAvatar(req.fromAvatar, req.fromName),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.fromName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                              color: _textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('dd MMM yyyy, hh:mm a')
                                .format(req.timestamp),
                            style:
                                TextStyle(fontSize: 11.5, color: _textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (isPending)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.check_circle_rounded,
                                color: Colors.green, size: 28),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              await widget.communityService
                                  .respondToFriendRequest(
                                request: req,
                                currentUser: widget.currentProfile,
                                accept: true,
                              );
                              await widget.communityService
                                  .syncAcceptedConnections(
                                      widget.currentProfile);
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        '🎉 Connected with ${req.fromName}!'),
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.cancel_rounded,
                                color: Colors.redAccent, size: 28),
                            onPressed: () async {
                              await widget.communityService
                                  .respondToFriendRequest(
                                request: req,
                                currentUser: widget.currentProfile,
                                accept: false,
                              );
                            },
                          ),
                        ],
                      )
                    else
                      _buildStatusPill(req.status),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildSentTab() {
    return StreamBuilder<List<FriendRequest>>(
      stream:
          widget.communityService.streamSentRequests(widget.currentProfile.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final requests = snapshot.data ?? [];
        final pendingCount =
            requests.where((r) => r.status == 'pending').length;
        final acceptedCount =
            requests.where((r) => r.status == 'accepted').length;

        if (requests.isEmpty) {
          return Center(
            child: Text(
              'You haven\'t sent any connection requests yet',
              style: TextStyle(color: _textSecondary, fontSize: 14),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _surfaceVariant,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text(
                    'Sent: ${requests.length}',
                    style: TextStyle(
                        color: _textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                  Text(
                    'Pending: $pendingCount',
                    style: const TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                  Text(
                    'Accepted: $acceptedCount',
                    style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5),
                  ),
                ],
              ),
            ),
            ...requests.map((req) {
              final isPending = req.status == 'pending';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _borderColor),
                ),
                child: Row(
                  children: [
                    _buildAvatar(null, req.toName),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.toName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                              color: _textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('dd MMM yyyy, hh:mm a')
                                .format(req.timestamp),
                            style:
                                TextStyle(fontSize: 11.5, color: _textSecondary),
                          ),
                        ],
                      ),
                    ),
                    _buildStatusPill(req.status),
                    if (isPending) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Cancel request',
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.redAccent, size: 20),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await widget.communityService
                              .cancelSentRequest(req.id);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                  'Cancelled request to ${req.toName}'),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _SwipeToReplyMessage extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final Color accentColor;
  final VoidCallback onReply;

  const _SwipeToReplyMessage({
    required this.child,
    required this.enabled,
    required this.accentColor,
    required this.onReply,
  });

  @override
  State<_SwipeToReplyMessage> createState() => _SwipeToReplyMessageState();
}

class _SwipeToReplyMessageState extends State<_SwipeToReplyMessage> {
  double _dragOffset = 0.0;
  bool _triggered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) {
        _triggered = false;
      },
      onHorizontalDragUpdate: (details) {
        final next = (_dragOffset + details.delta.dx).clamp(0.0, 68.0);
        if (next >= 46.0 && !_triggered) {
          _triggered = true;
          HapticFeedback.lightImpact();
        }
        if (next != _dragOffset) {
          setState(() => _dragOffset = next);
        }
      },
      onHorizontalDragEnd: (_) {
        if (_triggered) {
          widget.onReply();
        }
        setState(() {
          _dragOffset = 0.0;
          _triggered = false;
        });
      },
      onHorizontalDragCancel: () {
        if (_dragOffset != 0.0) {
          setState(() {
            _dragOffset = 0.0;
            _triggered = false;
          });
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 6.0)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Opacity(
                opacity: (_dragOffset / 46.0).clamp(0.0, 1.0),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.reply_rounded,
                    color: widget.accentColor,
                    size: 18,
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: _dragOffset == 0.0
                ? const Duration(milliseconds: 160)
                : Duration.zero,
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(_dragOffset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _MarketCardImageSlider extends StatefulWidget {
  final List<String> images;

  const _MarketCardImageSlider({required this.images});

  @override
  State<_MarketCardImageSlider> createState() => _MarketCardImageSliderState();
}

class _MarketCardImageSliderState extends State<_MarketCardImageSlider> {
  int _activePage = 0;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: widget.images.length,
          onPageChanged: (idx) => setState(() => _activePage = idx),
          itemBuilder: (_, idx) => SafeWebImage(
            widget.images[idx],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.broken_image_rounded),
            ),
          ),
        ),
        Positioned(
          bottom: 8,
          right: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.photo_library_rounded,
                  size: 11,
                  color: Colors.white,
                ),
                const SizedBox(width: 3),
                Text(
                  '${_activePage + 1}/${widget.images.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


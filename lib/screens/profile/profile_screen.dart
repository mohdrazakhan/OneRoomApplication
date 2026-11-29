// lib/screens/profile/profile_screen.dart
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';
import '../../services/subscription_service.dart';
import '../../models/user_profile.dart';
import 'edit_profile_dialogs.dart';
import 'change_password_dialog.dart';
import 'about_screen.dart';
import 'support_screen.dart';
import '../../widgets/safe_web_image.dart';
import '../../widgets/premium_avatar_wrapper.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Unified minimal clay + glass palette
  static const Color _canvasBg = Color(0xFFF2F5FA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFEEF2FA);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentSoft = Color(0xFFECEBFF);
  static const Color _textPrimary = Color(0xFF1F2433);
  static const Color _textSecondary = Color(0xFF667085);
  static const Color _shadowDark = Color(0xFFD5DCEB);

  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;

  BoxDecoration _clayDecoration({
    Color color = _claySurface,
    double radius = 22,
    bool subtle = false,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.9),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: subtle ? 0.8 : 0.95),
          offset: Offset(subtle ? -3 : -5, subtle ? -3 : -5),
          blurRadius: subtle ? 8 : 14,
        ),
        BoxShadow(
          color: _shadowDark.withValues(alpha: subtle ? 0.45 : 0.65),
          offset: Offset(subtle ? 3 : 5, subtle ? 3 : 5),
          blurRadius: subtle ? 10 : 16,
        ),
      ],
    );
  }

  Future<void> _pickAndUploadImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (image == null) return;
      if (!mounted) return;

      setState(() => _isUploading = true);

      final authProvider = context.read<AuthProvider>();
      await authProvider.uploadProfilePhoto(image);

      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _removeProfilePhoto() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Photo'),
        content: const Text(
          'Are you sure you want to remove your profile photo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      setState(() => _isUploading = true);

      final authProvider = context.read<AuthProvider>();
      await authProvider.removeProfilePhoto();

      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo removed!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showPhotoOptions(bool hasPhoto) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _claySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: _accent,
                ),
                title: Text(hasPhoto ? 'Change Photo' : 'Add Photo'),
                onTap: () {
                  Navigator.pop(context);
                  _pickAndUploadImage();
                },
              ),
              if (hasPhoto)
                ListTile(
                  leading: const Icon(Icons.delete_rounded, color: Colors.red),
                  title: const Text(
                    'Remove Photo',
                    style: TextStyle(color: Colors.red),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _removeProfilePhoto();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final profile = authProvider.profile;

    if (profile == null) {
      return Scaffold(
        backgroundColor: _canvasBg,
        appBar: AppBar(
          backgroundColor: _canvasBg,
          elevation: 0,
          foregroundColor: _textPrimary,
          title: const Text('Profile'),
        ),
        body: const Center(child: Text('No profile data')),
      );
    }

    return Scaffold(
      backgroundColor: _canvasBg,
      appBar: AppBar(
        backgroundColor: _canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: _textPrimary,
        title: const Text(
          'Profile',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _buildGlassHeroCard(context, profile),
          const SizedBox(height: 18),
          _buildProfileSection(context, profile),
          const SizedBox(height: 16),
          _buildSubscriptionSection(context),
          const SizedBox(height: 16),
          _buildPersonalInfoSection(context, profile),
          const SizedBox(height: 16),
          _buildNotificationSection(context, profile),
          const SizedBox(height: 16),
          _buildSecuritySection(context),
          const SizedBox(height: 16),
          _buildSupportSection(context),
          const SizedBox(height: 24),
          _buildSignOutButton(context),
        ],
      ),
    );
  }

  Widget _buildGlassHeroCard(BuildContext context, UserProfile profile) {
    return Container(
      decoration: _clayDecoration(radius: 28),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Soft minimal ambient glow behind glass
            Positioned(
              top: -40,
              right: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _accent.withValues(alpha: 0.12),
                ),
              ),
            ),
            Positioned(
              bottom: -50,
              left: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _accent.withValues(alpha: 0.08),
                ),
              ),
            ),
            BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    _buildProfileImage(profile),
                    const SizedBox(height: 14),
                    Text(
                      profile.displayName ?? 'No Name',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if ((profile.tagline ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        profile.tagline!.trim(),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileImage(UserProfile profile) {
    final avatarContent = CircleAvatar(
      radius: 48,
      backgroundColor: _accentSoft,
      child: profile.photoUrl != null
          ? ClipOval(
              child: SafeWebImage(
                profile.photoUrl!,
                fit: BoxFit.cover,
                width: 96,
                height: 96,
                errorBuilder: (context, error, stackTrace) {
                  return Center(
                    child: Text(
                      _getInitials(profile.displayName ?? profile.email ?? '?'),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: _accent,
                      ),
                    ),
                  );
                },
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Center(
                    child: CircularProgressIndicator(
                      color: _accent,
                      value: loadingProgress.expectedTotalBytes != null
                          ? loadingProgress.cumulativeBytesLoaded /
                                loadingProgress.expectedTotalBytes!
                          : null,
                    ),
                  );
                },
              ),
            )
          : Center(
              child: Text(
                _getInitials(profile.displayName ?? profile.email ?? '?'),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: _accent,
                ),
              ),
            ),
    );

    return Stack(
      children: [
        if (profile.isPremium)
          PremiumAvatarWrapper(isPremium: true, size: 48, child: avatarContent)
        else
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: _shadowDark.withValues(alpha: 0.7),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: avatarContent,
          ),
        if (_isUploading)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.45),
              ),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          )
        else
          Positioned(
            bottom: 0,
            right: 0,
            child: GestureDetector(
              onTap: () => _showPhotoOptions(profile.photoUrl != null),
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _getInitials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }

  Widget _buildClayCard({String? title, required List<Widget> children}) {
    return Container(
      decoration: _clayDecoration(radius: 22),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: _shadowDark.withValues(alpha: 0.4),
              ),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildSubscriptionSection(BuildContext context) {
    final isPremium = Provider.of<SubscriptionService>(context).isPremium;

    return _buildClayCard(
      children: [
        _buildProfileTile(
          icon: isPremium
              ? Icons.workspace_premium_rounded
              : Icons.star_outline_rounded,
          title: isPremium ? 'Premium Member' : 'Upgrade to Premium',
          value: isPremium
              ? 'Enjoy all features'
              : 'Unlock unlimited rooms & remove ads',
          onTap: () => Navigator.pushNamed(context, '/subscription'),
        ),
      ],
    );
  }

  Widget _buildProfileSection(BuildContext context, UserProfile profile) {
    return _buildClayCard(
      children: [
        _buildProfileTile(
          icon: Icons.person_outline_rounded,
          title: 'Display Name',
          value: profile.displayName ?? 'Not set',
          onTap: () => _showEditNameDialog(context, profile),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.email_outlined,
          title: 'Email',
          value: profile.email ?? 'Not set',
          onTap: null,
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.format_quote_rounded,
          title: 'Tagline',
          value: profile.tagline ?? 'Add a tagline',
          onTap: () => _showEditTaglineDialog(context, profile),
        ),
      ],
    );
  }

  Widget _buildPersonalInfoSection(BuildContext context, UserProfile profile) {
    return _buildClayCard(
      title: 'Personal Information',
      children: [
        _buildProfileTile(
          icon: Icons.phone_outlined,
          title: 'Phone Number',
          value: profile.phoneNumber != null
              ? '${profile.phoneNumber!} ${profile.phoneVerified ? '• Verified' : '• Tap to verify'}'
              : 'Add & verify phone number',
          onTap: () => _showEditPhoneDialog(context, profile),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.cake_outlined,
          title: 'Date of Birth',
          value: profile.dateOfBirth != null
              ? DateFormat('MMM dd, yyyy').format(profile.dateOfBirth!)
              : 'Add date of birth',
          onTap: () => _showEditDOBDialog(context, profile),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.wc_outlined,
          title: 'Gender',
          value: profile.gender ?? 'Select gender',
          onTap: () => _showEditGenderDialog(context, profile),
        ),
      ],
    );
  }

  Widget _buildNotificationSection(BuildContext context, UserProfile profile) {
    return _buildClayCard(
      title: 'Notifications',
      children: [
        _buildSwitchTile(
          icon: Icons.notifications_active_outlined,
          title: 'Push Notifications',
          subtitle: 'Receive notifications',
          value: profile.notificationsEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('notifications', val),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildSwitchTile(
          icon: Icons.task_alt_rounded,
          title: 'Task Reminders',
          subtitle: 'Get reminded about tasks',
          value: profile.taskRemindersEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('taskReminders', val),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildSwitchTile(
          icon: Icons.attach_money_rounded,
          title: 'Expense Reminders',
          subtitle: 'Get expense notifications',
          value: profile.expenseRemindersEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('expenseReminders', val),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildSwitchTile(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Chat Notifications',
          subtitle: 'Get notified about new messages',
          value: profile.chatNotificationsEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('chatNotifications', val),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildSwitchTile(
          icon: Icons.payment_outlined,
          title: 'Expense/Payment Alerts',
          subtitle: 'Get alerts for expense add/edit/delete',
          value: profile.expensePaymentAlertsEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('expensePaymentAlerts', val),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildSwitchTile(
          icon: Icons.groups_outlined,
          title: 'One Community Notifications',
          subtitle: 'Get alerts for community chats & friend requests',
          value: profile.communityNotificationsEnabled,
          onChanged: (val) =>
              _updateNotificationSetting('communityNotifications', val),
        ),
      ],
    );
  }

  Widget _buildSecuritySection(BuildContext context) {
    return _buildClayCard(
      title: 'Security',
      children: [
        _buildProfileTile(
          icon: Icons.lock_outline_rounded,
          title: 'Change Password',
          value: 'Update your password',
          onTap: () => _showChangePasswordDialog(context),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.delete_forever_outlined,
          title: 'Delete Account',
          value: 'Permanently delete your account & personal data',
          onTap: () => _showDeleteAccountDialog(context),
        ),
      ],
    );
  }

  Widget _buildSupportSection(BuildContext context) {
    return _buildClayCard(
      title: 'Support & About',
      children: [
        _buildProfileTile(
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          value: 'Get help and contact us',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SupportScreen()),
          ),
        ),
        Divider(height: 1, color: _shadowDark.withValues(alpha: 0.35)),
        _buildProfileTile(
          icon: Icons.info_outline_rounded,
          title: 'About',
          value: 'Learn more about One Room',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AboutScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTile({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _accent, size: 21),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        subtitle: Text(
          value,
          style: const TextStyle(fontSize: 13, color: _textSecondary),
        ),
        trailing: onTap != null
            ? const Icon(
                Icons.chevron_right_rounded,
                color: _textSecondary,
                size: 20,
              )
            : null,
      ),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _accent, size: 21),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12.5, color: _textSecondary),
        ),
        value: value,
        onChanged: onChanged,
        activeThumbColor: _accent,
        activeTrackColor: _accentSoft,
      ),
    );
  }

  Widget _buildSignOutButton(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Sign Out'),
              content: const Text('Are you sure you want to sign out?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          );

          if (confirmed == true) {
            if (!context.mounted) return;
            try {
              await context.read<AuthProvider>().signOut();
              if (!context.mounted) return;
              Navigator.of(context).popUntil((route) => route.isFirst);
            } catch (e) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Logout failed: $e')));
            }
          }
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: _clayDecoration(color: _clayInner, radius: 18),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, color: Colors.redAccent, size: 20),
              SizedBox(width: 8),
              Text(
                'Sign Out',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditNameDialog(BuildContext context, UserProfile profile) {
    showEditNameDialog(context, profile);
  }

  void _showEditTaglineDialog(BuildContext context, UserProfile profile) {
    showEditTaglineDialog(context, profile);
  }

  void _showEditPhoneDialog(BuildContext context, UserProfile profile) {
    showEditPhoneDialog(context, profile);
  }

  void _showEditDOBDialog(BuildContext context, UserProfile profile) {
    showEditDOBDialog(context, profile);
  }

  void _showEditGenderDialog(BuildContext context, UserProfile profile) {
    showEditGenderDialog(context, profile);
  }

  void _showChangePasswordDialog(BuildContext context) {
    showChangePasswordDialog(context);
  }

  Future<void> _showDeleteAccountDialog(BuildContext context) async {
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.firebaseUser;
    if (user == null) return;

    final usesPassword = user.providerData.any(
      (p) => p.providerId == 'password',
    );

    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(
        usesPassword: usesPassword,
        authProvider: authProvider,
      ),
    );

    if (deleted == true && context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _updateNotificationSetting(String type, bool value) async {
    try {
      final authProvider = context.read<AuthProvider>();
      await authProvider.updateNotificationSettings(type, value);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings updated'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  final bool usesPassword;
  final AuthProvider authProvider;

  const _DeleteAccountDialog({
    required this.usesPassword,
    required this.authProvider,
  });

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _passwordController = TextEditingController();
  final _confirmTextController = TextEditingController();
  bool _agreedToDelete = false;
  bool _isDeleting = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _confirmTextController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmTextController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typedDeleteForever =
        _confirmTextController.text.trim().toLowerCase() == 'delete forever';
    final canProceed = !_isDeleting && typedDeleteForever && _agreedToDelete;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Delete Account?',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your account will be deactivated immediately and you will be signed out. You can reactivate your account within 7 days by logging back in. After 7 days, your account cannot be recovered.',
              style: TextStyle(fontSize: 13),
            ),
            if (widget.usesPassword) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Your Password',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _confirmTextController,
              decoration: const InputDecoration(
                labelText: 'Type "delete forever" to confirm',
                hintText: 'delete forever',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _agreedToDelete,
              onChanged: _isDeleting
                  ? null
                  : (val) => setState(() => _agreedToDelete = val ?? false),
              title: const Text(
                'I understand all my data will be deleted and cannot be recovered after 7 days.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 6),
              Text(
                _errorMsg!,
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: !canProceed
              ? null
              : () async {
                  if (widget.usesPassword &&
                      _passwordController.text.trim().isEmpty) {
                    setState(() => _errorMsg = 'Please enter your password.');
                    return;
                  }
                  setState(() {
                    _isDeleting = true;
                    _errorMsg = null;
                  });
                  try {
                    await widget.authProvider.deleteAccount(
                      password: _passwordController.text.trim(),
                    );
                    if (context.mounted) {
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _isDeleting = false;
                        _errorMsg = widget.authProvider.error ?? e.toString();
                      });
                    }
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.grey.shade300,
          ),
          child: _isDeleting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Delete Forever'),
        ),
      ],
    );
  }
}

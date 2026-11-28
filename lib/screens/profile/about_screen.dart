// lib/screens/profile/about_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  // Unified light claymorphism palette
  static const Color _canvasBg = Color(0xFFF2F5FA);
  static const Color _claySurface = Color(0xFFF8FAFF);
  static const Color _clayInner = Color(0xFFEEF2FA);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentSoft = Color(0xFFECEBFF);
  static const Color _textPrimary = Color(0xFF1F2433);
  static const Color _textSecondary = Color(0xFF667085);
  static const Color _shadowDark = Color(0xFFD5DCEB);

  final Set<String> _expandedSections = {'About'};

  void _toggleSection(String section) {
    setState(() {
      if (_expandedSections.contains(section)) {
        _expandedSections.remove(section);
      } else {
        _expandedSections.add(section);
      }
    });
  }

  Future<void> _launchURL(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  BoxDecoration _clayDecoration({
    Color color = _claySurface,
    double radius = 24,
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
          offset: Offset(subtle ? -3 : -6, subtle ? -3 : -6),
          blurRadius: subtle ? 8 : 14,
        ),
        BoxShadow(
          color: _shadowDark.withValues(alpha: subtle ? 0.45 : 0.65),
          offset: Offset(subtle ? 3 : 6, subtle ? 3 : 6),
          blurRadius: subtle ? 10 : 16,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvasBg,
      appBar: AppBar(
        backgroundColor: _canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: _textPrimary,
        title: const Text(
          'About',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _buildHeroClayCard(),
          const SizedBox(height: 18),
          _buildExpandableClayCard(
            title: 'About One Room',
            sectionKey: 'About',
            icon: Icons.info_outline_rounded,
            description:
                'One Room is a roommate and shared-living management app built by Urban Blend. Manage rooms, split bills, rotate chores, chat in real time, track personal expenses & udhar, and connect with One Community—all in one calm, organized space.',
          ),
          const SizedBox(height: 16),
          _buildExpandableClayCard(
            title: 'Key Features',
            sectionKey: 'Features',
            icon: Icons.auto_awesome_outlined,
            isFeatures: true,
          ),
          const SizedBox(height: 18),
          _buildDeveloperCard(),
          const SizedBox(height: 18),
          _buildOrganizationCard(),
          const SizedBox(height: 18),
          _buildConnectSection(),
          const SizedBox(height: 28),
          Center(
            child: Text(
              '© 2026 One Room • Urban Blend. All rights reserved.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: _textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Built for roommates',
              style: TextStyle(
                fontSize: 13,
                color: _accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroClayCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: _clayDecoration(radius: 28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _clayDecoration(
              color: _clayInner,
              radius: 24,
              subtle: true,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/Images/logo.png',
                height: 84,
                width: 84,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.home_rounded,
                  size: 72,
                  color: _accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'One Room',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'by Urban Blend',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Version 2.0.0',
              style: TextStyle(
                fontSize: 12.5,
                color: _accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandableClayCard({
    required String title,
    required String sectionKey,
    required IconData icon,
    String description = '',
    bool isFeatures = false,
  }) {
    final isExpanded = _expandedSections.contains(sectionKey);

    return Container(
      decoration: _clayDecoration(radius: 22),
      child: Column(
        children: [
          InkWell(
            onTap: () => _toggleSection(sectionKey),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: _accent, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _clayInner,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _accent,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: _shadowDark.withValues(alpha: 0.4), height: 1),
                  const SizedBox(height: 14),
                  if (description.isNotEmpty)
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        color: _textSecondary,
                      ),
                    ),
                  if (isFeatures) ...[
                    _buildFeatureItem(
                      Icons.meeting_room_rounded,
                      'Room & Member Management',
                      'Create rooms, invite via QR/smart links, and manage members',
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      Icons.receipt_long_rounded,
                      'Expenses & Settlements',
                      'Equal, exact, or percentage splits with analytics & exports',
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      Icons.task_alt_rounded,
                      'Task Scheduling & Rotation',
                      'Recurring chores with automatic turns and calendar view',
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      Icons.chat_bubble_outline_rounded,
                      'Room Chat & Smart Links',
                      'Messages, media, polls, and linked expenses or tasks',
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      Icons.account_balance_wallet_outlined,
                      'Personal Wallet',
                      'Private expenses, udhar (lend/borrow), and fixed bills',
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      Icons.groups_rounded,
                      'One Room Community',
                      'Public lounge chat, flea market, and direct friends chat',
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeatureItem(
    IconData icon,
    String title,
    String description,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _clayDecoration(
        color: _clayInner,
        radius: 16,
        subtle: true,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: _accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeveloperCard() {
    return Container(
      decoration: _clayDecoration(radius: 24),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color: _accent,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Developer',
                      style: TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Mohd Raza Khan',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildContactLink(
            Icons.email_outlined,
            'Email',
            'mohdrazakhan32@gmail.com',
            'mailto:mohdrazakhan32@gmail.com',
          ),
          const SizedBox(height: 10),
          _buildContactLink(
            Icons.phone_outlined,
            'Mobile',
            '+91 7906944241',
            'tel:+917906944241',
          ),
          const SizedBox(height: 10),
          _buildContactLink(
            Icons.work_outline_rounded,
            'LinkedIn',
            'linkedin.com/in/mohdrazakhan32',
            'https://www.linkedin.com/in/mohdrazakhan32',
          ),
        ],
      ),
    );
  }

  Widget _buildOrganizationCard() {
    return Container(
      decoration: _clayDecoration(radius: 24),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.business_rounded,
                  color: _accent,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Organization',
                      style: TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'One Room • Urban Blend',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildContactLink(
            Icons.email_outlined,
            'Support Email',
            'care.oneroom@gmail.com',
            'mailto:care.oneroom@gmail.com',
          ),
          const SizedBox(height: 10),
          _buildContactLink(
            Icons.alternate_email_rounded,
            'Official Support Email',
            'support@oneroom.living',
            'mailto:support@oneroom.living',
          ),
          const SizedBox(height: 10),
          _buildContactLink(
            Icons.play_circle_outline_rounded,
            'YouTube Channel',
            'youtube.com/@care.oneroom',
            'https://www.youtube.com/@care.oneroom',
          ),
        ],
      ),
    );
  }

  Widget _buildContactLink(
    IconData icon,
    String label,
    String value,
    String url,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _launchURL(url),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: _clayDecoration(
            color: _clayInner,
            radius: 16,
            subtle: true,
          ),
          child: Row(
            children: [
              Icon(icon, color: _accent, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: _textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.open_in_new_rounded,
                color: _accent,
                size: 17,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnectSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            'Connect With Us',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: _textPrimary,
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _buildSocialButton(
                icon: Icons.language_rounded,
                label: 'Website',
                onTap: () => _launchURL('https://www.oneroom.living/'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildSocialButton(
                icon: Icons.play_circle_outline_rounded,
                label: 'YouTube',
                onTap: () =>
                    _launchURL('https://www.youtube.com/@care.oneroom'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSocialButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: _clayDecoration(radius: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: _accent, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

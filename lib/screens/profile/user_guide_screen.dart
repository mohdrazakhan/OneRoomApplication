// lib/screens/profile/user_guide_screen.dart
import 'package:flutter/material.dart';

class UserGuideScreen extends StatefulWidget {
  const UserGuideScreen({super.key});

  @override
  State<UserGuideScreen> createState() => _UserGuideScreenState();
}

class _UserGuideScreenState extends State<UserGuideScreen> {
  final Set<int> _expandedIndices = {0, 1};
  String _selectedFilter = 'All';

  static const List<String> _filters = [
    'All',
    'Rooms',
    'Expenses',
    'Tasks',
    'Chat',
    'Personal',
    'Community',
    'Account',
  ];

  static const List<_GuideSection> _sections = [
    _GuideSection(
      filterTag: 'Rooms',
      icon: Icons.rocket_launch_rounded,
      color: Colors.deepPurple,
      title: '1. Getting Started & Dashboard',
      subtitle: 'Sign in, navigate the app, and manage your shared spaces.',
      steps: [
        _GuideItem(
          title: 'Flexible Sign-In',
          description:
              'Sign in using Email & Password, Google Sign-In, or Phone Number (OTP). You can also reset a forgotten password directly from the login screen.',
        ),
        _GuideItem(
          title: 'Dashboard Overview',
          description:
              'Your home screen shows a live summary of your total Rooms, Members, and Tasks. Pull down anywhere on the dashboard to refresh your data.',
        ),
        _GuideItem(
          title: 'Floating Bottom Bar',
          description:
              'Use the bottom bar to Create/Join Rooms (+), open your Personal Wallet (center wallet button), explore One Community, or open More for Profile, Support, and App Info.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Rooms',
      icon: Icons.meeting_room_rounded,
      color: Colors.indigo,
      title: '2. Rooms, Invites & Room Settings',
      subtitle: 'Create rooms, invite roommates with smart links, and export data.',
      steps: [
        _GuideItem(
          title: 'Create a Room',
          description:
              'Tap Rooms (+) > Create Room, enter a room name, choose your currency (e.g., INR, USD), and optionally add custom expense categories with emojis.',
        ),
        _GuideItem(
          title: 'Join via Code, QR, or Dynamic Link',
          description:
              'Join a room using a Room Code, scanning a QR code, or tapping a shared invite link. If OneRoom is installed, the link opens the app and searches the room automatically.',
        ),
        _GuideItem(
          title: 'Members & All Members',
          description:
              'View roommates inside any room, or tap "All Members" from the dashboard to see everyone across all your rooms.',
        ),
        _GuideItem(
          title: 'Settings & PDF/Excel Exports',
          description:
              'Inside Room Settings, rename the room, change currency, view total room expenditure, export summaries as PDF or Excel, or Leave / Delete the room (creator only).',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Expenses',
      icon: Icons.receipt_long_rounded,
      color: Colors.orange,
      title: '3. Room Expenses, Splits & Settlements',
      subtitle: 'Split shared bills fairly, attach receipts, and settle balances.',
      steps: [
        _GuideItem(
          title: 'Add Expenses & Receipts',
          description:
              'Add bills under Food, Groceries, Utilities, Rent, Transport, Entertainment, Cleaning, Other, or custom room categories, and attach receipt photos.',
        ),
        _GuideItem(
          title: 'Equal, Exact & Percentage Splits',
          description:
              'Choose Equal split for everyone, Exact amounts for custom shares, or Percentage split among selected roommates.',
        ),
        _GuideItem(
          title: 'Balances & Record Payment',
          description:
              'OneRoom automatically calculates who owes whom. Tap "Settle" / "Record Payment" when someone pays back to update balances.',
        ),
        _GuideItem(
          title: 'Analytics, History & Audit Log',
          description:
              'Inspect spending trends in Expense Analytics, review settled transactions in Payment History, and check the Expense Audit Log for every add, edit, or delete.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Tasks',
      icon: Icons.task_alt_rounded,
      color: Colors.blue,
      title: '4. Tasks, Rotations & Calendar',
      subtitle: 'Keep chores fair with schedules, automatic turns, and reminders.',
      steps: [
        _GuideItem(
          title: 'Categories & Frequencies',
          description:
              'Group chores into categories and schedule tasks as Daily, Weekly, Biweekly, Monthly, or Custom intervals.',
        ),
        _GuideItem(
          title: 'Auto-Rotation & Swapping',
          description:
              'Assign roommates with automatic rotation so the next person takes over after completion, or swap turns whenever plans change.',
        ),
        _GuideItem(
          title: 'My Tasks & Calendar View',
          description:
              'Focus on chores assigned to you in "My Tasks", or use the Tasks Calendar to see upcoming deadlines across the month.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Chat',
      icon: Icons.chat_bubble_rounded,
      color: Colors.teal,
      title: '5. Room Chat, Polls & Smart Links',
      subtitle: 'Coordinate with roommates using rich media and linked items.',
      steps: [
        _GuideItem(
          title: 'Rich Room Messaging',
          description:
              'Send text messages, images, videos, voice/audio notes, and stickers right inside your room chat.',
        ),
        _GuideItem(
          title: 'Polls & Payment Reminders',
          description:
              'Create quick polls to decide on house rules or groceries, and send payment reminders directly in chat.',
        ),
        _GuideItem(
          title: 'Linked Expenses & Tasks',
          description:
              'Link any expense or task inside a chat message—tap the linked card to jump straight to its details, and check the room bell for activity notifications.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Personal',
      icon: Icons.account_balance_wallet_rounded,
      color: Colors.purple,
      title: '6. Personal Wallet (Expenses, Udhaar & Bills)',
      subtitle: 'Your private finance hub, separate from shared room ledgers.',
      steps: [
        _GuideItem(
          title: 'Personal Expenses & Pie Charts',
          description:
              'Log private daily expenses by month, view category breakdowns on interactive pie charts, and export your personal records.',
        ),
        _GuideItem(
          title: 'Real-Time Room Sync',
          description:
              'Enable Room Sync in Personal Expenses to automatically mirror your share of room expenses into your personal spending log.',
        ),
        _GuideItem(
          title: 'Udhaar (Lend & Borrow)',
          description:
              'Track money lent to or borrowed from friends in a dedicated Udhaar tab and mark entries settled when repaid.',
        ),
        _GuideItem(
          title: 'Fixed Bills',
          description:
              'Keep recurring monthly bills like rent, Wi-Fi, and subscriptions organized in the Fixed Bills tab.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Community',
      icon: Icons.groups_rounded,
      color: Colors.green,
      title: '7. One Community (Lounge, Market & Friends)',
      subtitle: 'Connect beyond your room, trade items, and chat 1-on-1.',
      steps: [
        _GuideItem(
          title: 'Community Lounge',
          description:
              'Opt in with a custom alias and avatar to join the public Lounge chat with swipe-to-reply, light/dark mode, and built-in screenshot protection.',
        ),
        _GuideItem(
          title: 'Flea Market',
          description:
              'Browse or post items across Furniture, Appliances, Kitchen, Electronics, Bedding, and Other categories.',
        ),
        _GuideItem(
          title: 'Friends & Direct Chat',
          description:
              'Manage Received and Sent friend requests in the Friends tab and message connections privately in Direct Chat.',
        ),
      ],
    ),
    _GuideSection(
      filterTag: 'Account',
      icon: Icons.verified_user_rounded,
      color: Colors.pink,
      title: '8. Profile, Notifications, Premium & Support',
      subtitle: 'Customize your account, alerts, and get help anytime.',
      steps: [
        _GuideItem(
          title: 'Profile & Security',
          description:
              'Update your Display Name, Tagline, Phone Number, Date of Birth, and Profile Photo, or change your password from Profile.',
        ),
        _GuideItem(
          title: 'Notification Controls',
          description:
              'Toggle Push Notifications, Expense/Payment Alerts, Task Reminders, and Chat Notifications individually in Profile.',
        ),
        _GuideItem(
          title: 'Premium Access',
          description:
              'All premium features are currently unlocked for free (supported by ads), with ad-free subscription plans coming soon.',
        ),
        _GuideItem(
          title: 'Customer Care & Legal',
          description:
              'Visit Help & Support for FAQs, Bug Reports, Email (care.oneroom@gmail.com / support@oneroom.living), or Phone/WhatsApp (+91 7906944241), and review our Privacy Policy & Terms.',
        ),
      ],
    ),
  ];

  bool get _allExpanded => _expandedIndices.length == _sections.length;

  void _toggleExpandAll() {
    setState(() {
      if (_allExpanded) {
        _expandedIndices.clear();
      } else {
        _expandedIndices.addAll(
          List.generate(_sections.length, (index) => index),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _sections
        .asMap()
        .entries
        .where(
          (entry) =>
              _selectedFilter == 'All' ||
              entry.value.filterTag == _selectedFilter,
        )
        .toList();

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('User Guide'),
        actions: [
          TextButton.icon(
            onPressed: _toggleExpandAll,
            icon: Icon(
              _allExpanded
                  ? Icons.unfold_less_rounded
                  : Icons.unfold_more_rounded,
              size: 18,
            ),
            label: Text(_allExpanded ? 'Collapse' : 'Expand All'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildHeroCard(),
          const SizedBox(height: 16),
          _buildFilterChips(),
          const SizedBox(height: 16),
          ...visibleEntries.map(
            (entry) => _buildExpandableSection(entry.key, entry.value),
          ),
          const SizedBox(height: 8),
          _buildTipBox(),
        ],
      ),
    );
  }

  Widget _buildHeroCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.deepPurple.shade500, Colors.indigo.shade600],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How OneRoom Works',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Complete feature walkthrough',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Everything you need to run a shared home smoothly—from room invites, expense splits, and chore rotations to your private Personal Wallet and One Community.',
            style: TextStyle(
              color: Colors.white,
              height: 1.45,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _HeroPill(icon: Icons.qr_code_rounded, label: 'QR & Smart Links'),
              _HeroPill(icon: Icons.pie_chart_rounded, label: '3 Split Modes'),
              _HeroPill(icon: Icons.autorenew_rounded, label: 'Task Rotation'),
              _HeroPill(
                icon: Icons.account_balance_wallet_rounded,
                label: 'Udhaar & Bills',
              ),
              _HeroPill(icon: Icons.storefront_rounded, label: 'Flea Market'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = _filters[index];
          final selected = _selectedFilter == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: selected,
            onSelected: (_) {
              setState(() {
                _selectedFilter = filter;
                if (filter != 'All') {
                  for (var i = 0; i < _sections.length; i++) {
                    if (_sections[i].filterTag == filter) {
                      _expandedIndices.add(i);
                    }
                  }
                }
              });
            },
            selectedColor: Colors.deepPurple,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : Colors.grey[800],
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            side: BorderSide(
              color: selected ? Colors.deepPurple : Colors.grey.shade300,
            ),
            showCheckmark: false,
          );
        },
      ),
    );
  }

  Widget _buildExpandableSection(int index, _GuideSection section) {
    final isExpanded = _expandedIndices.contains(index);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isExpanded
              ? section.color.withValues(alpha: 0.3)
              : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: PageStorageKey<String>('guide_section_$index'),
            initiallyExpanded: isExpanded,
            onExpansionChanged: (expanded) {
              setState(() {
                if (expanded) {
                  _expandedIndices.add(index);
                } else {
                  _expandedIndices.remove(index);
                }
              });
            },
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: section.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(section.icon, color: section.color, size: 22),
            ),
            title: Text(
              section.title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                section.subtitle,
                style: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
              ),
            ),
            children: [
              Divider(color: Colors.grey.shade200, height: 1),
              const SizedBox(height: 12),
              ...section.steps.asMap().entries.map((stepEntry) {
                final stepIndex = stepEntry.key + 1;
                final item = stepEntry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: section.color.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$stepIndex',
                          style: TextStyle(
                            color: section.color,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.description,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Colors.grey[700],
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTipBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.deepPurple.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.deepPurple.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.support_agent_rounded, color: Colors.deepPurple),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Still need help?',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                const SizedBox(height: 4),
                Text(
                  'If something looks out of sync, pull down on the Dashboard to refresh. For direct assistance, contact Customer Care via Phone (+91 7906944241) or Email (care.oneroom@gmail.com / support@oneroom.living).',
                  style: TextStyle(
                    color: Colors.grey[800],
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideSection {
  final String filterTag;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<_GuideItem> steps;

  const _GuideSection({
    required this.filterTag,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.steps,
  });
}

class _GuideItem {
  final String title;
  final String description;

  const _GuideItem({required this.title, required this.description});
}

class _HeroPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

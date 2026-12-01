// ignore_for_file: avoid_print
// lib/widgets/room_card.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../models/room.dart';
import '../models/expense.dart';
import '../services/deep_link_service.dart';
import '../services/firestore_service.dart';
import '../services/local_cache_service.dart';
import '../utils/formatters.dart';
import '../providers/auth_provider.dart';
import '../screens/notifications/room_notifications_screen.dart';
import '../models/payment.dart';
import '../screens/expenses/balances_screen.dart';
import '../screens/home/expense_analytics_screen.dart';
import 'safe_web_image.dart';

class RoomCard extends StatelessWidget {
  final Room room;
  final VoidCallback? onTap;
  final VoidCallback? onTasksTap;
  final VoidCallback? onChatTap;
  final VoidCallback? onMorePressed;
  final VoidCallback? onAddUserPressed;
  final VoidCallback? onFolderTap;
  final bool showTasksAction;
  final bool showSettingsAction;
  final bool showFolderAction;
  final bool showBalanceChip;
  final int? memberCountOverride;

  const RoomCard({
    super.key,
    required this.room,
    this.onTap,
    this.onTasksTap,
    this.onChatTap,
    this.onMorePressed,
    this.onAddUserPressed,
    this.onFolderTap,
    this.showTasksAction = true,
    this.showSettingsAction = true,
    this.showFolderAction = false,
    this.showBalanceChip = true,
    this.memberCountOverride,
  });

  @override
  Widget build(BuildContext context) {
    final activeGuestCount = room.guests.values.where((g) {
      if (g is! Map<String, dynamic>) return false;
      return g['isActive'] != false;
    }).length;
    final membersCount =
        memberCountOverride ?? (room.members.length + activeGuestCount);
    final dateText = Formatters.formatDateTime(room.createdAt);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive padding and margins - smaller horizontal margins
        final horizontalMargin = constraints.maxWidth < 360 ? 8.0 : 8.0;
        final cardPadding = constraints.maxWidth < 360 ? 12.0 : 16.0;

        return RepaintBoundary(
          child: Container(
          margin: EdgeInsets.symmetric(
            horizontal: horizontalMargin,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white,
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.03),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.1),
                blurRadius: 15,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.all(cardPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Modern gradient avatar
                        GestureDetector(
                          onTap: onMorePressed,
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // Flat soft-tinted placeholder (always visible as base or if error)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: const Color(0xFFC7D2FE),
                                        width: 1,
                                      ),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        Icons.meeting_room_rounded,
                                        size: 28,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                  // Image on top if available
                                  if (room.photoUrl != null &&
                                      room.photoUrl!.isNotEmpty)
                                    SafeWebImage(
                                      room.photoUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) {
                                        // On error, just show the underlying gradient/initials
                                        return const SizedBox.shrink();
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Title and subtitle
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                room.name,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Created $dateText',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Notification and Settings icons side-by-side
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _NotificationBadge(roomId: room.id),
                            if (showSettingsAction &&
                                onMorePressed != null) ...[
                              const SizedBox(width: 8),
                              _buildTopIconButton(
                                context,
                                icon: Icons.settings_rounded,
                                tooltip: 'Room Settings',
                                onPressed: onMorePressed!,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Info chips (always single line)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildInfoChip(
                            context,
                            Icons.people_rounded,
                            '$membersCount member${membersCount == 1 ? '' : 's'}',
                            onTap: () => _showRoomMembersSheet(context),
                          ),
                          const SizedBox(width: 8),
                          _buildInfoChip(
                            context,
                            Icons.insights_rounded,
                            'Analytics',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      ExpenseAnalyticsScreen(room: room),
                                ),
                              );
                            },
                          ),
                          if (showBalanceChip) ...[
                            const SizedBox(width: 8),
                            _MyBalanceChip(roomId: room.id),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Action buttons - Responsive
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // Adapt to screen width
                        final isSmallScreen = constraints.maxWidth < 350;
                        final spacing = isSmallScreen ? 6.0 : 8.0;

                        return Row(
                          children: [
                            Expanded(
                              child: _buildActionButton(
                                context,
                                icon: Icons.account_balance_wallet_rounded,
                                label: 'Expenses',
                                onPressed: onTap,
                                isPrimary: true,
                                compact: isSmallScreen,
                              ),
                            ),
                            SizedBox(width: spacing),
                            if (showTasksAction) ...[
                              Expanded(
                                child: _buildActionButton(
                                  context,
                                  icon: Icons.task_alt_rounded,
                                  label: 'Tasks',
                                  onPressed: onTasksTap,
                                  isPrimary: false,
                                  compact: isSmallScreen,
                                ),
                              ),
                              SizedBox(width: spacing),
                            ],
                            Expanded(
                              child: _buildActionButton(
                                context,
                                icon: Icons.forum_rounded,
                                label: 'Chat',
                                onPressed: onChatTap,
                                isPrimary: false,
                                compact: isSmallScreen,
                              ),
                            ),
                            if (showFolderAction && onFolderTap != null) ...[
                              SizedBox(width: spacing),
                              _buildIconOnlyButton(
                                context,
                                icon: Icons.folder_rounded,
                                onPressed: onFolderTap,
                              ),
                            ],
                            SizedBox(width: spacing),
                            _buildIconOnlyButton(
                              context,
                              icon: Icons.person_add_rounded,
                              onPressed:
                                  onAddUserPressed ??
                                  () => _showInviteSheet(context),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        );
      },
    );
  }

  Widget _buildInfoChip(
    BuildContext context,
    IconData icon,
    String label, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    required bool isPrimary,
    bool compact = false,
  }) {
    return Material(
      color: isPrimary
          ? Theme.of(context).colorScheme.primary
          : Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: compact ? 10 : 12,
            horizontal: compact ? 4 : 8,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: compact ? 18 : 20,
                color: isPrimary
                    ? Colors.white
                    : Theme.of(context).colorScheme.primary,
              ),
              SizedBox(width: compact ? 4 : 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: compact ? 11 : 13,
                      color: isPrimary
                          ? Colors.white
                          : Theme.of(context).colorScheme.primary,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconOnlyButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return Material(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          child: Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildTopIconButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 24, color: primary),
        ),
      ),
    );
  }

  Future<void> _showRoomMembersSheet(BuildContext context) async {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUid = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).firebaseUser?.uid;

    final activeGuests = room.guests.entries
        .where((e) => e.value is Map && e.value['isActive'] != false)
        .toList();
    final totalCount = room.members.length + activeGuests.length;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.people_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Room Members ($totalCount)',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A1F36),
                              ),
                            ),
                            Text(
                              room.name,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.grey[600],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: FutureBuilder<Map<String, Map<String, dynamic>>>(
                    future: room.members.isEmpty
                        ? Future.value({})
                        : FirestoreService().getUsersProfiles(room.members),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      final profiles = snapshot.data ?? {};
                      return ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        children: [
                          ...room.members.map((uid) {
                            final p = profiles[uid];
                            final name =
                                (p?['displayName'] ??
                                        p?['name'] ??
                                        (p?['email'] is String
                                            ? (p!['email'] as String).split(
                                                '@',
                                              )[0]
                                            : uid))
                                    as String;
                            final email = p?['email'] as String?;
                            final photoUrl =
                                (p?['photoUrl'] ?? p?['photoURL']) as String?;
                            final isMe = currentUid == uid;
                            final isCreator = uid == room.createdBy;

                            Widget fallbackAvatar() => CircleAvatar(
                              radius: 20,
                              backgroundColor: colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: TextStyle(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFEDF0F7),
                                ),
                              ),
                              child: Row(
                                children: [
                                  if (photoUrl != null && photoUrl.isNotEmpty)
                                    ClipOval(
                                      child: SizedBox(
                                        width: 40,
                                        height: 40,
                                        child: SafeWebImage(
                                          photoUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              fallbackAvatar(),
                                        ),
                                      ),
                                    )
                                  else
                                    fallbackAvatar(),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                isMe ? '$name (You)' : name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14.5,
                                                  color: Color(0xFF1A1F36),
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (isCreator) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colorScheme.primary
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Creator',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (email != null &&
                                            email.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            email,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                          ...activeGuests.map((entry) {
                            final guestMap = entry.value as Map;
                            final guestName =
                                (guestMap['name'] ?? 'Guest') as String;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFEDF0F7),
                                ),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: Colors.orange.withValues(
                                      alpha: 0.12,
                                    ),
                                    child: const Icon(
                                      Icons.person_outline_rounded,
                                      color: Colors.orange,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      guestName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.5,
                                        color: Color(0xFF1A1F36),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Guest',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showInviteSheet(context);
                      },
                      icon: const Icon(Icons.person_add_rounded, size: 19),
                      label: const Text(
                        'Share & Add More Members',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colorScheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showInviteSheet(BuildContext context) async {
    final colorScheme = Theme.of(context).colorScheme;
    final shareCode = room.joinCode.trim().isNotEmpty
        ? room.joinCode.trim().toUpperCase()
        : room.id;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.person_add_rounded, color: colorScheme.primary),
                    const SizedBox(width: 10),
                    Text(
                      'Invite to ${room.name}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                QrImageView(
                  data: DeepLinkService().createRoomInviteLink(room.id),
                  version: QrVersions.auto,
                  size: 140,
                  backgroundColor: Colors.white,
                ),
                const SizedBox(height: 12),
                SelectableText(
                  shareCode,
                  style: const TextStyle(
                    fontSize: 20,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: shareCode));
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Room code copied to clipboard!'),
                              backgroundColor: Colors.green,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.content_copy_rounded, size: 18),
                        label: const Text('Copy Code'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          final inviteLink = DeepLinkService()
                              .createRoomInviteLink(room.id);
                          final message =
                              'Join my room "${room.name}" on One Room! 🏠\n\n'
                              'Tap to join (opens One Room or Play Store):\n'
                              '$inviteLink\n\n'
                              'Or enter Room Code in the app: $shareCode';
                          Share.share(
                            message,
                            subject: 'Join my One Room group!',
                          );
                        },
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('Share'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MyBalanceChip extends StatefulWidget {
  final String roomId;

  const _MyBalanceChip({required this.roomId});

  @override
  State<_MyBalanceChip> createState() => _MyBalanceChipState();
}

class _MyBalanceChipState extends State<_MyBalanceChip> {
  late Stream<List<Expense>> _expensesStream;
  late Stream<List<Map<String, dynamic>>> _paymentsStream;
  double? _lastSavedNet;

  @override
  void initState() {
    super.initState();
    _initStreams();
  }

  @override
  void didUpdateWidget(covariant _MyBalanceChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId != widget.roomId) {
      _initStreams();
    }
  }

  void _initStreams() {
    final fs = FirestoreService();
    _expensesStream = fs.getExpensesStream(widget.roomId);
    _paymentsStream = fs.paymentsForRoom(widget.roomId);
  }

  @override
  Widget build(BuildContext context) {
    final uid = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).firebaseUser?.uid;
    if (uid == null || uid.isEmpty) return const SizedBox.shrink();

    final cachedBalance = LocalCacheService().getRoomBalanceSync(
      uid,
      widget.roomId,
    );

    return StreamBuilder<List<Expense>>(
      stream: _expensesStream,
      builder: (context, expenseSnapshot) {
        if (!expenseSnapshot.hasData) {
          if (cachedBalance != null) {
            return _buildBalanceChip(context, cachedBalance, widget.roomId);
          }
          return const SizedBox.shrink();
        }
        final expenses = expenseSnapshot.data!;

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _paymentsStream,
          builder: (context, paymentSnapshot) {
            if (!paymentSnapshot.hasData) {
              if (cachedBalance != null) {
                return _buildBalanceChip(context, cachedBalance, widget.roomId);
              }
              if (expenses.isEmpty) return const SizedBox.shrink();
              final balances = BalanceCalculator.calculateBalances(expenses);
              final net = balances[uid] ?? 0.0;
              return _buildBalanceChip(context, net, widget.roomId);
            }

            final paymentMaps = paymentSnapshot.data!;
            final payments = paymentMaps
                .map(
                  (m) => Payment(
                    id: m['id'] ?? '',
                    roomId: m['roomId'] ?? '',
                    payerId: m['payerId'] ?? '',
                    receiverId: m['receiverId'] ?? '',
                    amount: (m['amount'] ?? 0).toDouble(),
                    note: m['note'],
                    createdAt:
                        (m['createdAt'] as dynamic)?.toDate() ?? DateTime.now(),
                    createdBy: m['createdBy'] ?? '',
                  ),
                )
                .toList();

            if (expenses.isEmpty && payments.isEmpty) {
              return const SizedBox.shrink();
            }

            final balances = BalanceCalculator.calculateBalancesWithPayments(
              expenses,
              payments,
            );
            final net = balances[uid] ?? 0.0;
            if (_lastSavedNet != net) {
              _lastSavedNet = net;
              LocalCacheService().saveRoomBalance(uid, widget.roomId, net);
            }
            return _buildBalanceChip(context, net, widget.roomId);
          },
        );
      },
    );
  }

  Widget _buildBalanceChip(BuildContext context, double net, String roomId) {
    String label;
    Color color;
    IconData icon;

    if (net > 0.01) {
      label = Formatters.formatCurrency(net);
      color = Colors.green;
      icon = Icons.trending_up_rounded;
    } else if (net < -0.01) {
      label = Formatters.formatCurrency(net.abs());
      color = Colors.red;
      icon = Icons.trending_down_rounded;
    } else {
      label = 'Settled';
      color = Colors.grey;
      icon = Icons.check_circle_rounded;
    }

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BalancesScreen(roomId: roomId),
          ),
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationBadge extends StatefulWidget {
  final String roomId;

  const _NotificationBadge({required this.roomId});

  @override
  State<_NotificationBadge> createState() => _NotificationBadgeState();
}

class _NotificationBadgeState extends State<_NotificationBadge> {
  Stream<int>? _unreadStream;
  String? _uid;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).firebaseUser?.uid;
    if (uid != _uid) {
      _uid = uid;
      _unreadStream = (uid != null && uid.isNotEmpty)
          ? FirestoreService().getUnreadNotificationCount(
              roomId: widget.roomId,
              userId: uid,
            )
          : null;
    }
  }

  @override
  void didUpdateWidget(covariant _NotificationBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId != widget.roomId && _uid != null && _uid!.isNotEmpty) {
      _unreadStream = FirestoreService().getUnreadNotificationCount(
        roomId: widget.roomId,
        userId: _uid!,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_unreadStream == null) return const SizedBox.shrink();

    return StreamBuilder<int>(
      stream: _unreadStream,
      builder: (context, snapshot) {
        final unreadCount = snapshot.data ?? 0;

        return InkWell(
          onTap: () => _openNotifications(context),
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.notifications_rounded,
                  size: 24,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              if (unreadCount > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Center(
                      child: Text(
                        unreadCount > 99 ? '99+' : unreadCount.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _openNotifications(BuildContext context) async {
    // Get the room object from Firestore
    final roomSnapshot =
        await FirestoreService().streamRoomById(widget.roomId).first;

    if (roomSnapshot == null) return;

    // We need to import Room model and convert the map to Room
    final room = Room.fromMap(roomSnapshot, roomSnapshot['id']);

    if (context.mounted) {
      // Import the notifications screen at the top of this file
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => RoomNotificationsScreen(room: room),
        ),
      );
    }
  }
}

// lib/widgets/expense_card.dart
import 'package:flutter/material.dart';
import '../models/expense.dart';
import '../utils/formatters.dart';
import '../services/firestore_service.dart';

class ExpenseCard extends StatelessWidget {
  final Expense expense;
  final bool highlightIfPaidByMe;
  final String? currentUserUid;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final String roomId; // Required for resolving guest names
  final ExpenseCategory? customCategory;

  static final Map<String, String> _nameCache = {};

  const ExpenseCard({
    super.key,
    required this.expense,
    required this.roomId,
    this.highlightIfPaidByMe = false,
    this.currentUserUid,
    this.onTap,
    this.onDelete,
    this.customCategory,
  });

  @override
  Widget build(BuildContext context) {
    // Expense model no longer carries paidByName; display uid or resolve name upstream
    final paidByUid = expense.paidBy;
    final dateText = Formatters.formatDateTime(expense.createdAt);
    final amountText = Formatters.formatCurrency(expense.amount);

    final paidByMe = currentUserUid != null && currentUserUid == paidByUid;
    final category =
        customCategory ?? ExpenseCategory.getCategory(expense.category);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Category icon with gradient background
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(category.colorValue),
                        Color(category.colorValue).withValues(alpha: 0.7),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Color(
                          category.colorValue,
                        ).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      category.icon,
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        expense.description,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            paidByMe
                                ? Icons.account_circle
                                : Icons.person_outline,
                            size: 14,
                            color: paidByMe
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey[600],
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: paidByMe
                                ? Text(
                                    'You paid',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )
                                : _PaidByName(uid: paidByUid, roomId: roomId),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 14,
                            color: Colors.grey[500],
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              dateText,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[500],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // Settlement status badge on new line
                      _buildSettlementBadge(),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Amount and actions
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: paidByMe
                            ? Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.1)
                            : Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        amountText,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: paidByMe
                              ? Theme.of(context).colorScheme.primary
                              : Colors.black87,
                        ),
                      ),
                    ),
                    if (onDelete != null) ...[
                      const SizedBox(height: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: onDelete,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: Colors.redAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettlementBadge() {
    // Calculate settlement status
    final totalMembers = expense.splits.length;
    final settledCount = expense.settledWith.values
        .where((v) => v == true)
        .length;

    String badgeText;
    Color badgeColor;
    IconData badgeIcon;

    if (settledCount == totalMembers) {
      // All settled
      badgeText = 'All Settled';
      badgeColor = Colors.green;
      badgeIcon = Icons.check_circle;
    } else if (settledCount > 0) {
      // Partially settled
      badgeText = 'Partially Settled';
      badgeColor = Colors.orange;
      badgeIcon = Icons.timelapse;
    } else {
      // Pending - User requested to hide this
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, size: 10, color: badgeColor),
          const SizedBox(width: 3),
          Text(
            badgeText,
            style: TextStyle(
              fontSize: 10,
              color: badgeColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaidByName extends StatefulWidget {
  final String roomId;
  final String uid;
  const _PaidByName({required this.uid, required this.roomId});

  @override
  State<_PaidByName> createState() => _PaidByNameState();
}

class _PaidByNameState extends State<_PaidByName> {
  String? _name;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    // Use cache if available
    final cached = ExpenseCard._nameCache[widget.uid];
    if (cached != null) {
      if (mounted) {
        setState(() {
          _name = cached;
          _loading = false;
        });
      }
      return;
    }

    if (widget.uid.startsWith('guest_')) {
      // Fetch from Room
      try {
        final fs = FirestoreService();
        final room = await fs.getRoom(widget.roomId);
        String? guestName;
        if (room != null && room['guests'] != null) {
          final guests = room['guests'] as Map<String, dynamic>;
          if (guests.containsKey(widget.uid)) {
            guestName = guests[widget.uid]['name'];
          }
        }

        final name = guestName != null ? '$guestName (Guest)' : 'Guest';
        ExpenseCard._nameCache[widget.uid] = name;
        if (mounted) {
          setState(() {
            _name = name;
            _loading = false;
          });
        }
      } catch (e) {
        if (mounted) setState(() => _loading = false);
      }
    } else {
      // Fetch User Profile
      FirestoreService().getUserDisplayName(widget.uid).then((value) {
        if (!mounted) return;
        final name = value ?? _shortUid(widget.uid);
        ExpenseCard._nameCache[widget.uid] = name;
        setState(() {
          _name = name;
          _loading = false;
        });
      });
    }
  }

  String _shortUid(String uid) {
    if (uid.length <= 12) return uid;
    return '${uid.substring(0, 6)}...${uid.substring(uid.length - 3)}';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.uid == 'guests_aggregate') {
      return Text(
        'Paid by: Guests',
        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final text = _loading ? 'Loading...' : (_name ?? _shortUid(widget.uid));
    return Text(
      'Paid by: $text',
      style: TextStyle(fontSize: 13, color: Colors.grey[600]),
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
  }
}

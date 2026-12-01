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
    final paidByUid = expense.paidBy;
    final dateOnly = Formatters.formatDate(expense.createdAt);
    final timeOnly = Formatters.formatTime(expense.createdAt);
    final amountText = Formatters.formatCurrency(expense.amount);
    final splitCount = expense.splitAmong.isNotEmpty
        ? expense.splitAmong.length
        : expense.splits.length;

    final paidByMe = currentUserUid != null && currentUserUid == paidByUid;
    final category =
        customCategory ?? ExpenseCategory.getCategory(expense.category);
    final catColor = Color(category.colorValue);
    final primaryColor = Theme.of(context).colorScheme.primary;

    // Personal impact calculation (works for single-payer, multi-payer, and unequal splits)
    final double myShare = currentUserUid != null
        ? (expense.splits[currentUserUid] ?? 0.0)
        : 0.0;
    final double myPaid = currentUserUid != null
        ? (expense.payers != null && expense.payers!.isNotEmpty
              ? (expense.payers![currentUserUid] ?? 0.0)
              : (paidByMe ? expense.amount : 0.0))
        : 0.0;
    final double netForMe = myPaid - myShare;

    String personalLabel;
    Color personalColor;
    if (currentUserUid == null) {
      personalLabel = splitCount > 1
          ? '${Formatters.formatCurrency(expense.amount / splitCount)}/person'
          : '1 person';
      personalColor = Colors.grey[600]!;
    } else if (netForMe > 0.01) {
      personalLabel = 'You get ${Formatters.formatCurrency(netForMe)}';
      personalColor = const Color(0xFF15803D);
    } else if (netForMe < -0.01) {
      personalLabel = 'You owe ${Formatters.formatCurrency(netForMe.abs())}';
      personalColor = const Color(0xFFDC2626);
    } else if (myShare > 0.01) {
      personalLabel = 'Your expense';
      personalColor = primaryColor;
    } else {
      personalLabel = 'Not involved';
      personalColor = Colors.grey[500]!;
    }

    final cardContent = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEDF0F7),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Icon + Title/Category + Amount
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            catColor,
                            catColor.withValues(alpha: 0.72),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: catColor.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          category.icon,
                          style: const TextStyle(fontSize: 21),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            expense.description,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                              color: Color(0xFF1A1F36),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  expense.category,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ),
                              _buildSettlementBadge(),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: paidByMe
                                ? const Color(0xFFE6EAFF)
                                : const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            amountText,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: paidByMe
                                  ? const Color(0xFF1E3A8A)
                                  : const Color(0xFF1A1F36),
                            ),
                          ),
                        ),
                        if (personalLabel.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: personalColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              personalLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: personalColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Bottom compact metadata strip (Paid by | Split count | Date)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        paidByMe
                            ? Icons.account_circle_rounded
                            : Icons.person_outline_rounded,
                        size: 14,
                        color: paidByMe ? primaryColor : Colors.grey[600],
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: paidByMe
                            ? Text(
                                'Paid by: You',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: primaryColor,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            : _PaidByName(
                                key: ValueKey('${expense.id}_$paidByUid'),
                                uid: paidByUid,
                                roomId: roomId,
                              ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAEBFF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.group_outlined,
                              size: 11,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '$splitCount ${splitCount == 1 ? 'user' : 'users'}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: primaryColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            dateOnly,
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                            ),
                          ),
                          Text(
                            timeOnly,
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey[500],
                              fontWeight: FontWeight.w500,
                              height: 1.2,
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
    );

    if (onDelete == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: cardContent,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Dismissible(
          key: ValueKey('expense_dismiss_${expense.id}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) async {
            onDelete!();
            return false;
          },
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                SizedBox(width: 6),
                Text(
                  'Delete',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          child: cardContent,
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
  const _PaidByName({super.key, required this.uid, required this.roomId});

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

  @override
  void didUpdateWidget(covariant _PaidByName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid || oldWidget.roomId != widget.roomId) {
      _name = null;
      _loading = true;
      _loadName();
    }
  }

  Future<void> _loadName() async {
    final targetUid = widget.uid;
    final targetRoomId = widget.roomId;

    // Use cache if available
    final cached = ExpenseCard._nameCache[targetUid];
    if (cached != null) {
      if (mounted && widget.uid == targetUid) {
        setState(() {
          _name = cached;
          _loading = false;
        });
      }
      return;
    }

    if (targetUid.startsWith('guest_')) {
      // Fetch from Room
      try {
        final fs = FirestoreService();
        final room = await fs.getRoom(targetRoomId);
        String? guestName;
        if (room != null && room['guests'] != null) {
          final guests = room['guests'] as Map<String, dynamic>;
          if (guests.containsKey(targetUid)) {
            guestName = guests[targetUid]['name'];
          }
        }

        final name = guestName != null ? '$guestName (Guest)' : 'Guest';
        ExpenseCard._nameCache[targetUid] = name;
        if (mounted && widget.uid == targetUid) {
          setState(() {
            _name = name;
            _loading = false;
          });
        }
      } catch (e) {
        if (mounted && widget.uid == targetUid) {
          setState(() => _loading = false);
        }
      }
    } else {
      // Fetch User Profile
      FirestoreService().getUserDisplayName(targetUid).then((value) {
        if (!mounted || widget.uid != targetUid) return;
        final name = value ?? _shortUid(targetUid);
        ExpenseCard._nameCache[targetUid] = name;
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

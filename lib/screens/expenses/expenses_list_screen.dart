import 'dart:async'; // Added for Timer
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:intl/intl.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/firestore_service.dart';
import '../../models/expense.dart';
import '../../models/room.dart';
import '../../widgets/expense_card.dart';
import '../../widgets/empty_state_illustration.dart';
import '../../constants.dart';
import 'add_expense_sheet.dart';
import 'expense_audit_log_screen.dart';
import 'expense_detail_popup.dart';
import 'balances_screen.dart';
import 'record_payment_screen.dart';
import 'payment_history_screen.dart';
import '../home/expense_analytics_screen.dart';
import '../../providers/auth_provider.dart';
import '../../services/subscription_service.dart';
import '../../services/expense_export_service.dart';
import '../../widgets/ad_banner_widget.dart';
import '../../widgets/video_ad_dialog.dart';

class ExpensesListScreen extends StatefulWidget {
  final String roomId;
  final String roomName;

  const ExpensesListScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  State<ExpensesListScreen> createState() => _ExpensesListScreenState();
}

class _ExpensesListScreenState extends State<ExpensesListScreen> {
  String? _selectedCategory; // null = All
  DateTimeRange? _selectedDateRange;
  String _sortBy = 'newest'; // newest, oldest, amount_high, amount_low
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _debounce;
  bool _isAutoCategorizing = false;
  bool _autoCategorizeTriggered = false;

  late final FirestoreService _fs;
  late final Stream<Map<String, dynamic>?> _roomStream;
  late Stream<List<Map<String, dynamic>>> _expensesStream;
  int? _expenseLimit = 60;
  double? _serverTotal;
  int _lastLoadedCount = -1;

  @override
  void initState() {
    super.initState();
    _fs = FirestoreService();
    _roomStream = _fs.streamRoomById(widget.roomId);
    _expensesStream = _fs.expensesForRoom(widget.roomId, limit: _expenseLimit);
    _refreshServerTotal();
  }

  Future<void> _refreshServerTotal() async {
    final total = await _fs.getRoomExpensesTotal(widget.roomId);
    if (mounted && total != null) {
      setState(() => _serverTotal = total);
    }
  }

  void _loadMoreExpenses() {
    if (_expenseLimit == null) return;
    setState(() {
      _expenseLimit = _expenseLimit! + 100;
      _expensesStream = _fs.expensesForRoom(
        widget.roomId,
        limit: _expenseLimit,
      );
    });
  }

  void _ensureAllExpensesLoaded() {
    if (_expenseLimit == null) return;
    setState(() {
      _expenseLimit = null;
      _expensesStream = _fs.expensesForRoom(widget.roomId);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (query.trim().isNotEmpty) {
        _ensureAllExpensesLoaded();
      }
      setState(() {
        _searchQuery = query;
      });
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final theme = Theme.of(context);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: _selectedDateRange,
      builder: (context, child) {
        return Theme(
          data: theme.copyWith(
            appBarTheme: theme.appBarTheme.copyWith(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              elevation: 0,
            ),
            colorScheme: theme.colorScheme.copyWith(
              surface: Colors.white,
              primary: theme.colorScheme.primary,
              onPrimary: Colors.white,
              onSurface: Colors.black,
              secondaryContainer: theme.colorScheme.primary.withValues(
                alpha: 0.1,
              ),
            ),
          ),
          child: child!,
        );
      },
      saveText: 'Save',
    );
    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).firebaseUser?.uid;

    return Stack(
      children: [
      Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        centerTitle: true,
        titleSpacing: 4,
        title: Center(
          child: Text(
            widget.roomName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15.5,
              height: 1.15,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
        actions: [
          // Cash / UPI Payments Pill
          _buildAppBarPill(
            tooltip: 'Cash / UPI Payments',
            icon: Icons.payments_outlined,
            iconColor: const Color(0xFF059669),
            backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PaymentHistoryScreen(roomId: widget.roomId),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          // Analytics Pill
          _buildAppBarPill(
            tooltip: 'Expense Analytics',
            icon: Icons.insights_rounded,
            iconColor: Theme.of(context).colorScheme.primary,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.1),
            onTap: _openAnalytics,
          ),
          const SizedBox(width: 6),
          // Balances Gradient Pill
          _buildAppBarPill(
            tooltip: 'Balances',
            icon: Icons.account_balance_wallet_rounded,
            iconColor: Colors.white,
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.primary,
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.78),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BalancesScreen(roomId: widget.roomId),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          // More Actions Menu (Room Activity, Export)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PopupMenuButton<String>(
              tooltip: 'More Options',
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              offset: const Offset(0, 44),
              onSelected: (value) {
                if (value == 'payments') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          PaymentHistoryScreen(roomId: widget.roomId),
                    ),
                  );
                } else if (value == 'activity') {
                  showVideoAd(
                    context,
                    onComplete: () {
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ExpenseAuditLogScreen(roomId: widget.roomId),
                        ),
                      );
                    },
                  );
                } else if (value == 'export') {
                  _handleExport(context);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'payments',
                  child: Row(
                    children: [
                      Icon(Icons.payments_outlined, size: 20),
                      SizedBox(width: 12),
                      Text('Cash / UPI Payments'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'activity',
                  child: Row(
                    children: [
                      Icon(Icons.history_rounded, size: 20),
                      SizedBox(width: 12),
                      Text('Room Activity'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'export',
                  child: Row(
                    children: [
                      Icon(Icons.file_download_outlined, size: 20),
                      SizedBox(width: 12),
                      Text('Export Report'),
                    ],
                  ),
                ),
              ],
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _roomStream,
        builder: (context, roomSnap) {
          final roomData = roomSnap.data;
          List<ExpenseCategory> customCategories = [];

          if (roomData != null) {
            final customCats = roomData['customCategories'] as List<dynamic>?;
            if (customCats != null) {
              customCategories = customCats.map((c) {
                final data = c as Map<String, dynamic>;
                return ExpenseCategory.createCustom(
                  data['name'] ?? 'Custom',
                  data['emoji'] ?? '🏷️',
                );
              }).toList();
            }
          }

          final allCategories = [
            ...ExpenseCategory.categories,
            ...customCategories,
          ];

          return StreamBuilder<List<Map<String, dynamic>>>(
            stream: _expensesStream,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snap.data ?? [];
              if (data.length != _lastLoadedCount) {
                _lastLoadedCount = data.length;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _refreshServerTotal();
                });
              }
              if ((_searchQuery.isNotEmpty || _hasActiveFilters) &&
                  _expenseLimit != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _ensureAllExpensesLoaded();
                });
              }
              final allExpenses = data
                  .map((m) => Expense.fromMap(m, m['id']))
                  .toList();

              // Filter by category if selected and search query and date range
              final expenses = allExpenses.where((e) {
                final matchesCategory =
                    _selectedCategory == null ||
                    e.category == _selectedCategory;

                final matchesSearch =
                    _searchQuery.isEmpty ||
                    e.description.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ||
                    e.amount.toString().contains(_searchQuery);

                bool matchesDate = true;
                if (_selectedDateRange != null) {
                  final start = _selectedDateRange!.start.copyWith(
                    hour: 0,
                    minute: 0,
                    second: 0,
                    millisecond: 0,
                    microsecond: 0,
                  );
                  final end = _selectedDateRange!.end.copyWith(
                    hour: 23,
                    minute: 59,
                    second: 59,
                    millisecond: 999,
                    microsecond: 999,
                  );
                  matchesDate =
                      e.createdAt.isAfter(
                        start.subtract(const Duration(milliseconds: 1)),
                      ) &&
                      e.createdAt.isBefore(
                        end.add(const Duration(milliseconds: 1)),
                      );
                }

                return matchesCategory && matchesSearch && matchesDate;
              }).toList();

              if (_sortBy == 'oldest') {
                expenses.sort((a, b) => a.createdAt.compareTo(b.createdAt));
              } else if (_sortBy == 'amount_high') {
                expenses.sort((a, b) => b.amount.compareTo(a.amount));
              } else if (_sortBy == 'amount_low') {
                expenses.sort((a, b) => a.amount.compareTo(b.amount));
              } else {
                expenses.sort((a, b) => b.createdAt.compareTo(a.createdAt));
              }

              double total = 0;
              for (final e in expenses) {
                total += e.amount;
              }
              final displayTotal =
                  (_searchQuery.isEmpty &&
                          !_hasActiveFilters &&
                          _serverTotal != null)
                      ? _serverTotal!
                      : total;

              final usedCategoryNames = allExpenses
                  .map((e) => e.category.trim())
                  .where((c) => c.isNotEmpty)
                  .toSet();
              final availableFilterCategories = [
                ...allCategories.where(
                  (c) => usedCategoryNames.contains(c.name),
                ),
                ...usedCategoryNames
                    .where((name) => !allCategories.any((c) => c.name == name))
                    .map(ExpenseCategory.getCategory),
              ];

              return CustomScrollView(
                slivers: [
                  // Total Card (above Search & Filter)
                  SliverToBoxAdapter(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Theme.of(context).colorScheme.primary,
                            Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.8),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Expenses',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              SizedBox(height: 4),
                            ],
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.currencySymbol,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                displayTotal.toStringAsFixed(2),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Search Bar + Filter Slider Button (like Community Market)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: TextField(
                                  controller: _searchController,
                                  style: const TextStyle(fontSize: 13.5),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: false,
                                    hintText: 'Search expenses...',
                                    hintStyle: TextStyle(
                                      color: Colors.grey[500],
                                      fontSize: 13,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.search_rounded,
                                      size: 19,
                                      color: Colors.grey[500],
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 36,
                                      minHeight: 36,
                                    ),
                                    suffixIcon:
                                        _searchController.text.isNotEmpty
                                        ? IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                            icon: Icon(
                                              Icons.close_rounded,
                                              size: 17,
                                              color: Colors.grey[600],
                                            ),
                                            onPressed: () {
                                              _searchController.clear();
                                              _onSearchChanged('');
                                              FocusScope.of(context).unfocus();
                                            },
                                          )
                                        : null,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 8,
                                    ),
                                  ),
                                  onChanged: (val) {
                                    setState(() {});
                                    _onSearchChanged(val);
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildFilterTriggerButton(availableFilterCategories),
                        ],
                      ),
                    ),
                  ),

                  // Active Filter Summary (shown only when a filter/sort is active)
                  if (_hasActiveFilters)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (_selectedCategory != null)
                              _buildActiveFilterBadge(
                                label:
                                    '${ExpenseCategory.getCategory(_selectedCategory!).icon} $_selectedCategory',
                                onRemove: () =>
                                    setState(() => _selectedCategory = null),
                              ),
                            if (_selectedDateRange != null)
                              _buildActiveFilterBadge(
                                label:
                                    '📅 ${DateFormat('dd/MM').format(_selectedDateRange!.start)} - ${DateFormat('dd/MM').format(_selectedDateRange!.end)}',
                                onRemove: () =>
                                    setState(() => _selectedDateRange = null),
                              ),
                            if (_sortBy != 'newest')
                              _buildActiveFilterBadge(
                                label: '↕ ${_sortLabel(_sortBy)}',
                                onRemove: () =>
                                    setState(() => _sortBy = 'newest'),
                              ),
                          ],
                        ),
                      ),
                    ),

                  // One-time Auto-Assign Categories banner for old rooms
                  if (roomData != null &&
                      roomData['autoCategorizedAt'] == null &&
                      !_autoCategorizeTriggered &&
                      !_isAutoCategorizing &&
                      allExpenses.any((e) => e.category == 'Other'))
                    SliverToBoxAdapter(
                      child: _buildAutoCategorizeBanner(
                        allExpenses.where((e) => e.category == 'Other').toList(),
                      ),
                    )
                  else if (_isAutoCategorizing)
                    SliverToBoxAdapter(
                      child: _buildAutoCategorizingProgressBanner(),
                    ),

                  // Expenses List or Empty State
                  if (expenses.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const EmptyStateIllustration(
                              kind: EmptyStateKind.expenses,
                              size: 136,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _searchQuery.isNotEmpty
                                  ? 'No matching expenses'
                                  : 'No expenses yet',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (_searchQuery.isEmpty)
                              Text(
                                'Use the add button below to record your first expense',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[500],
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.only(
                        bottom:
                            (_expenseLimit != null &&
                                    allExpenses.length >= _expenseLimit!)
                                ? 12
                                : 80,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, i) {
                          final e = expenses[i];
                          // Find category object
                          final catObj = allCategories.firstWhere(
                            (c) => c.name == e.category,
                            orElse: () => ExpenseCategory(
                              name: e.category,
                              icon: '🏷️',
                              colorValue: 0xFF9E9E9E,
                            ),
                          );

                          return ExpenseCard(
                            expense: e,
                            roomId: widget.roomId,
                            currentUserUid: uid,
                            highlightIfPaidByMe: true,
                            customCategory: catObj,
                            onTap: () => _showExpenseDetailPopup(context, e),
                            onDelete: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete Expense?'),
                                  content: const Text(
                                    'Are you sure you want to delete this expense? This action cannot be undone.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.red,
                                      ),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );

                              if (confirm == true) {
                                try {
                                  await _fs.deleteExpense(widget.roomId, e.id);
                                } catch (err) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Could not delete expense: $err',
                                        ),
                                        backgroundColor: Colors.redAccent,
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                          );
                        }, childCount: expenses.length),
                      ),
                    ),
                  if (_expenseLimit != null &&
                      allExpenses.length >= _expenseLimit!)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                        child: OutlinedButton.icon(
                          onPressed: _loadMoreExpenses,
                          icon: const Icon(Icons.expand_more_rounded),
                          label: const Text('Load older expenses'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 56),
        child: FloatingActionButton(
          onPressed: () {
            _showExpenseOptionsMenu(context);
          },
          elevation: 8,
          child: const Icon(Icons.add_rounded, size: 28),
        ),
      ),
    ),
    // Bottom Ad Banner
    const Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: AdBannerWidget(),
    ),
    ],
    );
  }

  void _showExpenseOptionsMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return Material(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.shopping_cart_rounded,
                    color: Colors.orange,
                  ),
                ),
                title: const Text(
                  'New Expense',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('A purchase made for the group'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          AddExpenseSheet(roomId: widget.roomId),
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.payments_rounded,
                    color: Colors.green,
                  ),
                ),
                title: const Text(
                  'Cash / UPI Payment',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Record a cash or UPI payment in the group'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) =>
                          RecordPaymentScreen(roomId: widget.roomId),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  void _showExpenseDetailPopup(BuildContext context, Expense expense) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) =>
            ExpenseDetailPopup(expense: expense, roomId: widget.roomId),
      ),
    ).then((result) {
      // Refresh if expense was edited
      if (result == true) {
        setState(() {});
      }
    });
  }

  Future<void> _handleExport(BuildContext context) async {
    final subService = Provider.of<SubscriptionService>(context, listen: false);
    if (!subService.isPremium) {
      Navigator.pushNamed(context, '/subscription');
      return;
    }

    if (!context.mounted) return;
    await _showExportOptions(context);
  }

  Future<void> _showExportOptions(BuildContext context) async {
    // Show export options
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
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
              const SizedBox(height: 20),
              const Text(
                'Export Expenses',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                title: const Text('Export as PDF'),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  await showVideoAd(
                    context,
                    onComplete: () async {
                      if (!mounted) return;
                      await _performExport(context, isPdf: true);
                    },
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.table_chart, color: Colors.green),
                title: const Text('Export as Excel'),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  await showVideoAd(
                    context,
                    onComplete: () async {
                      if (!mounted) return;
                      await _performExport(context, isPdf: false);
                    },
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _performExport(
    BuildContext context, {
    required bool isPdf,
  }) async {
    // Capture messenger before any async operations
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    try {
      // Show loading
      messenger.showSnackBar(
        const SnackBar(content: Text('Generating report...')),
      );

      final fs = FirestoreService();
      // Fetch specifically for export to ensure we have fresh data
      // We use the stream .first to get current snapshot
      final expensesMap = await fs.expensesForRoom(widget.roomId).first;

      final expenses = expensesMap
          .map((m) => Expense.fromMap(m, m['id']))
          .toList();

      if (expenses.isEmpty) {
        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(content: Text('No expenses to export!')),
        );
        return;
      }

      if (isPdf) {
        await ExpenseExportService.generateAndSharePDF(
          expenses: expenses,
          roomName: widget.roomName,
          currency: '₹', // Default currency
          memberNames: {},
        );
      } else {
        await ExpenseExportService.generateAndShareExcel(
          expenses: expenses,
          roomName: widget.roomName,
          currency: '₹', // Default currency
          memberNames: {},
        );
      }

      // Success handled by Share sheet opening, but we can clear snackbar
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildAppBarPill({
    required String tooltip,
    required IconData icon,
    required Color iconColor,
    Color? backgroundColor,
    Gradient? gradient,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: gradient == null ? backgroundColor : null,
              gradient: gradient,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
        ),
      ),
    );
  }

  Widget _buildAutoCategorizeBanner(List<Expense> uncategorized) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.auto_fix_high_rounded, color: primary, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Auto-Assign Categories',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E1B4B),
                  ),
                ),
                Text(
                  '${uncategorized.length} old expenses can be categorized once.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF4338CA),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _startAutoCategorizeOldExpenses(uncategorized),
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Auto Assign',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoCategorizingProgressBanner() {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: primary),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Auto-assigning categories to old expenses in background...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF312E81),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startAutoCategorizeOldExpenses(
    List<Expense> uncategorized,
  ) async {
    if (_isAutoCategorizing || uncategorized.isEmpty) return;

    setState(() {
      _isAutoCategorizing = true;
      _autoCategorizeTriggered = true;
    });

    final messenger = ScaffoldMessenger.of(context);
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // Mark room in Firestore — this triggers the server-side Cloud Function
    // `onRoomAutoCategorize` so it finishes even if the user closes the app!
    try {
      await FirebaseFirestore.instance
          .collection('rooms')
          .doc(widget.roomId)
          .update({
            'autoCategorizedAt': FieldValue.serverTimestamp(),
            if (uid != null) 'autoCategorizedBy': uid,
          });
      if (mounted) {
        setState(() => _isAutoCategorizing = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Auto-assign started! Categories will update in the background even if you close the app.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isAutoCategorizing = false;
          _autoCategorizeTriggered = false;
        });
        messenger.showSnackBar(
          SnackBar(content: Text('Could not start auto-assign: $e')),
        );
      }
    }
  }

  Future<void> _openAnalytics() async {
    final map = await _fs.getRoomById(widget.roomId);
    if (!mounted) return;
    final room = map != null
        ? Room.fromMap(map, widget.roomId)
        : Room(
            id: widget.roomId,
            name: widget.roomName,
            createdBy: '',
            members: const [],
            createdAt: DateTime.now(),
            joinCode: '',
          );
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ExpenseAnalyticsScreen(room: room)),
    );
  }

  bool get _hasActiveFilters =>
      _selectedCategory != null ||
      _selectedDateRange != null ||
      _sortBy != 'newest';

  String _sortLabel(String sort) {
    switch (sort) {
      case 'oldest':
        return 'Oldest First';
      case 'amount_high':
        return 'Amount: High to Low';
      case 'amount_low':
        return 'Amount: Low to High';
      default:
        return 'Newest First';
    }
  }

  Widget _buildFilterTriggerButton(List<ExpenseCategory> allCategories) {
    final primary = Theme.of(context).colorScheme.primary;
    final active = _hasActiveFilters;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        SizedBox(
          height: 44,
          child: Material(
            color: active ? primary.withValues(alpha: 0.14) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showExpenseFilterSheet(allCategories),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: active ? primary : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: active ? primary : const Color(0xFF0F172A),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Filter',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: active ? primary : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (active)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveFilterBadge({
    required String label,
    required VoidCallback onRemove,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: primary,
            ),
          ),
          const SizedBox(width: 5),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 14, color: primary),
          ),
        ],
      ),
    );
  }

  void _showExpenseFilterSheet(List<ExpenseCategory> allCategories) {
    final primary = Theme.of(context).colorScheme.primary;
    String tempSort = _sortBy;
    String? tempCategory = _selectedCategory;
    DateTimeRange? tempDateRange = _selectedDateRange;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Sort & Filter',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, anim1, anim2) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final screenWidth = MediaQuery.of(ctx).size.width;
            final drawerWidth = screenWidth * 0.82 > 330
                ? 330.0
                : screenWidth * 0.82;

            Widget buildSectionTitle(String title) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: Color(0xFF64748B),
                  ),
                ),
              );
            }

            Widget buildOptionTile({
              required String label,
              required bool selected,
              required VoidCallback onTap,
              IconData? icon,
              String? emoji,
              Color? activeColor,
            }) {
              final accent = activeColor ?? primary;
              return InkWell(
                onTap: onTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  color: selected
                      ? accent.withValues(alpha: 0.08)
                      : Colors.transparent,
                  child: Row(
                    children: [
                      if (emoji != null)
                        Text(emoji, style: const TextStyle(fontSize: 18))
                      else if (icon != null)
                        Icon(
                          icon,
                          size: 18,
                          color: selected ? accent : const Color(0xFF64748B),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected ? accent : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: selected ? accent : const Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                ),
              );
            }

            final now = DateTime.now();
            final thisMonthRange = DateTimeRange(
              start: DateTime(now.year, now.month, 1),
              end: now,
            );
            final last7DaysRange = DateTimeRange(
              start: now.subtract(const Duration(days: 6)),
              end: now,
            );

            bool isSameRange(DateTimeRange? a, DateTimeRange b) {
              if (a == null) return false;
              return a.start.year == b.start.year &&
                  a.start.month == b.start.month &&
                  a.start.day == b.start.day &&
                  a.end.year == b.end.year &&
                  a.end.month == b.end.month &&
                  a.end.day == b.end.day;
            }

            return Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: drawerWidth,
                height: double.infinity,
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 20,
                      offset: const Offset(-4, 0),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(24),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                    child: Column(
                      children: [
                        // Header
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                          child: Row(
                            children: [
                              Icon(Icons.tune_rounded, color: primary),
                              const SizedBox(width: 8),
                              const Text(
                                'Sort & Filter',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () {
                                  tempSort = 'newest';
                                  tempCategory = null;
                                  tempDateRange = null;
                                  setSheetState(() {});
                                  setState(() {
                                    _sortBy = 'newest';
                                    _selectedCategory = null;
                                    _selectedDateRange = null;
                                  });
                                },
                                child: const Text('Reset'),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFF64748B),
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),

                        // Scrollable Instant-Apply Sections
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.only(bottom: 24),
                            children: [
                              buildSectionTitle('Sort By'),
                              for (final opt in [
                                ('newest', 'Newest First', Icons.schedule_rounded),
                                ('oldest', 'Oldest First', Icons.history_rounded),
                                (
                                  'amount_high',
                                  'Amount: High to Low',
                                  Icons.arrow_downward_rounded,
                                ),
                                (
                                  'amount_low',
                                  'Amount: Low to High',
                                  Icons.arrow_upward_rounded,
                                ),
                              ])
                                buildOptionTile(
                                  label: opt.$2,
                                  icon: opt.$3,
                                  selected: tempSort == opt.$1,
                                  onTap: () {
                                    tempSort = opt.$1;
                                    setSheetState(() {});
                                    setState(() => _sortBy = opt.$1);
                                  },
                                ),

                              const Divider(height: 20, color: Color(0xFFE2E8F0)),
                              buildSectionTitle('Date Range'),
                              buildOptionTile(
                                label: 'All Dates',
                                icon: Icons.all_inclusive_rounded,
                                selected: tempDateRange == null,
                                onTap: () {
                                  tempDateRange = null;
                                  setSheetState(() {});
                                  setState(() => _selectedDateRange = null);
                                },
                              ),
                              buildOptionTile(
                                label: 'Last 7 Days',
                                icon: Icons.date_range_rounded,
                                selected: isSameRange(
                                  tempDateRange,
                                  last7DaysRange,
                                ),
                                onTap: () {
                                  tempDateRange = last7DaysRange;
                                  setSheetState(() {});
                                  setState(
                                    () => _selectedDateRange = last7DaysRange,
                                  );
                                },
                              ),
                              buildOptionTile(
                                label: 'This Month',
                                icon: Icons.calendar_month_rounded,
                                selected: isSameRange(
                                  tempDateRange,
                                  thisMonthRange,
                                ),
                                onTap: () {
                                  tempDateRange = thisMonthRange;
                                  setSheetState(() {});
                                  setState(
                                    () => _selectedDateRange = thisMonthRange,
                                  );
                                },
                              ),
                              buildOptionTile(
                                label: tempDateRange != null &&
                                        !isSameRange(
                                          tempDateRange,
                                          last7DaysRange,
                                        ) &&
                                        !isSameRange(
                                          tempDateRange,
                                          thisMonthRange,
                                        )
                                    ? 'Custom (${DateFormat('dd/MM').format(tempDateRange!.start)} - ${DateFormat('dd/MM').format(tempDateRange!.end)})'
                                    : 'Custom Date Range...',
                                icon: Icons.edit_calendar_rounded,
                                selected: tempDateRange != null &&
                                    !isSameRange(
                                      tempDateRange,
                                      last7DaysRange,
                                    ) &&
                                    !isSameRange(tempDateRange, thisMonthRange),
                                onTap: () async {
                                  await _pickDateRange();
                                  tempDateRange = _selectedDateRange;
                                  if (ctx.mounted) setSheetState(() {});
                                },
                              ),

                              const Divider(height: 20, color: Color(0xFFE2E8F0)),
                              buildSectionTitle('Category'),
                              buildOptionTile(
                                label: 'All Categories',
                                icon: Icons.grid_view_rounded,
                                selected: tempCategory == null,
                                onTap: () {
                                  tempCategory = null;
                                  setSheetState(() {});
                                  setState(() => _selectedCategory = null);
                                },
                              ),
                              ...allCategories.map(
                                (cat) => buildOptionTile(
                                  label: cat.name,
                                  emoji: cat.icon,
                                  activeColor: Color(cat.colorValue),
                                  selected: tempCategory == cat.name,
                                  onTap: () {
                                    tempCategory = tempCategory == cat.name
                                        ? null
                                        : cat.name;
                                    setSheetState(() {});
                                    setState(
                                      () => _selectedCategory = tempCategory,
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
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim1, anim2, child) {
        final offsetAnim = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOutCubic));
        return SlideTransition(position: offsetAnim, child: child);
      },
    );
  }
}

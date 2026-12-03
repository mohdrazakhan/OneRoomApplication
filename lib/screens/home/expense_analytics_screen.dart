// ignore_for_file: avoid_print
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../widgets/safe_web_image.dart';
import '../../widgets/ad_banner_widget.dart';
import '../../widgets/empty_state_illustration.dart';
import '../../models/room.dart';
import '../../models/expense.dart';
import '../../services/firestore_service.dart';

enum _AnalyticsMode { spender, consumer, category }

class ExpenseAnalyticsScreen extends StatefulWidget {
  final Room room;

  const ExpenseAnalyticsScreen({super.key, required this.room});

  @override
  State<ExpenseAnalyticsScreen> createState() => _ExpenseAnalyticsScreenState();
}

class _ExpenseAnalyticsScreenState extends State<ExpenseAnalyticsScreen> {
  final _firestoreService = FirestoreService();
  Map<String, Map<String, dynamic>> _memberProfiles = {};
  Map<String, double> _memberExpenses = {}; // Paid by member
  Map<String, double> _memberConsumed = {}; // Consumed by member
  Map<String, double> _categoryExpenses = {}; // Spent by category
  double _totalExpenditure = 0.0;
  int _totalTransactions = 0;
  bool _isLoading = true;
  int _touchedIndex = -1;
  _AnalyticsMode _mode = _AnalyticsMode.spender;

  // Date filtering
  DateTime? _selectedMonth; // null = All Time
  List<DateTime> _availableMonths = [];
  List<Expense> _allExpenses = [];
  StreamSubscription<List<Expense>>? _expensesSub;

  final List<Color> _chartColors = const [
    Color(0xFF6366F1), // Indigo
    Color(0xFFEC4899), // Pink
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFF3B82F6), // Blue
    Color(0xFF8B5CF6), // Violet
    Color(0xFFEF4444), // Red
    Color(0xFF14B8A6), // Teal
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _expensesSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final profiles = await _firestoreService.getUsersProfiles(
        widget.room.members,
      );
      if (!mounted) return;
      setState(() {
        _memberProfiles = profiles;
      });

      await _expensesSub?.cancel();
      _expensesSub = _firestoreService.getExpenses(widget.room.id).listen(
        (expenses) {
          if (!mounted) return;
          final Set<DateTime> months = {};
          for (var e in expenses) {
            months.add(DateTime(e.createdAt.year, e.createdAt.month));
          }
          final sortedMonths = months.toList()..sort((a, b) => b.compareTo(a));

          setState(() {
            _allExpenses = expenses;
            _availableMonths = sortedMonths;
          });
          _calculateStats();
        },
        onError: (e) {
          print('❌ Error streaming analytics data: $e');
          if (mounted) {
            setState(() => _isLoading = false);
          }
        },
      );
    } catch (e) {
      print('❌ Error loading analytics data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _calculateStats() {
    final filteredExpenses = _selectedMonth == null
        ? _allExpenses
        : _allExpenses
              .where(
                (e) =>
                    e.createdAt.year == _selectedMonth!.year &&
                    e.createdAt.month == _selectedMonth!.month,
              )
              .toList();

    final Map<String, double> expensesByMember = {};
    final Map<String, double> consumedByMember = {};
    final Map<String, double> byCategory = {};

    for (final expense in filteredExpenses) {
      // Spending (multi-payer aware)
      final payers = expense.effectivePayers();
      payers.forEach((uid, paidAmt) {
        String payerKey = uid;
        if (payerKey.startsWith('guest_')) {
          payerKey = 'guests_aggregate';
        }
        expensesByMember[payerKey] =
            (expensesByMember[payerKey] ?? 0.0) + paidAmt;
      });

      // Consumption
      if (expense.splits.isNotEmpty) {
        expense.splits.forEach((uid, amount) {
          String consumerKey = uid;
          if (consumerKey.startsWith('guest_')) {
            consumerKey = 'guests_aggregate';
          }
          consumedByMember[consumerKey] =
              (consumedByMember[consumerKey] ?? 0.0) + amount;
        });
      }

      // Category
      final catName = expense.category.trim().isEmpty
          ? 'Other'
          : expense.category.trim();
      byCategory[catName] = (byCategory[catName] ?? 0.0) + expense.amount;
    }

    final total = filteredExpenses.fold<double>(
      0.0,
      (sum, exp) => sum + exp.amount,
    );

    setState(() {
      _memberExpenses = expensesByMember;
      _memberConsumed = consumedByMember;
      _categoryExpenses = byCategory;
      _totalExpenditure = total;
      _totalTransactions = filteredExpenses.length;
      _touchedIndex = -1;
      _isLoading = false;
    });
  }

  Map<String, double> get _activeData {
    switch (_mode) {
      case _AnalyticsMode.spender:
        return _memberExpenses;
      case _AnalyticsMode.consumer:
        return _memberConsumed;
      case _AnalyticsMode.category:
        return _categoryExpenses;
    }
  }

  List<MapEntry<String, double>> get _sortedActiveEntries {
    final entries = _activeData.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  String _getMemberDisplayName(String uid) {
    if (uid == 'guests_aggregate') return 'Guests';
    final profile = _memberProfiles[uid];
    if (profile == null) {
      return 'Member ${uid.length >= 4 ? uid.substring(0, 4) : uid}';
    }

    if (profile['displayName'] != null &&
        profile['displayName'].toString().isNotEmpty) {
      return profile['displayName'];
    }

    if (profile['email'] != null) {
      final email = profile['email'].toString();
      return email.split('@')[0];
    }

    return 'Member ${uid.length >= 4 ? uid.substring(0, 4) : uid}';
  }

  String _getEntryLabel(String key) {
    if (_mode == _AnalyticsMode.category) return key;
    return _getMemberDisplayName(key);
  }

  Color _getEntryColor(String key, int index) {
    if (_mode == _AnalyticsMode.category) {
      return Color(ExpenseCategory.getCategory(key).colorValue);
    }
    return _chartColors[index % _chartColors.length];
  }

  String _formatAmount(double value) {
    final formatter = NumberFormat('#,##0.##');
    return '${widget.room.currency}${formatter.format(value)}';
  }

  String _formatAmountFull(double value) {
    final formatter = NumberFormat('#,##0.00');
    return '${widget.room.currency}${formatter.format(value)}';
  }

  List<PieChartSectionData> _getPieChartSections(
    List<MapEntry<String, double>> sortedEntries,
  ) {
    final sections = <PieChartSectionData>[];
    final total = _totalExpenditure > 0 ? _totalExpenditure : 1.0;

    for (var index = 0; index < sortedEntries.length; index++) {
      final entry = sortedEntries[index];
      final percentage = (entry.value / total) * 100;
      final isTouched = index == _touchedIndex;
      final color = _getEntryColor(entry.key, index);

      sections.add(
        PieChartSectionData(
          color: color,
          value: entry.value,
          title: percentage >= 6 ? '${percentage.toStringAsFixed(0)}%' : '',
          radius: isTouched ? 50.0 : 42.0,
          titleStyle: TextStyle(
            fontSize: isTouched ? 14.0 : 12.0,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            shadows: const [Shadow(color: Colors.black26, blurRadius: 3)],
          ),
        ),
      );
    }
    return sections;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text(
          'Expense Analytics',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 19,
            color: Color(0xFF0F172A),
          ),
        ),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: const Color(0xFFF6F7FB),
        foregroundColor: const Color(0xFF0F172A),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                _buildMonthSelector(),
                if (_availableMonths.isNotEmpty) const SizedBox(height: 14),
                _buildTotalSummaryCard(),
                const SizedBox(height: 18),
                _buildToggleButtons(),
                const SizedBox(height: 18),
                _buildPieChartCard(),
                const SizedBox(height: 18),
                _buildDetailedList(),
              ],
            ),
    );
  }

  Widget _buildMonthSelector() {
    if (_availableMonths.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildFilterPill(
            label: 'All Time',
            isSelected: _selectedMonth == null,
            onTap: () {
              if (_selectedMonth != null) {
                setState(() => _selectedMonth = null);
                _calculateStats();
              }
            },
          ),
          ..._availableMonths.map((date) {
            final label = DateFormat('MMM yyyy').format(date);
            final isSelected =
                _selectedMonth != null &&
                _selectedMonth!.year == date.year &&
                _selectedMonth!.month == date.month;
            return _buildFilterPill(
              label: label,
              isSelected: isSelected,
              onTap: () {
                setState(() {
                  _selectedMonth = isSelected ? null : date;
                });
                _calculateStats();
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: isSelected ? primary : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected ? primary : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected) ...[
                  const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTotalSummaryCard() {
    final memberCount = _memberExpenses.length;
    final avgPerTxn = _totalTransactions > 0
        ? _totalExpenditure / _totalTransactions
        : 0.0;
    final periodLabel = _selectedMonth == null
        ? 'All Time'
        : DateFormat('MMMM yyyy').format(_selectedMonth!);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5B5FE8), Color(0xFF7C3AED)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5B5FE8).withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: -24,
              top: -24,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -36,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              periodLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.insights_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Total Expenditure',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatAmountFull(_totalExpenditure),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildHeroStat(
                          icon: Icons.receipt_long_rounded,
                          label: _totalTransactions == 1 ? 'Txn' : 'Txns',
                          value: '$_totalTransactions',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildHeroStat(
                          icon: Icons.group_rounded,
                          label: memberCount == 1 ? 'Member' : 'Members',
                          value: '$memberCount',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildHeroStat(
                          icon: Icons.trending_up_rounded,
                          label: 'Avg / Txn',
                          value: _formatAmount(avgPerTxn),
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
    );
  }

  Widget _buildHeroStat({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: Colors.white70),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggleButtons() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _buildSegmentTab(
            mode: _AnalyticsMode.spender,
            icon: Icons.payments_outlined,
            label: 'Spender',
            activeColor: const Color(0xFF5B5FE8),
          ),
          _buildSegmentTab(
            mode: _AnalyticsMode.consumer,
            icon: Icons.pie_chart_outline_rounded,
            label: 'Consumer',
            activeColor: const Color(0xFF7C3AED),
          ),
          _buildSegmentTab(
            mode: _AnalyticsMode.category,
            icon: Icons.category_outlined,
            label: 'Category',
            activeColor: const Color(0xFF0EA5E9),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentTab({
    required _AnalyticsMode mode,
    required IconData icon,
    required String label,
    required Color activeColor,
  }) {
    final isActive = _mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_mode != mode) {
            setState(() {
              _mode = mode;
              _touchedIndex = -1;
            });
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive ? Colors.white : const Color(0xFF64748B),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isActive ? Colors.white : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPieChartCard() {
    final sortedEntries = _sortedActiveEntries;
    if (sortedEntries.isEmpty) {
      return _buildEmptyState();
    }

    final title = switch (_mode) {
      _AnalyticsMode.spender => 'Spending Distribution',
      _AnalyticsMode.consumer => 'Consumption Distribution',
      _AnalyticsMode.category => 'Category Distribution',
    };

    final accentColor = switch (_mode) {
      _AnalyticsMode.spender => const Color(0xFF5B5FE8),
      _AnalyticsMode.consumer => const Color(0xFF7C3AED),
      _AnalyticsMode.category => const Color(0xFF0EA5E9),
    };

    final hasTouched =
        _touchedIndex >= 0 && _touchedIndex < sortedEntries.length;
    final centerTitle = hasTouched
        ? _getEntryLabel(sortedEntries[_touchedIndex].key)
        : 'Total';
    final centerAmount = hasTouched
        ? _formatAmount(sortedEntries[_touchedIndex].value)
        : _formatAmount(_totalExpenditure);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.donut_large_rounded,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Text(
                'Tap slice',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.grey[500],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    pieTouchData: PieTouchData(
                      touchCallback: (FlTouchEvent event, pieTouchResponse) {
                        setState(() {
                          if (!event.isInterestedForInteractions ||
                              pieTouchResponse == null ||
                              pieTouchResponse.touchedSection == null) {
                            return;
                          }
                          _touchedIndex = pieTouchResponse
                              .touchedSection!
                              .touchedSectionIndex;
                        });
                      },
                    ),
                    sectionsSpace: 3,
                    centerSpaceRadius: 62,
                    sections: _getPieChartSections(sortedEntries),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerAmount,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildLegend(sortedEntries),
        ],
      ),
    );
  }

  Widget _buildLegend(List<MapEntry<String, double>> sortedEntries) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: sortedEntries.asMap().entries.map((entry) {
        final index = entry.key;
        final item = entry.value;
        final label = _getEntryLabel(item.key);
        final color = _getEntryColor(item.key, index);
        final isSelected = index == _touchedIndex;
        final emoji = _mode == _AnalyticsMode.category
            ? ExpenseCategory.getCategory(item.key).icon
            : null;

        return GestureDetector(
          onTap: () {
            setState(() {
              _touchedIndex = isSelected ? -1 : index;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? color.withValues(alpha: 0.16)
                  : color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected ? color : color.withValues(alpha: 0.25),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (emoji != null) ...[
                  Text(emoji, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 5),
                ] else ...[
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDetailedList() {
    final sortedEntries = _sortedActiveEntries;
    if (sortedEntries.isEmpty) {
      return const SizedBox.shrink();
    }

    final headerTitle = switch (_mode) {
      _AnalyticsMode.spender => 'Spender Breakdown',
      _AnalyticsMode.consumer => 'Consumer Breakdown',
      _AnalyticsMode.category => 'Category Breakdown',
    };

    final topBadgeLabel = switch (_mode) {
      _AnalyticsMode.spender => 'Top Spender',
      _AnalyticsMode.consumer => 'Top Consumer',
      _AnalyticsMode.category => 'Top Category',
    };

    final accentColor = switch (_mode) {
      _AnalyticsMode.spender => const Color(0xFF5B5FE8),
      _AnalyticsMode.consumer => const Color(0xFF7C3AED),
      _AnalyticsMode.category => const Color(0xFF0EA5E9),
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.leaderboard_rounded,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                headerTitle,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...sortedEntries.asMap().entries.expand((entry) {
            final index = entry.key;
            final item = entry.value;
            final label = _getEntryLabel(item.key);
            final amount = item.value;
            final total = _totalExpenditure > 0 ? _totalExpenditure : 1.0;
            final percentage = (amount / total) * 100;
            final color = _getEntryColor(item.key, index);

            final row = Column(
              children: [
                if (index > 0)
                  Divider(height: 22, color: Colors.grey.withValues(alpha: 0.14)),
                Row(
                  children: [
                    // Rank pill
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: index == 0
                            ? const Color(0xFFF59E0B)
                            : color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: index == 0 ? Colors.white : color,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Avatar or Category Emoji Badge
                    if (_mode == _AnalyticsMode.category)
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          ExpenseCategory.getCategory(item.key).icon,
                          style: const TextStyle(fontSize: 20),
                        ),
                      )
                    else
                      _buildMemberAvatar(item.key, label, color),
                    const SizedBox(width: 12),

                    // Name + progress bar
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: (percentage / 100).clamp(0.0, 1.0),
                                    backgroundColor: const Color(0xFFF1F5F9),
                                    valueColor: AlwaysStoppedAnimation(color),
                                    minHeight: 7,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${percentage.toStringAsFixed(1)}%',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Amount + Top badge
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _formatAmountFull(amount),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: color,
                          ),
                        ),
                        if (index == 0)
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              topBadgeLabel,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            );

            final adInsertIndex = sortedEntries.length > 2 ? 1 : 0;
            if (index == adInsertIndex) {
              return <Widget>[row, _buildSponsoredMemberAdRow()];
            }
            return <Widget>[row];
          }),
        ],
      ),
    );
  }

  Widget _buildMemberAvatar(String uid, String memberName, Color color) {
    final profile = _memberProfiles[uid];
    final photoUrl = profile?['photoUrl'] as String?;

    return CircleAvatar(
      radius: 21,
      backgroundColor: uid == 'guests_aggregate'
          ? Colors.orange.withValues(alpha: 0.12)
          : photoUrl != null
          ? Colors.transparent
          : color.withValues(alpha: 0.14),
      child: uid == 'guests_aggregate'
          ? const Icon(Icons.people_rounded, color: Colors.orange, size: 20)
          : photoUrl != null
          ? ClipOval(
              child: SafeWebImage(
                photoUrl,
                width: 42,
                height: 42,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Center(
                    child: Text(
                      memberName.isNotEmpty
                          ? memberName.substring(0, 1).toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: color,
                      ),
                    ),
                  );
                },
              ),
            )
          : Text(
              memberName.isNotEmpty
                  ? memberName.substring(0, 1).toUpperCase()
                  : '?',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: color,
              ),
            ),
    );
  }

  Widget _buildSponsoredMemberAdRow() {
    return Column(
      children: [
        Divider(height: 24, color: Colors.grey.withValues(alpha: 0.14)),
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Icon(
                  Icons.campaign_rounded,
                  size: 15,
                  color: Colors.orange,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Sponsored',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Color(0xFF475569),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AdBannerWidget(),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const EmptyStateIllustration(
            kind: EmptyStateKind.expenses,
            size: 120,
          ),
          const SizedBox(height: 14),
          const Text(
            'No Expenses Yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add expenses to see spending, consumption, and category insights.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }
}

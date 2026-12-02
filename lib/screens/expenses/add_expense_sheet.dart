// lib/screens/expenses/add_expense_sheet.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:image_picker/image_picker.dart';
// import 'dart:io'; // Removed for web support
import 'dart:io'
    show
        File; // Optional if needed for non-web specific logic, otherwise handled by XFile/CrossPlatform wrappers. keeping for now if used elsewhere but we aim to remove.

import '../../models/expense.dart';
import '../../services/firestore_service.dart';
import '../../utils/category_predictor.dart';
import '../../widgets/safe_web_image.dart';

enum SplitMethod { equal, percentage, exact }

class AddExpenseSheet extends StatefulWidget {
  final String roomId;
  final Expense? expense;

  const AddExpenseSheet({super.key, required this.roomId, this.expense});

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _descriptionFocusNode = FocusNode();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();

  // State
  bool _isLoading = false;
  XFile? _receiptImage;

  List<String> _allParticipantUids = []; // Room participants
  Map<String, String> _memberNames = {}; // uid -> name
  Map<String, String?> _memberPhotos = {}; // uid -> photoUrl
  bool _membersLoaded = false;

  // Selections
  String _selectedCategory = 'Other';
  bool _categoryManuallySelected = false;
  String? _selectedPayer; // null = current user initially
  bool _isMultiPayer = false;
  Map<String, double> _payersMap = {}; // uid -> amount
  final Set<String> _manuallyEditedPayers = {}; // Track who was manually edited
  SplitMethod _splitMethod = SplitMethod.equal;

  // Split Data
  Set<String> _selectedSplitMembers = {}; // For Equal split
  bool _showEqualExtras = false;
  final Map<String, double> _equalExtraSplits = {};
  final Map<String, TextEditingController> _equalExtraControllers = {};
  final Map<String, double> _percentageSplits = {};
  Set<String> _selectedPercentMembers = {};
  final Set<String> _manuallyEditedPercent = {};
  final Map<String, TextEditingController> _percentControllers = {};
  Map<String, double> _exactSplits = {};
  Set<String> _selectedExactMembers = {};
  final Set<String> _manuallyEditedExact = {};
  final Map<String, TextEditingController> _exactControllers = {};

  // Custom Categories
  List<ExpenseCategory> _customCategories = [];

  // Controllers for multi-payer inputs to allow live updates
  final Map<String, TextEditingController> _payerControllers = {};
  Timer? _aiPredictDebounce;

  @override
  void initState() {
    super.initState();
    if (widget.expense != null) {
      _categoryManuallySelected = true;
    }
    _descriptionFocusNode.addListener(_onDescriptionFocusChanged);
    CategoryPredictor.warmUp(roomId: widget.roomId);
    _loadRoomData();
  }

  Future<void> _loadRoomData() async {
    final firestore = context.read<FirestoreService>();
    final room = await firestore.getRoom(widget.roomId);

    if (room != null) {
      // Load Custom Categories
      final customCats = room['customCategories'] as List<dynamic>?;
      if (customCats != null) {
        _customCategories = customCats.map((c) {
          final data = c as Map<String, dynamic>;
          return ExpenseCategory.createCustom(
            data['name'] ?? 'Custom',
            data['emoji'] ?? '🏷️',
          );
        }).toList();
      }

      final listA = room['memberUids'];
      final listB = room['members'];
      final legacyMemberUids = listA is List ? [...listA.cast<String>()] : [];
      final currentMembers = listB is List ? [...listB.cast<String>()] : [];

      // Prefer current room membership, then include any legacy entries for backward compatibility.
      final uids = <String>{...currentMembers, ...legacyMemberUids}.toList();

      // Fetch profiles to get names & photos for dropdowns/chips
      final profiles = await firestore.getUsersProfiles(uids);
      final names = <String, String>{};
      final photos = <String, String?>{};

      for (var uid in uids) {
        final p = profiles[uid];
        String name = 'Unknown';
        if (p != null) {
          name =
              p['displayName'] ??
              p['name'] ??
              (p['email'] != null ? (p['email'] as String).split('@')[0] : uid);
          photos[uid] = (p['photoUrl'] ?? p['photoURL']) as String?;
        }
        names[uid] = name;
      }

      // Load Guests
      final guestsMap = room['guests'] as Map<String, dynamic>?;
      final guestUids = <String>[];

      if (guestsMap != null) {
        guestsMap.forEach((guestId, data) {
          if (data['isActive'] == true) {
            final name = data['name'] ?? 'Guest';

            // Only include if editing an expense where guest is already involved
            bool keep = false;

            if (widget.expense != null) {
              final e = widget.expense!;
              if (e.paidBy == guestId) keep = true;
              if (e.payers?.containsKey(guestId) == true) keep = true;
              if (e.splits.containsKey(guestId)) keep = true;
            }

            if (keep) {
              guestUids.add(guestId);
              names[guestId] = name;
            }
          }
        });
      }

      if (mounted) {
        setState(() {
          _allParticipantUids = [...uids, ...guestUids];
          _memberNames = names;
          _memberPhotos = photos;
          _membersLoaded = true;

          _initializeFromExpense();
        });
      }
    }
  }

  void _initializeFromExpense() {
    final currentUser = FirebaseAuth.instance.currentUser?.uid;

    if (widget.expense != null) {
      final e = widget.expense!;
      _descriptionController.text = e.description;
      _amountController.text = e.amount.toString();
      _notesController.text = e.notes ?? '';
      _selectedCategory = e.category;
      _categoryManuallySelected = true;

      // Payer Logic
      if (e.payers != null && e.payers!.length > 1) {
        _isMultiPayer = true;
        _payersMap = Map.from(e.payers!);
        _selectedPayer = null;
      } else {
        _isMultiPayer = false;
        _selectedPayer = e.paidBy;
        _payersMap = {};
      }

      // Determine split method
      bool allEqual = true;
      if (e.splitAmong.isNotEmpty) {
        final expected = e.amount / e.splitAmong.length;
        for (var uid in e.splitAmong) {
          final amt = e.splits[uid] ?? 0;
          if ((amt - expected).abs() > 0.1) {
            allEqual = false;
            break;
          }
        }
      }

      if (allEqual) {
        _splitMethod = SplitMethod.equal;
        _selectedSplitMembers = Set.from(e.splitAmong);
      } else {
        _splitMethod = SplitMethod.exact;
        _exactSplits = Map.from(e.splits);
        _selectedSplitMembers = Set.from(e.splitAmong); // Keep for consistency
      }

      // If membership changed, sanitize stale payer/split selections.
      if (_selectedPayer != null &&
          !_allParticipantUids.contains(_selectedPayer)) {
        _selectedPayer = _allParticipantUids.isNotEmpty
            ? _allParticipantUids.first
            : null;
      }
      _selectedSplitMembers = _selectedSplitMembers
          .where(_allParticipantUids.contains)
          .toSet();
    } else {
      // New Expense Defaults
      if (currentUser != null && _allParticipantUids.contains(currentUser)) {
        _selectedPayer = currentUser;
      } else {
        _selectedPayer = _allParticipantUids.isNotEmpty
            ? _allParticipantUids.first
            : null;
      }
      if (_allParticipantUids.isNotEmpty) {
        _selectedSplitMembers = Set.from(_allParticipantUids);
      }
    }
  }

  @override
  void dispose() {
    _aiPredictDebounce?.cancel();
    _descriptionFocusNode.removeListener(_onDescriptionFocusChanged);
    _descriptionFocusNode.dispose();
    _descriptionController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    for (var c in _payerControllers.values) {
      c.dispose();
    }
    for (var c in _percentControllers.values) {
      c.dispose();
    }
    for (var c in _exactControllers.values) {
      c.dispose();
    }
    for (var c in _equalExtraControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Check local cache/keywords immediately, and debounce DB/AI lookup after typing pauses.
  void _onProductNameChanged(String val) {
    if (_categoryManuallySelected) return;

    final localCategory = CategoryPredictor.predictLocal(
      val,
      roomId: widget.roomId,
    );
    if (localCategory != _selectedCategory) {
      setState(() => _selectedCategory = localCategory);
    }
  }

  Future<void> _predictCategoryFromDbOrAi(String trimmed) async {
    final aiCategory = await CategoryPredictor.predictWithAiFallback(
      trimmed,
      roomId: widget.roomId,
    );
    if (!mounted || _categoryManuallySelected) return;
    if (_descriptionController.text.trim() != trimmed) return;
    if (aiCategory != 'Other' && aiCategory != _selectedCategory) {
      setState(() => _selectedCategory = aiCategory);
    }
  }

  /// Also resolve DB/AI when the user leaves the Name of Product field.
  Future<void> _onDescriptionFocusChanged() async {
    if (_descriptionFocusNode.hasFocus || _categoryManuallySelected) return;
    _aiPredictDebounce?.cancel();
    final trimmed = _descriptionController.text.trim();
    if (trimmed.length < 2) return;

    final localCategory = CategoryPredictor.predictLocal(
      trimmed,
      roomId: widget.roomId,
    );
    if (localCategory != 'Other') {
      if (localCategory != _selectedCategory && mounted) {
        setState(() => _selectedCategory = localCategory);
      }
      return;
    }

    await _predictCategoryFromDbOrAi(trimmed);
  }

  String _formatPercent(double val) {
    if ((val - val.roundToDouble()).abs() < 0.005) {
      return val.round().toString();
    }
    return val.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  TextEditingController _getPercentController(String uid, double percent) {
    if (!_percentControllers.containsKey(uid)) {
      _percentControllers[uid] = TextEditingController(
        text: _formatPercent(percent),
      );
    }
    return _percentControllers[uid]!;
  }

  TextEditingController _getExactController(String uid, double amount) {
    if (!_exactControllers.containsKey(uid)) {
      _exactControllers[uid] = TextEditingController(
        text: _formatPercent(amount),
      );
    }
    return _exactControllers[uid]!;
  }

  TextEditingController _getPayerController(String uid, double amount) {
    if (!_payerControllers.containsKey(uid)) {
      _payerControllers[uid] = TextEditingController(
        text: amount.toStringAsFixed(2),
      );
    }
    // Update if needed - BUT handle caret position if user is typing?
    // Actually, if we use controller, we should ONLY update it programmatically
    // when the logic changes the value, NOT when the user types (which updates the controller automatically).
    // So distinct check is important.

    // However, since we rebuild on setState, we need to make sure we don't overwrite user's typing
    // if this rebuild was caused by their typing.
    // Ideally, _distributeRemaining updates the map, and we syncing map -> controller for AUTO fields.
    // For manual fields, the controller is master for the moment.

    return _payerControllers[uid]!;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final isEdit = widget.expense != null;

    if (!_membersLoaded) {
      return Scaffold(
        backgroundColor: const Color(0xFFF4F6FC),
        appBar: AppBar(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          title: Text(isEdit ? 'Edit Expense' : 'Add Expense'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      body: Column(
        children: [
          // Full-page Gradient Header
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primaryColor,
                  Color.lerp(primaryColor, Colors.indigo, 0.25)!,
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 16, 16),
                child: Row(
                  children: [
                    Material(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEdit
                            ? Icons.edit_note_rounded
                            : Icons.add_card_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEdit ? 'Edit Expense' : 'Add Expense',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            isEdit
                                ? 'Update amount, payer, or split'
                                : 'Split a bill with your roommates',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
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

          // Scrollable Content
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                        // Card 1: Description, Amount & Category
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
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
                              TextFormField(
                                controller: _descriptionController,
                                focusNode: _descriptionFocusNode,
                                textInputAction: TextInputAction.next,
                                maxLength: 50,
                                onChanged: _onProductNameChanged,
                                decoration: InputDecoration(
                                  labelText: 'Name of Product',
                                  hintText: 'e.g., Groceries, Dinner, Electricity',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFF),
                                  prefixIcon: Icon(
                                    Icons.shopping_bag_outlined,
                                    size: 20,
                                    color: primaryColor,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 15,
                                  ),
                                ),
                                validator: (val) {
                                  final trimmed = val?.trim() ?? '';
                                  if (trimmed.isEmpty) return 'Required';
                                  if (trimmed.length > 50) {
                                    return 'Max 50 characters';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 1,
                                    child: TextFormField(
                                      controller: _amountController,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                        color: primaryColor,
                                      ),
                                      decoration: InputDecoration(
                                        labelText: 'Amount',
                                        helperText: 'Max ₹10,00,000',
                                        helperStyle: TextStyle(
                                          fontSize: 10.5,
                                          color: Colors.grey[500],
                                        ),
                                        filled: true,
                                        fillColor: const Color(0xFFF8FAFF),
                                        prefixIcon: Icon(
                                          Icons.currency_rupee,
                                          size: 19,
                                          color: primaryColor,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 15,
                                            ),
                                      ),
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                            signed: false,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}'),
                                        ),
                                        TextInputFormatter.withFunction((
                                          oldValue,
                                          newValue,
                                        ) {
                                          if (newValue.text.isEmpty) {
                                            return newValue;
                                          }
                                          final parsed = double.tryParse(
                                            newValue.text,
                                          );
                                          if (parsed == null ||
                                              parsed > 1000000) {
                                            return oldValue;
                                          }
                                          return newValue;
                                        }),
                                      ],
                                      onChanged: (_) {
                                        setState(() {
                                          if (_splitMethod ==
                                              SplitMethod.exact) {
                                            _distributeRemainingExact();
                                          }
                                        });
                                      },
                                      validator: (val) {
                                        if (val == null || val.trim().isEmpty) {
                                          return 'Required';
                                        }
                                        final parsed = double.tryParse(
                                          val.trim(),
                                        );
                                        if (parsed == null) {
                                          return 'Invalid amount';
                                        }
                                        if (parsed <= 0) {
                                          return 'Must be > 0';
                                        }
                                        if (parsed > 1000000) {
                                          return 'Max ₹10,00,000';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: _buildCategoryDropdown()),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Card 2: Who Paid
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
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
                              if (!_isMultiPayer) ...[
                                const Text(
                                  'Who Paid?',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: Color(0xFF1A1F36),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Select who paid, or choose Multiple People.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              _buildPayerDropdown(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Card 3: Split Method & Split Among
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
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
                              if ((double.tryParse(_amountController.text) ??
                                      0.0) <=
                                  0) ...[
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFFDE68A),
                                    ),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.lock_outline_rounded,
                                        size: 17,
                                        color: Color(0xFFB45309),
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Enter an amount above to enable splitting.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF92400E),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              IgnorePointer(
                                ignoring:
                                    (double.tryParse(_amountController.text) ??
                                        0.0) <=
                                    0,
                                child: Opacity(
                                  opacity:
                                      (double.tryParse(
                                                _amountController.text,
                                              ) ??
                                              0.0) >
                                          0
                                      ? 1.0
                                      : 0.45,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildSplitMethodSelector(),
                                      const SizedBox(height: 16),
                                      _buildSplitSection(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Card 4: Notes & Receipt
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            leading: Icon(
                              Icons.notes_rounded,
                              color: primaryColor,
                              size: 20,
                            ),
                            title: const Text(
                              'Add Notes & Receipt',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1A1F36),
                              ),
                            ),
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(bottom: 12),
                            children: [
                              TextFormField(
                                controller: _notesController,
                                decoration: InputDecoration(
                                  labelText: 'Notes',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFF),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ),
                                maxLines: 2,
                              ),
                              const SizedBox(height: 12),
                              if (_receiptImage != null)
                                Stack(
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        showDialog(
                                          context: context,
                                          builder: (ctx) => Dialog.fullscreen(
                                            backgroundColor: Colors.black,
                                            child: Stack(
                                              children: [
                                                Center(
                                                  child: InteractiveViewer(
                                                    minScale: 0.8,
                                                    maxScale: 4.0,
                                                    child: kIsWeb
                                                        ? Image.network(
                                                            _receiptImage!.path,
                                                            fit: BoxFit.contain,
                                                          )
                                                        : Image.file(
                                                            File(
                                                              _receiptImage!
                                                                  .path,
                                                            ),
                                                            fit: BoxFit.contain,
                                                          ),
                                                  ),
                                                ),
                                                SafeArea(
                                                  child: Align(
                                                    alignment:
                                                        Alignment.topRight,
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                            16,
                                                          ),
                                                      child: CircleAvatar(
                                                        backgroundColor:
                                                            Colors.black54,
                                                        child: IconButton(
                                                          icon: const Icon(
                                                            Icons.close_rounded,
                                                            color: Colors.white,
                                                          ),
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                ctx,
                                                              ),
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
                                      child: Container(
                                        width: double.infinity,
                                        constraints: const BoxConstraints(
                                          maxHeight: 280,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFF),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          child: kIsWeb
                                              ? Image.network(
                                                  _receiptImage!.path,
                                                  width: double.infinity,
                                                  fit: BoxFit.contain,
                                                )
                                              : Image.file(
                                                  File(_receiptImage!.path),
                                                  width: double.infinity,
                                                  fit: BoxFit.contain,
                                                  cacheWidth: 1440,
                                                  gaplessPlayback: true,
                                                ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 8,
                                      top: 8,
                                      child: GestureDetector(
                                        onTap: () => setState(
                                          () => _receiptImage = null,
                                        ),
                                        child: const CircleAvatar(
                                          radius: 14,
                                          backgroundColor: Colors.black54,
                                          child: Icon(
                                            Icons.close,
                                            size: 16,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 8,
                                      bottom: 8,
                                      child: IgnorePointer(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.zoom_out_map_rounded,
                                                size: 13,
                                                color: Colors.white,
                                              ),
                                              SizedBox(width: 4),
                                              Text(
                                                'Tap to view full',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                OutlinedButton.icon(
                                  onPressed: _pickReceipt,
                                  icon: Icon(
                                    Icons.camera_alt_rounded,
                                    color: primaryColor,
                                  ),
                                  label: Text(
                                    'Attach Receipt',
                                    style: TextStyle(color: primaryColor),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(
                                      double.infinity,
                                      46,
                                    ),
                                    side: BorderSide(
                                      color: primaryColor.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Gradient Primary Save Button
                        Container(
                          width: double.infinity,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF8378FF), Color(0xFF5A4FF3)],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF6C63FF,
                                ).withValues(alpha: 0.32),
                                offset: const Offset(0, 6),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _isLoading ? null : _saveExpense,
                              borderRadius: BorderRadius.circular(16),
                              child: Center(
                                child: _isLoading
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isEdit
                                                ? Icons.check_circle_rounded
                                                : Icons.add_circle_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            isEdit
                                                ? 'Save Changes'
                                                : 'Add Expense',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
  }

  static const Map<String, String> _categoryHints = {
    'Food': 'Meals, thali, tiffin',
    'Snacks': 'Pizza, burger, rolls',
    'Groceries': 'Sabzi, milk, kirana',
    'Utilities': 'Bijli, wifi, gas',
    'Rent': 'Room rent, PG',
    'Transport': 'Auto, cab, petrol',
    'Health': 'Medicine, doctor',
    'Shopping': 'Clothes, personal',
    'Electronics': 'Laptop, charger',
    'Maintenance': 'Repair, plumber',
    'Stationery': 'Books, office, xerox',
    'Fitness': 'Gym, protein, sports',
    'Trips': 'Weekend, train, stay',
    'Entertainment': 'Movies, OTT, games',
    'Cleaning': 'Soap, pocha, maid',
    'Other': 'Anything else',
  };

  Widget _buildCategoryDropdown() {
    final allCategories = [...ExpenseCategory.categories, ..._customCategories];
    final currentCat = allCategories.firstWhere(
      (c) => c.name == _selectedCategory,
      orElse: () => ExpenseCategory.getCategory(_selectedCategory),
    );
    final catColor = Color(currentCat.colorValue);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _showCategoryPickerSheet(allCategories),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Category',
          filled: true,
          fillColor: const Color(0xFFF8FAFF),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: catColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                currentCat.icon,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                currentCat.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: Colors.grey[600],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCategoryPickerSheet(
    List<ExpenseCategory> allCategories,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.72,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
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
                  padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
                  child: Row(
                    children: [
                      const Text(
                        'Select Category',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 22),
                        onPressed: () => Navigator.pop(sheetContext),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.35,
                        ),
                    itemCount: allCategories.length,
                    itemBuilder: (context, index) {
                      final cat = allCategories[index];
                      final isSelected = cat.name == _selectedCategory;
                      final color = Color(cat.colorValue);
                      final hint = _categoryHints[cat.name] ?? 'Custom';
                      final isCustom = _customCategories.contains(cat);

                      return Material(
                        color: isSelected
                            ? color.withValues(alpha: 0.12)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(sheetContext, cat.name),
                          onLongPress: isCustom
                              ? () {
                                  Navigator.pop(sheetContext);
                                  _deleteCustomCategory(cat);
                                }
                              : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? color
                                    : const Color(0xFFE2E8F0),
                                width: isSelected ? 1.6 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    cat.icon,
                                    style: const TextStyle(fontSize: 19),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cat.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                      Text(
                                        hint,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 17,
                                    color: color,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (picked != null && picked != _selectedCategory) {
      setState(() {
        _categoryManuallySelected = true;
        _selectedCategory = picked;
      });
    }
  }

  Future<void> _deleteCustomCategory(ExpenseCategory cat) async {
    // Confirm delete
    // Note: Since this is inside a dropdown, closing the dropdown is tricky or happens automatically.
    // If the tap closes the dropdown, we show the dialog.
    // If we are currently selecting this category, reset to Other.

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text('Delete "${cat.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      try {
        final fs = context.read<FirestoreService>();
        await fs.removeCategoryFromRoom(widget.roomId, cat.name, cat.icon);
        if (!mounted) return;
        setState(() {
          _customCategories.remove(cat);
          if (_selectedCategory == cat.name) {
            _selectedCategory = 'Other';
          }
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
        }
      }
    }
  }

  Widget _buildMemberAvatar(String uid, {double radius = 13}) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final name = _memberNames[uid] ?? 'Unknown';
    final photoUrl = _memberPhotos[uid];
    final isGuest = uid.startsWith('guest_');

    Widget fallback() => CircleAvatar(
      radius: radius,
      backgroundColor: isGuest
          ? Colors.orange.withValues(alpha: 0.14)
          : primaryColor.withValues(alpha: 0.12),
      child: isGuest
          ? Icon(Icons.person_outline, size: radius + 1, color: Colors.orange)
          : Text(
              name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?',
              style: TextStyle(
                fontSize: radius * 0.85,
                fontWeight: FontWeight.w700,
                color: primaryColor,
              ),
            ),
    );

    if (photoUrl != null && photoUrl.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: radius * 2,
          height: radius * 2,
          child: SafeWebImage(
            photoUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback(),
          ),
        ),
      );
    }

    return fallback();
  }

  Widget _buildPayerDropdown() {
    if (_isMultiPayer) {
      return _buildMultiPayerSection();
    }

    return DropdownButtonFormField<String>(
      key: ValueKey('payer_$_selectedPayer'), // Ensure rebuilds updates
      initialValue: _allParticipantUids.contains(_selectedPayer)
          ? _selectedPayer
          : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Paid By',
        filled: true,
        fillColor: const Color(0xFFF8FAFF),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      items: [
        ..._allParticipantUids.map((uid) {
          return DropdownMenuItem(
            value: uid,
            child: Row(
              children: [
                _buildMemberAvatar(uid, radius: 13),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    uid == FirebaseAuth.instance.currentUser?.uid
                        ? 'You'
                        : (_memberNames[uid] ?? 'Unknown'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }),
        const DropdownMenuItem(
          value: 'MULTIPLE',
          child: Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: Color(0xFFEAEBFF),
                child: Icon(
                  Icons.people_rounded,
                  size: 15,
                  color: Color(0xFF5A4FF3),
                ),
              ),
              SizedBox(width: 10),
              Text('Multiple People...'),
            ],
          ),
        ),
      ],
      onChanged: (val) {
        if (val == 'MULTIPLE') {
          setState(() {
            _isMultiPayer = true;
            // Initialize map with current payer if any
            if (_selectedPayer != null) {
              final amt = double.tryParse(_amountController.text) ?? 0;
              _payersMap = {_selectedPayer!: amt};
            } else {
              _payersMap = {};
            }
          });
        } else if (val != null) {
          setState(() => _selectedPayer = val);
        }
      },
      validator: (val) => (val == null && !_isMultiPayer) ? 'Required' : null,
    );
  }

  Widget _buildMultiPayerSection() {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final totalExpense = double.tryParse(_amountController.text) ?? 0.0;
    final totalPaid = _payersMap.values.fold<double>(0.0, (s, v) => s + v);
    final isExactTotal =
        totalExpense > 0 && (totalPaid - totalExpense).abs() < 0.05;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Who Paid?',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A1F36),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (totalExpense > 0) ...[
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (isExactTotal ? Colors.green : Colors.orange)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Paid: ₹${_formatPercent(totalPaid)}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isExactTotal
                                ? Colors.green[700]
                                : Colors.orange[800],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      _isMultiPayer = false;
                      if (_payersMap.isNotEmpty) {
                        _selectedPayer = _payersMap.keys.first;
                      } else {
                        final currentUser =
                            FirebaseAuth.instance.currentUser?.uid;
                        if (currentUser != null &&
                            _allParticipantUids.contains(currentUser)) {
                          _selectedPayer = currentUser;
                        } else {
                          _selectedPayer = _allParticipantUids.isNotEmpty
                              ? _allParticipantUids.first
                              : null;
                        }
                      }
                    });
                  },
                  child: const Text(
                    'Single Payer',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Select members and set amounts (auto-balances to total).',
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        const SizedBox(height: 12),
        ..._allParticipantUids.map((uid) {
          final isPaying = _payersMap.containsKey(uid);
          final isAuto = isPaying && !_manuallyEditedPayers.contains(uid);
          final autoFillCandidates = _payersMap.keys
              .where((u) => !_manuallyEditedPayers.contains(u))
              .toList();
          final isRemainderTarget =
              isAuto &&
              autoFillCandidates.isNotEmpty &&
              autoFillCandidates.last == uid;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isPaying
                    ? primaryColor.withValues(alpha: 0.35)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isPaying,
                  activeColor: primaryColor,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _payersMap[uid] = 0;
                        _distributeRemaining();
                      } else {
                        _payersMap.remove(uid);
                        _manuallyEditedPayers.remove(uid);
                        _distributeRemaining();
                      }
                    });
                  },
                ),
                _buildMemberAvatar(uid, radius: 13),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    uid == FirebaseAuth.instance.currentUser?.uid
                        ? 'You'
                        : (_memberNames[uid] ?? 'Unknown'),
                    style: TextStyle(
                      fontWeight: isPaying ? FontWeight.w600 : FontWeight.w400,
                      color: isPaying
                          ? const Color(0xFF1A1F36)
                          : Colors.grey[500],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isPaying) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 136,
                    height: 40,
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    decoration: BoxDecoration(
                      color: isAuto
                          ? primaryColor.withValues(alpha: 0.06)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isAuto
                            ? primaryColor.withValues(alpha: 0.25)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '₹',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isAuto
                                ? primaryColor
                                : const Color(0xFF5E667A),
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('payer_$uid'),
                            controller: _getPayerController(
                              uid,
                              _payersMap[uid] ?? 0,
                            ),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isAuto
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isAuto ? primaryColor : Colors.black,
                            ),
                            decoration: const InputDecoration(
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: false,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            onChanged: (val) {
                              double amount = double.tryParse(val) ?? 0;
                              if (totalExpense > 0) {
                                final otherHasAuto = _payersMap.keys.any(
                                  (u) =>
                                      u != uid &&
                                      !_manuallyEditedPayers.contains(u),
                                );
                                double otherSum = 0;
                                for (var other in _payersMap.keys) {
                                  if (other == uid) continue;
                                  if (!otherHasAuto ||
                                      _manuallyEditedPayers.contains(other)) {
                                    otherSum += (_payersMap[other] ?? 0);
                                  }
                                }
                                final maxAllowed = (totalExpense - otherSum)
                                    .clamp(0.0, totalExpense);
                                if (amount > maxAllowed) {
                                  amount = maxAllowed;
                                  final clampedText = amount.toStringAsFixed(2);
                                  final ctrl = _payerControllers[uid];
                                  if (ctrl != null) {
                                    ctrl.value = TextEditingValue(
                                      text: clampedText,
                                      selection: TextSelection.collapsed(
                                        offset: clampedText.length,
                                      ),
                                    );
                                  }
                                }
                              }
                              setState(() {
                                _payersMap[uid] = amount;
                                _manuallyEditedPayers.add(uid);
                                _distributeRemaining();
                              });
                            },
                          ),
                        ),
                        if (isRemainderTarget)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'Auto',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else if (!isAuto)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _manuallyEditedPayers.remove(uid);
                                _payersMap[uid] = 0;
                                _distributeRemaining();
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(left: 3),
                              child: Icon(
                                Icons.refresh,
                                size: 15,
                                color: Colors.grey[500],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  void _distributeRemaining() {
    final total = double.tryParse(_amountController.text) ?? 0;

    // 1. Calculate sum of manually edited payers
    double lockedSum = 0;
    for (var uid in _manuallyEditedPayers) {
      if (_payersMap.containsKey(uid)) {
        lockedSum += _payersMap[uid]!;
      }
    }

    final remaining = total - lockedSum;

    // 2. Find payers who are selected but NOT manually edited
    List<String> autoFillCandidates = _payersMap.keys
        .where((uid) => !_manuallyEditedPayers.contains(uid))
        .toList();

    // 3. Distribute remaining amount
    if (autoFillCandidates.isEmpty) {
      // If everyone is manually edited, we can't auto-fill anyone.
      // User must manually adjust.
    } else if (autoFillCandidates.length == 1) {
      // Perfect case: Assign ALL remaining to this single user
      // Ensure non-negative
      final uid = autoFillCandidates.first;
      final val = remaining > 0 ? remaining : 0.0;

      setState(() {
        _payersMap[uid] = val;
        if (_payerControllers[uid] != null) {
          String newVal = val.toStringAsFixed(2);
          if (_payerControllers[uid]!.text != newVal) {
            _payerControllers[uid]!.text = newVal;
          }
        }
      });
    } else {
      // Multiple candidates...
      // User asked: "automatic fill member c amount instantly".
      // Logic: Keep first N-1 candidates at 0 (or their current value? usually 0 if just checked)
      // and dump remaining into the LAST candidate.
      // This creates a "waterfall" effect.

      setState(() {
        // Reset all candidates first (optional, but cleaner)
        for (var i = 0; i < autoFillCandidates.length - 1; i++) {
          final uid = autoFillCandidates[i];
          _payersMap[uid] = 0;
          _payerControllers[uid]?.text = '0.00';
        }

        // Give rest to the last one
        final lastUid = autoFillCandidates.last;
        final finalAmount = remaining > 0 ? remaining : 0.0;
        _payersMap[lastUid] = finalAmount;

        // Fix: Update controller text directly!
        // This ensures the field shows the new calculated value immediately
        // even though it's focused or not.
        // We check to avoid infinite loop if this was triggered by itself (unlikely here)
        if (_payerControllers[lastUid] != null) {
          String newVal = finalAmount.toStringAsFixed(2);
          if (_payerControllers[lastUid]!.text != newVal) {
            _payerControllers[lastUid]!.text = newVal;
          }
        }
      });
    }
  }

  void _distributeRemainingPercent() {
    double lockedSum = 0;
    for (var uid in _allParticipantUids) {
      if (!_selectedPercentMembers.contains(uid)) {
        _percentageSplits[uid] = 0;
        _manuallyEditedPercent.remove(uid);
        if (_percentControllers[uid] != null &&
            _percentControllers[uid]!.text != '0') {
          _percentControllers[uid]!.text = '0';
        }
      } else if (_manuallyEditedPercent.contains(uid)) {
        lockedSum += (_percentageSplits[uid] ?? 0);
      }
    }

    final remaining = (100.0 - lockedSum).clamp(0.0, 100.0);
    final autoCandidates = _selectedPercentMembers
        .where((uid) => !_manuallyEditedPercent.contains(uid))
        .toList();

    if (autoCandidates.isNotEmpty) {
      for (var i = 0; i < autoCandidates.length - 1; i++) {
        final uid = autoCandidates[i];
        _percentageSplits[uid] = 0;
        if (_percentControllers[uid] != null &&
            _percentControllers[uid]!.text != '0') {
          _percentControllers[uid]!.text = '0';
        }
      }
      final lastUid = autoCandidates.last;
      _percentageSplits[lastUid] = remaining;
      final formatted = _formatPercent(remaining);
      if (_percentControllers[lastUid] != null &&
          _percentControllers[lastUid]!.text != formatted) {
        _percentControllers[lastUid]!.text = formatted;
      }
    }
  }

  void _ensurePercentInitialized() {
    if (_selectedPercentMembers.isEmpty && _allParticipantUids.isNotEmpty) {
      final nonZero = _percentageSplits.entries
          .where((e) => e.value > 0 && _allParticipantUids.contains(e.key))
          .map((e) => e.key)
          .toSet();
      if (nonZero.isNotEmpty) {
        _selectedPercentMembers = nonZero;
        _manuallyEditedPercent
          ..clear()
          ..addAll(nonZero);
        for (var uid in nonZero) {
          _percentControllers[uid]?.text = _formatPercent(
            _percentageSplits[uid] ?? 0,
          );
        }
      } else {
        _selectedPercentMembers = _selectedSplitMembers.isNotEmpty
            ? Set.from(_selectedSplitMembers)
            : Set.from(_allParticipantUids);
        _manuallyEditedPercent.clear();
        _distributeRemainingPercent();
      }
    }
  }

  Widget _buildSplitMethodSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildSplitTypeBtn(SplitMethod.equal, 'Equal', Icons.group),
          ),
          Expanded(
            child: _buildSplitTypeBtn(
              SplitMethod.percentage,
              '% Split',
              Icons.percent,
            ),
          ),
          Expanded(
            child: _buildSplitTypeBtn(
              SplitMethod.exact,
              'Exact',
              Icons.numbers,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitTypeBtn(SplitMethod method, String label, IconData icon) {
    final isSelected = _splitMethod == method;
    return GestureDetector(
      onTap: () => setState(() => _splitMethod = method),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? Theme.of(context).primaryColor : Colors.grey,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected
                    ? Theme.of(context).primaryColor
                    : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitSection() {
    switch (_splitMethod) {
      case SplitMethod.equal:
        return _buildEqualSplitSection();
      case SplitMethod.percentage:
        return _buildPercentageSplitSection();
      case SplitMethod.exact:
        return _buildExactSplitSection();
    }
  }

  Widget _buildEqualSplitSection() {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Split Among',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: Color(0xFF1A1F36),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Select who shares this expense equally.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _selectedSplitMembers =
                      _selectedSplitMembers.length == _allParticipantUids.length
                      ? {}
                      : Set.from(_allParticipantUids);
                });
              },
              child: Text(
                _selectedSplitMembers.length == _allParticipantUids.length
                    ? 'Clear All'
                    : 'Select All',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _allParticipantUids.map((uid) {
            final isSelected = _selectedSplitMembers.contains(uid);
            final name = _memberNames[uid] ?? 'Unknown';
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _selectedSplitMembers.remove(uid);
                    } else {
                      _selectedSplitMembers.add(uid);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFEAEBFF)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isSelected
                          ? primaryColor.withValues(alpha: 0.45)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMemberAvatar(uid, radius: 12),
                      const SizedBox(width: 7),
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected
                              ? const Color(0xFF1E3A8A)
                              : const Color(0xFF334155),
                        ),
                      ),
                      if (isSelected) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: primaryColor,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (_selectedSplitMembers.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildEqualExtrasSection(primaryColor),
        ],
      ],
    );
  }

  TextEditingController _getEqualExtraController(String uid) {
    return _equalExtraControllers.putIfAbsent(uid, () {
      final val = _equalExtraSplits[uid] ?? 0.0;
      return TextEditingController(text: val > 0 ? _formatPercent(val) : '');
    });
  }

  Widget _buildEqualExtrasSection(Color primaryColor) {
    final totalExpense = double.tryParse(_amountController.text) ?? 0.0;
    final totalExtras = _selectedSplitMembers.fold<double>(
      0.0,
      (sum, uid) => sum + (_equalExtraSplits[uid] ?? 0.0),
    );
    final remaining = totalExpense - totalExtras;
    final exceedsTotal = totalExpense > 0 && remaining < -0.01;
    final perPerson = _selectedSplitMembers.isNotEmpty && remaining > 0
        ? remaining / _selectedSplitMembers.length
        : 0.0;
    final hasAnyExtra = _selectedSplitMembers.any(
      (uid) => (_equalExtraSplits[uid] ?? 0.0) > 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _showEqualExtras = !_showEqualExtras),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  _showEqualExtras
                      ? Icons.remove_circle_outline_rounded
                      : Icons.add_circle_outline_rounded,
                  size: 17,
                  color: primaryColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hasAnyExtra
                        ? 'Personal extras added (₹${_formatPercent(totalExtras)})'
                        : 'Add personal extra (optional)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: primaryColor,
                    ),
                  ),
                ),
                Icon(
                  _showEqualExtras
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: primaryColor,
                ),
              ],
            ),
          ),
        ),
        if (_showEqualExtras) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: exceedsTotal
                    ? Colors.red.withValues(alpha: 0.5)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exceedsTotal
                      ? 'Personal extras (₹${_formatPercent(totalExtras)}) exceed total ₹${_formatPercent(totalExpense)}.'
                      : totalExpense > 0
                      ? 'Remaining ₹${_formatPercent(remaining)} ÷ ${_selectedSplitMembers.length} = ₹${perPerson.toStringAsFixed(2)} each'
                      : 'Add any extra personal item here; the rest splits equally among all selected members.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: exceedsTotal
                        ? Colors.red[700]
                        : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 10),
                ..._selectedSplitMembers.map((uid) {
                  final name = uid == FirebaseAuth.instance.currentUser?.uid
                      ? 'You'
                      : (_memberNames[uid] ?? 'Unknown');
                  final extra = _equalExtraSplits[uid] ?? 0.0;
                  final finalShare = perPerson + extra;
                  final ctrl = _getEqualExtraController(uid);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        _buildMemberAvatar(uid, radius: 12),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              if (totalExpense > 0)
                                Text(
                                  extra > 0
                                      ? 'Total: ₹${finalShare.toStringAsFixed(2)}'
                                      : 'Share: ₹${perPerson.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: extra > 0
                                        ? primaryColor
                                        : Colors.grey[600],
                                    fontWeight: extra > 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 104,
                          height: 36,
                          child: TextFormField(
                            controller: ctrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              prefixText: '+ ₹',
                              hintText: '0',
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                            ),
                            onChanged: (val) {
                              double parsed = double.tryParse(val) ?? 0.0;
                              if (parsed < 0) parsed = 0.0;

                              if (totalExpense > 0) {
                                final otherExtras = _selectedSplitMembers
                                    .where((other) => other != uid)
                                    .fold<double>(
                                      0.0,
                                      (acc, other) =>
                                          acc + (_equalExtraSplits[other] ?? 0.0),
                                    );
                                final maxAllowed = (totalExpense - otherExtras)
                                    .clamp(0.0, totalExpense);
                                if (parsed > maxAllowed + 0.001) {
                                  parsed = maxAllowed;
                                  final clampedText = parsed > 0
                                      ? _formatPercent(parsed)
                                      : '';
                                  ctrl.value = TextEditingValue(
                                    text: clampedText,
                                    selection: TextSelection.collapsed(
                                      offset: clampedText.length,
                                    ),
                                  );
                                }
                              }

                              setState(() {
                                _equalExtraSplits[uid] = parsed;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPercentageSplitSection() {
    _ensurePercentInitialized();
    final primaryColor = Theme.of(context).colorScheme.primary;
    final totalPercent = _selectedPercentMembers.fold<double>(
      0.0,
      (sum, uid) => sum + (_percentageSplits[uid] ?? 0),
    );
    final isExact100 = (totalPercent - 100.0).abs() < 0.05;
    final autoCandidates = _selectedPercentMembers
        .where((u) => !_manuallyEditedPercent.contains(u))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Split by %',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: Color(0xFF1A1F36),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isExact100 ? Colors.green : Colors.orange)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Total: ${_formatPercent(totalPercent)}%',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isExact100
                          ? Colors.green[700]
                          : Colors.orange[800],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      if (_selectedPercentMembers.length ==
                          _allParticipantUids.length) {
                        _selectedPercentMembers.clear();
                        _manuallyEditedPercent.clear();
                      } else {
                        _selectedPercentMembers = Set.from(_allParticipantUids);
                        _manuallyEditedPercent.clear();
                      }
                      _distributeRemainingPercent();
                    });
                  },
                  child: Text(
                    _selectedPercentMembers.length == _allParticipantUids.length
                        ? 'Clear'
                        : 'Select All',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Total auto-balances to 100% and cannot exceed 100%.',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        const SizedBox(height: 10),
        ..._allParticipantUids.map((uid) {
          final isSelected = _selectedPercentMembers.contains(uid);
          final isAuto = isSelected && !_manuallyEditedPercent.contains(uid);
          final isLastAuto = isAuto && autoCandidates.length <= 1;
          final isRemainderTarget =
              isAuto && autoCandidates.isNotEmpty && autoCandidates.last == uid;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? primaryColor.withValues(alpha: 0.35)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isSelected,
                  activeColor: primaryColor,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedPercentMembers.add(uid);
                      } else {
                        _selectedPercentMembers.remove(uid);
                        _manuallyEditedPercent.remove(uid);
                        // Ensure at least 1 selected member remains Auto-calculated
                        if (_selectedPercentMembers.isNotEmpty &&
                            _selectedPercentMembers.every(
                              (u) => _manuallyEditedPercent.contains(u),
                            )) {
                          _manuallyEditedPercent.remove(
                            _selectedPercentMembers.last,
                          );
                        }
                      }
                      _distributeRemainingPercent();
                    });
                  },
                ),
                _buildMemberAvatar(uid, radius: 13),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        uid == FirebaseAuth.instance.currentUser?.uid
                            ? 'You'
                            : (_memberNames[uid] ?? 'Unknown'),
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected
                              ? const Color(0xFF1A1F36)
                              : Colors.grey[500],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isSelected)
                        GestureDetector(
                          onTap: !isAuto
                              ? () {
                                  setState(() {
                                    _manuallyEditedPercent.remove(uid);
                                    _distributeRemainingPercent();
                                  });
                                }
                              : null,
                          child: Text(
                            isLastAuto
                                ? 'Auto-balance (locked)'
                                : (isAuto
                                      ? 'Auto-split'
                                      : 'Fixed • Tap to reset'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isAuto ? primaryColor : Colors.orange[700],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 124,
                    height: 40,
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    decoration: BoxDecoration(
                      color: isAuto
                          ? primaryColor.withValues(alpha: 0.06)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isAuto
                            ? primaryColor.withValues(alpha: 0.25)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('percent_$uid'),
                            readOnly: isLastAuto,
                            controller: _getPercentController(
                              uid,
                              _percentageSplits[uid] ?? 0,
                            ),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isAuto
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isAuto ? primaryColor : Colors.black,
                            ),
                            decoration: const InputDecoration(
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: false,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            onChanged: (val) {
                              if (isLastAuto) return;
                              double entered = double.tryParse(val) ?? 0;
                              // Compute max allowed from other locked/selected users
                              final otherHasAuto = _selectedPercentMembers.any(
                                (u) =>
                                    u != uid &&
                                    !_manuallyEditedPercent.contains(u),
                              );
                              double otherSum = 0;
                              for (var other in _selectedPercentMembers) {
                                if (other == uid) continue;
                                if (!otherHasAuto ||
                                    _manuallyEditedPercent.contains(other)) {
                                  otherSum += (_percentageSplits[other] ?? 0);
                                }
                              }
                              final maxAllowed = (100.0 - otherSum).clamp(
                                0.0,
                                100.0,
                              );
                              if (entered > maxAllowed) {
                                entered = maxAllowed;
                                final clampedText = _formatPercent(entered);
                                final ctrl = _percentControllers[uid];
                                if (ctrl != null) {
                                  ctrl.value = TextEditingValue(
                                    text: clampedText,
                                    selection: TextSelection.collapsed(
                                      offset: clampedText.length,
                                    ),
                                  );
                                }
                              }
                              setState(() {
                                _percentageSplits[uid] = entered;
                                _manuallyEditedPercent.add(uid);
                                _distributeRemainingPercent();
                              });
                            },
                          ),
                        ),
                        const Text(
                          '%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5E667A),
                          ),
                        ),
                        if (isRemainderTarget)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'Auto',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else if (!isAuto)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _manuallyEditedPercent.remove(uid);
                                _percentageSplits[uid] = 0;
                                _distributeRemainingPercent();
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(left: 3),
                              child: Icon(
                                Icons.refresh,
                                size: 15,
                                color: Colors.grey[500],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  void _distributeRemainingExact() {
    final totalExpense = double.tryParse(_amountController.text) ?? 0.0;
    double lockedSum = 0;
    for (var uid in _allParticipantUids) {
      if (!_selectedExactMembers.contains(uid)) {
        _exactSplits[uid] = 0;
        _manuallyEditedExact.remove(uid);
        if (_exactControllers[uid] != null &&
            _exactControllers[uid]!.text != '0') {
          _exactControllers[uid]!.text = '0';
        }
      } else if (_manuallyEditedExact.contains(uid)) {
        lockedSum += (_exactSplits[uid] ?? 0);
      }
    }

    final remaining = totalExpense > 0
        ? (totalExpense - lockedSum).clamp(0.0, totalExpense)
        : 0.0;
    final autoCandidates = _selectedExactMembers
        .where((uid) => !_manuallyEditedExact.contains(uid))
        .toList();

    if (autoCandidates.isNotEmpty) {
      for (var i = 0; i < autoCandidates.length - 1; i++) {
        final uid = autoCandidates[i];
        _exactSplits[uid] = 0;
        if (_exactControllers[uid] != null &&
            _exactControllers[uid]!.text != '0') {
          _exactControllers[uid]!.text = '0';
        }
      }
      final lastUid = autoCandidates.last;
      _exactSplits[lastUid] = remaining;
      final formatted = _formatPercent(remaining);
      if (_exactControllers[lastUid] != null &&
          _exactControllers[lastUid]!.text != formatted) {
        _exactControllers[lastUid]!.text = formatted;
      }
    }
  }

  void _ensureExactInitialized() {
    if (_selectedExactMembers.isEmpty && _allParticipantUids.isNotEmpty) {
      final nonZero = _exactSplits.entries
          .where((e) => e.value > 0 && _allParticipantUids.contains(e.key))
          .map((e) => e.key)
          .toSet();
      if (nonZero.isNotEmpty) {
        _selectedExactMembers = nonZero;
        _manuallyEditedExact
          ..clear()
          ..addAll(nonZero);
        for (var uid in nonZero) {
          _exactControllers[uid]?.text = _formatPercent(_exactSplits[uid] ?? 0);
        }
      } else {
        _selectedExactMembers = _selectedSplitMembers.isNotEmpty
            ? Set.from(_selectedSplitMembers)
            : Set.from(_allParticipantUids);
        _manuallyEditedExact.clear();
        _distributeRemainingExact();
      }
    }
  }

  Widget _buildExactSplitSection() {
    _ensureExactInitialized();
    final primaryColor = Theme.of(context).colorScheme.primary;
    final totalExpense = double.tryParse(_amountController.text) ?? 0.0;
    final totalExact = _selectedExactMembers.fold<double>(
      0.0,
      (sum, uid) => sum + (_exactSplits[uid] ?? 0),
    );
    final isExactTotal =
        totalExpense > 0 && (totalExact - totalExpense).abs() < 0.05;
    final autoCandidates = _selectedExactMembers
        .where((u) => !_manuallyEditedExact.contains(u))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Split by Exact',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: Color(0xFF1A1F36),
              ),
            ),
            Row(
              children: [
                if (totalExpense > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (isExactTotal ? Colors.green : Colors.orange)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Total: ₹${_formatPercent(totalExact)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isExactTotal
                            ? Colors.green[700]
                            : Colors.orange[800],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      if (_selectedExactMembers.length ==
                          _allParticipantUids.length) {
                        _selectedExactMembers.clear();
                        _manuallyEditedExact.clear();
                      } else {
                        _selectedExactMembers = Set.from(_allParticipantUids);
                        _manuallyEditedExact.clear();
                      }
                      _distributeRemainingExact();
                    });
                  },
                  child: Text(
                    _selectedExactMembers.length == _allParticipantUids.length
                        ? 'Clear'
                        : 'Select All',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Enter a fixed amount for specific members — the remaining balance auto-splits equally among everyone else.',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        const SizedBox(height: 10),
        ..._allParticipantUids.map((uid) {
          final isSelected = _selectedExactMembers.contains(uid);
          final isAuto = isSelected && !_manuallyEditedExact.contains(uid);
          final isLastAuto = isAuto && autoCandidates.length <= 1;
          final isRemainderTarget =
              isAuto && autoCandidates.isNotEmpty && autoCandidates.last == uid;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? primaryColor.withValues(alpha: 0.35)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isSelected,
                  activeColor: primaryColor,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedExactMembers.add(uid);
                      } else {
                        _selectedExactMembers.remove(uid);
                        _manuallyEditedExact.remove(uid);
                        // Ensure at least 1 selected member remains Auto-calculated
                        if (_selectedExactMembers.isNotEmpty &&
                            _selectedExactMembers.every(
                              (u) => _manuallyEditedExact.contains(u),
                            )) {
                          _manuallyEditedExact.remove(
                            _selectedExactMembers.last,
                          );
                        }
                      }
                      _distributeRemainingExact();
                    });
                  },
                ),
                _buildMemberAvatar(uid, radius: 13),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        uid == FirebaseAuth.instance.currentUser?.uid
                            ? 'You'
                            : (_memberNames[uid] ?? 'Unknown'),
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected
                              ? const Color(0xFF1A1F36)
                              : Colors.grey[500],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isSelected)
                        GestureDetector(
                          onTap: !isAuto
                              ? () {
                                  setState(() {
                                    _manuallyEditedExact.remove(uid);
                                    _distributeRemainingExact();
                                  });
                                }
                              : null,
                          child: Text(
                            isLastAuto
                                ? 'Auto-balance (locked)'
                                : (isAuto
                                      ? 'Auto-split'
                                      : 'Fixed • Tap to reset'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isAuto ? primaryColor : Colors.orange[700],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 136,
                    height: 40,
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    decoration: BoxDecoration(
                      color: isAuto
                          ? primaryColor.withValues(alpha: 0.06)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isAuto
                            ? primaryColor.withValues(alpha: 0.25)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '₹',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isAuto
                                ? primaryColor
                                : const Color(0xFF5E667A),
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('exact_$uid'),
                            readOnly: isLastAuto,
                            controller: _getExactController(
                              uid,
                              _exactSplits[uid] ?? 0,
                            ),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isAuto
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isAuto ? primaryColor : Colors.black,
                            ),
                            decoration: const InputDecoration(
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: false,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            onChanged: (val) {
                              if (isLastAuto) return;
                              double entered = double.tryParse(val) ?? 0;
                              if (totalExpense > 0) {
                                final otherHasAuto = _selectedExactMembers.any(
                                  (u) =>
                                      u != uid &&
                                      !_manuallyEditedExact.contains(u),
                                );
                                double otherSum = 0;
                                for (var other in _selectedExactMembers) {
                                  if (other == uid) continue;
                                  if (!otherHasAuto ||
                                      _manuallyEditedExact.contains(other)) {
                                    otherSum += (_exactSplits[other] ?? 0);
                                  }
                                }
                                final maxAllowed = (totalExpense - otherSum)
                                    .clamp(0.0, totalExpense);
                                if (entered > maxAllowed) {
                                  entered = maxAllowed;
                                  final clampedText = _formatPercent(entered);
                                  final ctrl = _exactControllers[uid];
                                  if (ctrl != null) {
                                    ctrl.value = TextEditingValue(
                                      text: clampedText,
                                      selection: TextSelection.collapsed(
                                        offset: clampedText.length,
                                      ),
                                    );
                                  }
                                }
                              }
                              setState(() {
                                _exactSplits[uid] = entered;
                                _manuallyEditedExact.add(uid);
                                _distributeRemainingExact();
                              });
                            },
                          ),
                        ),
                        if (isRemainderTarget)
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'Auto',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else if (!isAuto)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _manuallyEditedExact.remove(uid);
                                _exactSplits[uid] = 0;
                                _distributeRemainingExact();
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(left: 3),
                              child: Icon(
                                Icons.refresh,
                                size: 15,
                                color: Colors.grey[500],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  Future<void> _pickReceipt() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 78,
    );
    if (image != null) {
      setState(() => _receiptImage = image);
    }
  }

  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) return;

    // Payer Validation
    if (!_isMultiPayer && _selectedPayer == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select who paid')));
      return;
    }

    final amount = double.parse(_amountController.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Amount must be greater than 0')),
      );
      return;
    }

    // Multi-Payer Sum Validation
    Map<String, double> finalPayers = {};
    if (_isMultiPayer) {
      double sum = 0;
      _payersMap.forEach((uid, amt) {
        if (amt > 0) {
          finalPayers[uid] = amt;
          sum += amt;
        }
      });

      if (finalPayers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select at least one payer')),
        );
        return;
      }

      if ((sum - amount).abs() > 0.1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payer amounts (₹$sum) must equal Total (₹$amount)'),
          ),
        );
        return;
      }
    } else {
      finalPayers = {_selectedPayer!: amount};
    }

    final splits = _calculateFinalSplits(amount);
    if (splits == null) return; // Error handled inside

    setState(() => _isLoading = true);

    try {
      final firestore = context.read<FirestoreService>();
      String? receiptUrl = widget.expense?.receiptUrl;

      if (_receiptImage != null) {
        // Upload image
        receiptUrl = await firestore.uploadReceipt(
          _receiptImage!,
          widget.roomId,
        );
      }

      // Determine primary paidBy (for legacy/display compatibility)
      // If multiple, just pick the one with max amount or first one.
      // The backend 'payers' map is the source of truth for calculations.
      String primaryPayer = finalPayers.keys.first;
      if (finalPayers.length > 1) {
        // Optional: find max payer
        double max = -1;
        finalPayers.forEach((uid, amt) {
          if (amt > max) {
            max = amt;
            primaryPayer = uid;
          }
        });
      }

      final trimmedDesc = _descriptionController.text.trim();
      final shouldResolveInBackground =
          widget.expense == null &&
          !_categoryManuallySelected &&
          _selectedCategory == 'Other';

      if (shouldResolveInBackground) {
        final localCat = CategoryPredictor.predictLocal(
          trimmedDesc,
          roomId: widget.roomId,
        );
        if (localCat != 'Other') {
          _selectedCategory = localCat;
        }
      }

      if (widget.expense == null) {
        final expenseId = await firestore.addExpense(
          roomId: widget.roomId,
          description: trimmedDesc,
          amount: amount,
          paidBy: primaryPayer,
          category: _selectedCategory,
          splitAmong: splits.keys.toList(),
          splits: splits,
          notes: _notesController.text.trim(),
          receiptUrl: receiptUrl,
          payers: finalPayers,
        );

        if (shouldResolveInBackground && _selectedCategory == 'Other') {
          _resolveCategoryInBackground(
            roomId: widget.roomId,
            expenseId: expenseId,
            productName: trimmedDesc,
          );
        }
      } else {
        await firestore.updateExpense(
          roomId: widget.roomId,
          expenseId: widget.expense!.id,
          description: trimmedDesc,
          amount: amount,
          paidBy: primaryPayer,
          category: _selectedCategory,
          splitAmong: splits.keys.toList(),
          splits: splits,
          notes: _notesController.text.trim(),
          receiptUrl: receiptUrl,
          payers: finalPayers,
        );
      }

      if (_categoryManuallySelected) {
        CategoryPredictor.learnManualOverride(
          roomId: widget.roomId,
          productName: trimmedDesc,
          category: _selectedCategory,
        );
      }

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  /// Resolves DB/AI category in the background without blocking the user,
  /// then silently updates the newly created expense's category in Firestore.
  static Future<void> _resolveCategoryInBackground({
    required String roomId,
    required String expenseId,
    required String productName,
  }) async {
    try {
      final predicted = await CategoryPredictor.predictWithAiFallback(
        productName,
        roomId: roomId,
      );
      if (predicted != 'Other') {
        await FirebaseFirestore.instance
            .collection('rooms')
            .doc(roomId)
            .collection('expenses')
            .doc(expenseId)
            .update({'category': predicted});
      }
    } catch (_) {
      // Fail silently; expense remains saved under 'Other'
    }
  }

  Map<String, double>? _calculateFinalSplits(double totalAmount) {
    Map<String, double> finalSplits = {};

    if (_splitMethod == SplitMethod.equal) {
      if (_selectedSplitMembers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Select at least one member to split with'),
          ),
        );
        return null;
      }
      final totalExtras = _selectedSplitMembers.fold<double>(
        0.0,
        (totalSum, uid) => totalSum + (_equalExtraSplits[uid] ?? 0.0),
      );
      if (totalExtras > totalAmount + 0.01) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Personal extras (₹${totalExtras.toStringAsFixed(2)}) cannot exceed total (₹${totalAmount.toStringAsFixed(2)})',
            ),
          ),
        );
        return null;
      }
      final remaining = (totalAmount - totalExtras).clamp(0.0, totalAmount);
      final perPerson = remaining / _selectedSplitMembers.length;
      for (var uid in _selectedSplitMembers) {
        finalSplits[uid] = perPerson + (_equalExtraSplits[uid] ?? 0.0);
      }
    } else if (_splitMethod == SplitMethod.percentage) {
      double totalPercent = 0;
      _percentageSplits.forEach((uid, percent) {
        if (percent > 0) {
          totalPercent += percent;
          finalSplits[uid] = (percent / 100) * totalAmount;
        }
      });
      if ((totalPercent - 100).abs() > 0.1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Percentages must equal 100% (Current: $totalPercent%)',
            ),
          ),
        );
        return null;
      }
    } else if (_splitMethod == SplitMethod.exact) {
      double totalAllocated = 0;
      _exactSplits.forEach((uid, amt) {
        if (amt > 0) {
          totalAllocated += amt;
          finalSplits[uid] = amt;
        }
      });
      if ((totalAllocated - totalAmount).abs() > 0.1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Split amounts must equal ₹$totalAmount (Current: ₹$totalAllocated)',
            ),
          ),
        );
        return null;
      }
    }

    if (finalSplits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid split configuration')),
      );
      return null;
    }

    return finalSplits;
  }
}

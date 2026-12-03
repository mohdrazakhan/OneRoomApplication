// lib/screens/community/post_market_item_sheet.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/community_profile.dart';
import '../../models/market_item.dart';
import '../../services/community_service.dart';

class PostMarketItemSheet extends StatefulWidget {
  final CommunityProfile userProfile;
  final MarketItem? existingItem;

  const PostMarketItemSheet({
    super.key,
    required this.userProfile,
    this.existingItem,
  });

  @override
  State<PostMarketItemSheet> createState() => _PostMarketItemSheetState();
}

class _PostMarketItemSheetState extends State<PostMarketItemSheet> {
  static const int _maxImages = 6;
  static const Color _surface = Color(0xFFF8FAFF);
  static const Color _inner = Color(0xFFEEF2FA);
  static const Color _accent = Color(0xFF6C63FF);
  static const Color _accentSoft = Color(0xFFECE9FF);
  static const Color _textPrimary = Color(0xFF1A1F36);
  static const Color _textSecondary = Color(0xFF5E667A);
  static const Color _shadowDark = Color(0xFFD0D8EC);

  final _formKey = GlobalKey<FormState>();
  final _communityService = CommunityService();
  final _imagePicker = ImagePicker();

  late TextEditingController _titleController;
  late TextEditingController _priceController;
  late TextEditingController _descriptionController;
  late TextEditingController _cityController;
  late TextEditingController _pinController;

  late String _selectedCategory;
  late String _selectedCondition;
  final List<File?> _slotFiles = List<File?>.filled(6, null);
  final List<String?> _slotUrls = List<String?>.filled(6, null);
  String? _imageError;
  String? _locationError;
  bool _isLoading = false;
  bool _isDetectingLocation = false;
  final FocusNode _descriptionFocusNode = FocusNode();
  bool _isDescriptionFocused = false;

  bool get _isEditing => widget.existingItem != null;
  int get _totalImageCount {
    var count = 0;
    for (var i = 0; i < 6; i++) {
      if (_slotFiles[i] != null || _slotUrls[i] != null) count++;
    }
    return count;
  }

  static const List<({String label, IconData icon})> _photoSlots = [
    (label: 'Front', icon: Icons.center_focus_strong_outlined),
    (label: 'Back', icon: Icons.flip_to_back_rounded),
    (label: 'Right', icon: Icons.rotate_right_rounded),
    (label: 'Left', icon: Icons.rotate_left_rounded),
    (label: 'Top', icon: Icons.vertical_align_top_rounded),
    (label: 'Bottom', icon: Icons.vertical_align_bottom_rounded),
  ];

  static const List<String> _categories = [
    'Furniture',
    'Appliances',
    'Kitchen',
    'Electronics',
    'Bedding',
    'Other',
  ];

  static const List<String> _conditions = [
    'Like New',
    'Gently Used',
    'Fair',
    'Worst',
  ];

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _titleController = TextEditingController(text: item?.title ?? '');
    _priceController = TextEditingController(
      text: item != null ? item.price.toStringAsFixed(0) : '',
    );
    _descriptionController =
        TextEditingController(text: item?.description ?? '');
    _descriptionFocusNode.addListener(() {
      if (mounted) {
        setState(() {
          _isDescriptionFocused = _descriptionFocusNode.hasFocus;
        });
      }
    });
    final rawCity = item?.city ?? widget.userProfile.city ?? '';
    final pinMatch = RegExp(r'(?:[\s,\-]+)(\d{5,6})$').firstMatch(rawCity.trim());
    final initialPin = pinMatch?.group(1) ?? '';
    final initialAddress = pinMatch != null
        ? rawCity.trim().substring(0, pinMatch.start).trim()
        : rawCity;
    _cityController = TextEditingController(text: initialAddress);
    _pinController = TextEditingController(text: initialPin);
    _selectedCategory = _categories.contains(item?.category)
        ? item!.category
        : 'Furniture';
    _selectedCondition = _conditions.contains(item?.condition)
        ? item!.condition
        : 'Gently Used';
    final existing = item?.allImages ?? const [];
    for (var i = 0; i < existing.length && i < 6; i++) {
      _slotUrls[i] = existing[i];
    }

    // Auto-detect full address for new listings if empty
    if (!_isEditing && _cityController.text.trim().isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _detectCurrentAddress(silent: true);
      });
    }
  }

  Future<void> _detectCurrentAddress({bool silent = false}) async {
    if (_isDetectingLocation) return;
    setState(() {
      _isDetectingLocation = true;
      _locationError = null;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!silent && mounted) {
          setState(() {
            _locationError =
                'GPS is turned off. Please enable Location Services.';
          });
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (!silent && mounted) {
          setState(() {
            _locationError =
                'Location permission denied. Allow location access and try again.';
          });
        }
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (!silent && mounted) {
          setState(() {
            _locationError =
                'Location permission permanently denied. Enable it in App Settings.';
          });
        }
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (e) {
        debugPrint('⚠️ High-accuracy GPS timed out, trying fallback: $e');
        position = await Geolocator.getLastKnownPosition();
        position ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );
      }

      final placemarks = await Geocoding().placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        final parts = <String>[
          if ((p.name ?? '').trim().isNotEmpty &&
              p.name!.trim() != p.street?.trim())
            p.name!.trim(),
          if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
          if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
          if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
          if ((p.administrativeArea ?? '').trim().isNotEmpty)
            p.administrativeArea!.trim(),
        ];

        final seen = <String>{};
        final uniqueParts = parts.where((part) => seen.add(part)).toList();
        var fullAddress = uniqueParts.join(', ');
        if (fullAddress.length > 200) {
          fullAddress = fullAddress.substring(0, 200).trimRight();
        }
        var detectedPin = (p.postalCode ?? '')
            .replaceAll(RegExp(r'\D'), '')
            .trim();
        if (detectedPin.length < 5 || detectedPin.length > 6) {
          final fallbackMatch = RegExp(
            r'\b(\d{6}|\d{5})\b',
          ).firstMatch('${p.street ?? ''} ${p.name ?? ''} $fullAddress');
          if (fallbackMatch != null) {
            detectedPin = fallbackMatch.group(1)!;
          }
        }
        setState(() {
          if (fullAddress.isNotEmpty) {
            _cityController.text = fullAddress;
          }
          if (detectedPin.length >= 5 && detectedPin.length <= 6) {
            _pinController.text = detectedPin;
          }
          _locationError = null;
        });
      }
    } catch (e) {
      debugPrint('❌ Auto-detect location error: $e');
      if (!silent && mounted) {
        setState(() {
          _locationError =
              'Could not detect location. Please rebuild the app if you just added location permissions, or enter manually.';
        });
      }
    } finally {
      if (mounted) setState(() => _isDetectingLocation = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _cityController.dispose();
    _pinController.dispose();
    _descriptionFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickSlotImage(int slotIndex, ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 960,
        maxHeight: 960,
        imageQuality: 70,
      );
      if (picked != null && mounted) {
        setState(() {
          _slotFiles[slotIndex] = File(picked.path);
          _slotUrls[slotIndex] = null;
          _imageError = null;
        });
      }
    } catch (e) {
      debugPrint('Error picking slot image: $e');
    }
  }

  void _showSlotPickerMenu(int slotIndex) {
    final slotLabel = _photoSlots[slotIndex].label;
    showModalBottomSheet(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '$slotLabel View Photo',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: _textPrimary,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: _accent),
                title: const Text('Take Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickSlotImage(slotIndex, ImageSource.camera);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.photo_library_rounded, color: _accent),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickSlotImage(slotIndex, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    final formValid = _formKey.currentState!.validate();
    if (_totalImageCount < 1) {
      setState(() => _imageError = 'Please add at least 1 photo (max 6)');
      return;
    }
    if (!formValid) return;

    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid price'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final addressTrimmed = _cityController.text.trim();
      final pinTrimmed = _pinController.text.trim();
      final combinedAddress = '$addressTrimmed - $pinTrimmed';
      final cityValue = combinedAddress.length > 250
          ? combinedAddress.substring(0, 250).trimRight()
          : combinedAddress;
      final descValue = _descriptionController.text.trim().isEmpty
          ? 'No additional description'
          : _descriptionController.text.trim();

      final existingUrlsToKeep = <String>[
        for (var i = 0; i < 6; i++)
          if (_slotUrls[i] != null) _slotUrls[i]!,
      ];
      final filesToUpload = <File>[
        for (var i = 0; i < 6; i++)
          if (_slotFiles[i] != null) _slotFiles[i]!,
      ];

      if (_isEditing) {
        await _communityService.updateMarketItem(
          itemId: widget.existingItem!.id,
          sellerUid: widget.userProfile.uid,
          title: _titleController.text,
          description: descValue,
          price: price,
          category: _selectedCategory,
          condition: _selectedCondition,
          city: cityValue,
          existingImageUrls: existingUrlsToKeep,
          newImageFiles: filesToUpload,
        );
      } else {
        await _communityService.postMarketItem(
          sellerUid: widget.userProfile.uid,
          sellerName: widget.userProfile.displayName,
          sellerGender: widget.userProfile.gender,
          sellerAvatar: widget.userProfile.avatarUrl,
          title: _titleController.text,
          description: descValue,
          price: price,
          category: _selectedCategory,
          condition: _selectedCondition,
          city: cityValue,
          imageFiles: filesToUpload,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Listing updated successfully!'
                  : 'Item posted to Flea Market!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save item: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _shadowDark,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  GestureDetector(
                    onTap: _isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _inner,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.9),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: _textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _isEditing
                          ? Icons.edit_note_rounded
                          : Icons.sell_outlined,
                      color: _accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'Update Listing' : 'Sell an Item',
                          style: const TextStyle(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                          ),
                        ),
                        Text(
                          _isEditing
                              ? 'Edit details, price, or photos anytime'
                              : 'List furniture, appliances, or room essentials',
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Photos header (1 to 6 required)
              Row(
                children: [
                  const Text(
                    'Photos (Min 1, Max 6) *',
                    style: TextStyle(
                      color: _accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$_totalImageCount/$_maxImages',
                    style: TextStyle(
                      color: _totalImageCount >= 1
                          ? _textSecondary
                          : Colors.redAccent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              SizedBox(
                height: 106,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final slotWidth = (constraints.maxWidth - 20) / 3;
                    return ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: 6,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final slot = _photoSlots[index];
                        final file = _slotFiles[index];
                        final url = _slotUrls[index];
                        final hasPhoto = file != null || url != null;

                        return SizedBox(
                          width: slotWidth,
                          child: GestureDetector(
                            onTap: () => _showSlotPickerMenu(index),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _inner,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _imageError != null && !hasPhoto
                                      ? Colors.redAccent.withValues(alpha: 0.6)
                                      : (hasPhoto
                                            ? _accent.withValues(alpha: 0.4)
                                            : Colors.white.withValues(
                                                alpha: 0.95,
                                              )),
                                  width: 1.4,
                                ),
                              ),
                              child: hasPhoto
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(15),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (file != null)
                                            Image.file(file, fit: BoxFit.cover)
                                          else
                                            Image.network(
                                              url!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Center(
                                                    child: Icon(
                                                      Icons.broken_image_rounded,
                                                    ),
                                                  ),
                                            ),
                                          Positioned(
                                            top: 4,
                                            right: 4,
                                            child: GestureDetector(
                                              onTap: () => setState(() {
                                                _slotFiles[index] = null;
                                                _slotUrls[index] = null;
                                              }),
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: const BoxDecoration(
                                                  color: Colors.black54,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            left: 5,
                                            bottom: 5,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.65,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                slot.label,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: _accentSoft,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Icon(
                                            slot.icon,
                                            size: 20,
                                            color: _accent,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          slot.label,
                                          style: const TextStyle(
                                            color: _textPrimary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const Text(
                                          'Tap to add',
                                          style: TextStyle(
                                            color: _textSecondary,
                                            fontSize: 9.5,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),

              if (_imageError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _imageError!,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Item Name *
              _fieldLabel('Item Name *'),
              TextFormField(
                controller: _titleController,
                maxLength: 60,
                style: const TextStyle(color: _textPrimary, fontSize: 14),
                decoration: _clayInputDecoration(
                  hint: 'e.g., Study Table, Symphony Cooler',
                  prefixIcon: Icons.inventory_2_outlined,
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Item name is required';
                  if (trimmed.length < 3) {
                    return 'Item name must be at least 3 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),

              // Price *
              _fieldLabel('Price (₹) *'),
              TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                style: const TextStyle(color: _textPrimary, fontSize: 14),
                decoration: _clayInputDecoration(
                  hint: '500',
                  prefixIcon: Icons.currency_rupee_rounded,
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Price is required';
                  final parsed = double.tryParse(trimmed);
                  if (parsed == null) return 'Enter a valid amount';
                  if (parsed <= 0) return 'Price must be greater than ₹0';
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // Full Address * with max-accuracy Auto-Detect
              Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Text(
                      'Full Address *',
                      style: TextStyle(
                        color: _accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: _isDetectingLocation
                        ? null
                        : () => _detectCurrentAddress(silent: false),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isDetectingLocation)
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: _accent,
                              ),
                            )
                          else
                            const Icon(
                              Icons.my_location_rounded,
                              size: 13,
                              color: _accent,
                            ),
                          const SizedBox(width: 5),
                          Text(
                            _isDetectingLocation
                                ? 'Detecting...'
                                : 'Auto-Detect',
                            style: const TextStyle(
                              color: _accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_locationError != null) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                  child: Text(
                    _locationError!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              TextFormField(
                controller: _cityController,
                maxLines: 3,
                maxLength: 200,
                style: const TextStyle(color: _textPrimary, fontSize: 14),
                decoration: _clayInputDecoration(
                  hint: 'House/Flat no., Street, Sector, City',
                  prefixIcon: Icons.location_on_outlined,
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Full address is required';
                  if (trimmed.length < 5) {
                    return 'Enter a complete address (min 5 characters)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              _fieldLabel('PIN Code *'),
              TextFormField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(color: _textPrimary, fontSize: 14),
                decoration: _clayInputDecoration(
                  hint: '6-digit PIN code (e.g. 201309)',
                  prefixIcon: Icons.pin_drop_outlined,
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return 'PIN code is required';
                  if (!RegExp(r'^\d{5,6}$').hasMatch(trimmed)) {
                    return 'Enter a valid 5 or 6-digit PIN code';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // 1-tap Category chips
              _fieldLabel('Category'),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    final selected = _selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(cat),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = cat),
                      selectedColor: _accent,
                      backgroundColor: _inner,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : _textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      side: BorderSide(
                        color: selected
                            ? _accent
                            : Colors.white.withValues(alpha: 0.95),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // 1-tap Condition chips (Like New, Gently Used, Fair, Worst)
              _fieldLabel('Condition'),
              Row(
                children: _conditions.map((cond) {
                  final selected = _selectedCondition == cond;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: cond == _conditions.last ? 0 : 6,
                      ),
                      child: InkWell(
                        onTap: () => setState(() => _selectedCondition = cond),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected ? _accent : _inner,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? _accent
                                  : Colors.white.withValues(alpha: 0.95),
                            ),
                          ),
                          child: Text(
                            cond,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : _textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Description (Optional, max 300 chars)
              _fieldLabel('Description (Optional)'),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: TextFormField(
                  controller: _descriptionController,
                  focusNode: _descriptionFocusNode,
                  minLines: _isDescriptionFocused ? 6 : 3,
                  maxLines: _isDescriptionFocused ? 8 : 3,
                  maxLength: 300,
                  style: const TextStyle(color: _textPrimary, fontSize: 14),
                  decoration: _clayInputDecoration(
                    hint: 'Reason for selling, age, or condition details',
                    prefixIcon:
                        _isDescriptionFocused ? null : Icons.notes_rounded,
                  ),
                  validator: (val) {
                    if (val != null && val.trim().length > 300) {
                      return 'Description cannot exceed 300 characters';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 18),

              // Gradient Pill Submit Button
              Container(
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF8378FF), Color(0xFF5A4FF3)],
                  ),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withValues(alpha: 0.35),
                      offset: const Offset(0, 8),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _isLoading ? null : _handleSubmit,
                    borderRadius: BorderRadius.circular(26),
                    child: Center(
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.2,
                              ),
                            )
                          : Text(
                              _isEditing
                                  ? 'Update Listing'
                                  : 'Post to Flea Market',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: _accent,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
      ),
    );
  }

  InputDecoration _clayInputDecoration({
    required String hint,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintMaxLines: 2,
      errorMaxLines: 2,
      filled: true,
      fillColor: _inner,
      prefixIcon: prefixIcon == null
          ? null
          : Padding(
        padding: const EdgeInsets.only(left: 8, right: 8),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: _shadowDark.withValues(alpha: 0.45),
                offset: const Offset(2, 2),
                blurRadius: 5,
              ),
            ],
          ),
          child: Icon(prefixIcon, color: _accent, size: 17),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 36),
      hintStyle: const TextStyle(color: _textSecondary, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.95)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }
}

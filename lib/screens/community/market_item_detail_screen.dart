import 'package:flutter/material.dart';

import '../../models/community_profile.dart';
import '../../models/market_item.dart';
import '../../services/community_service.dart';
import '../../widgets/safe_web_image.dart';
import 'post_market_item_sheet.dart';

class MarketItemDetailScreen extends StatefulWidget {
  final MarketItem item;
  final CommunityProfile currentProfile;
  final VoidCallback onChatWithSeller;
  final VoidCallback onShowBuyerChats;
  final bool initialIsFavorite;
  final ValueChanged<bool>? onFavoriteChanged;

  const MarketItemDetailScreen({
    super.key,
    required this.item,
    required this.currentProfile,
    required this.onChatWithSeller,
    required this.onShowBuyerChats,
    this.initialIsFavorite = false,
    this.onFavoriteChanged,
  });

  @override
  State<MarketItemDetailScreen> createState() => _MarketItemDetailScreenState();
}

class _MarketItemDetailScreenState extends State<MarketItemDetailScreen> {
  final PageController _pageController = PageController();
  final CommunityService _communityService = CommunityService();

  int _currentPage = 0;
  late bool _isFavorite;
  late String _currentStatus;
  bool _isUpdatingStatus = false;

  static const List<String> _listingStatuses = [
    'Available',
    'Reserved',
    'Sold Out',
  ];

  static const List<String> _reportReasons = [
    'Fake / Scam',
    'Prohibited Item',
    'Misleading Price or Details',
    'Already Sold',
    'Inappropriate Content',
    'Other',
  ];

  static const Color _bg = Color(0xFFF3F5FC);
  static const Color _card = Color(0xFFFFFFFF);
  static const Color _inner = Color(0xFFF0F3FA);
  static const Color _accent = Color(0xFF635BFF);
  static const Color _accentSoft = Color(0xFFEDEFFF);
  static const Color _textPrimary = Color(0xFF1F2430);
  static const Color _textSecondary = Color(0xFF687082);

  bool get _isOwner => widget.item.sellerUid == widget.currentProfile.uid;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.initialIsFavorite;
    _currentStatus = widget.item.status;
    _loadFavoriteState();
  }

  Future<void> _loadFavoriteState() async {
    final ids = await _communityService.getFavoriteMarketItemIds(
      widget.currentProfile.uid,
    );
    if (mounted) {
      setState(() => _isFavorite = ids.contains(widget.item.id));
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  Color _statusBgColor(String status) {
    switch (status) {
      case 'Sold Out':
        return const Color(0xFFFFEBEB);
      case 'Reserved':
        return const Color(0xFFFFF4E5);
      default:
        return const Color(0xFFE9F8EE);
    }
  }

  Color _statusFgColor(String status) {
    switch (status) {
      case 'Sold Out':
        return const Color(0xFFD93025);
      case 'Reserved':
        return const Color(0xFFB45309);
      default:
        return const Color(0xFF1E8E3E);
    }
  }

  Future<void> _toggleFavorite() async {
    final next = await _communityService.toggleFavoriteMarketItem(
      widget.currentProfile.uid,
      widget.item.id,
    );
    if (!mounted) return;
    setState(() => _isFavorite = next);
    widget.onFavoriteChanged?.call(next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next ? 'Saved to favorites' : 'Removed from favorites',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _changeStatus(String newStatus) async {
    if (_isUpdatingStatus || newStatus == _currentStatus) return;
    final previous = _currentStatus;
    setState(() {
      _isUpdatingStatus = true;
      _currentStatus = newStatus;
    });
    try {
      await _communityService.updateMarketItemStatus(widget.item.id, newStatus);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Listing marked as $newStatus'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _currentStatus = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update status: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingStatus = false);
    }
  }

  void _openEditSheet(MarketItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PostMarketItemSheet(
        userProfile: widget.currentProfile,
        existingItem: item,
      ),
    );
  }

  Future<void> _confirmAndDeleteListing() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete Listing?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'This will remove the listing from the Flea Market for users. Your listing history and chats remain safely saved.',
          style: TextStyle(fontSize: 13.5, color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isUpdatingStatus = true);
    try {
      await _communityService.softDeleteMarketItem(widget.item.id);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Listing deleted'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdatingStatus = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not delete listing: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  void _openReportSheet() {
    var selectedReason = _reportReasons.first;
    final detailsController = TextEditingController();
    var submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 14,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD5DCEB),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Icon(Icons.flag_rounded, color: Colors.redAccent),
                    SizedBox(width: 8),
                    Text(
                      'Report Listing',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Help keep OneRoom Flea Market safe by telling us what is wrong with this listing.',
                  style: TextStyle(fontSize: 12.5, color: _textSecondary),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _reportReasons.map((reason) {
                    final selected = selectedReason == reason;
                    return ChoiceChip(
                      label: Text(reason),
                      selected: selected,
                      onSelected: (_) =>
                          setSheetState(() => selectedReason = reason),
                      selectedColor: Colors.redAccent,
                      backgroundColor: _card,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : _textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: detailsController,
                  maxLines: 3,
                  maxLength: 250,
                  decoration: InputDecoration(
                    hintText: 'Additional details (optional)...',
                    filled: true,
                    fillColor: _card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            setSheetState(() => submitting = true);
                            try {
                              await _communityService.reportMarketItem(
                                itemId: widget.item.id,
                                itemTitle: widget.item.title,
                                sellerUid: widget.item.sellerUid,
                                reporterUid: widget.currentProfile.uid,
                                reporterName: widget.currentProfile.displayName,
                                reason: selectedReason,
                                details: detailsController.text,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Listing reported. Thank you for keeping the community safe.',
                                    ),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(() => submitting = false);
                              }
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Could not submit report: $e'),
                                    backgroundColor: Colors.redAccent,
                                  ),
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Submit Report',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(detailsController.dispose);
  }

  void _openFullScreenImage(List<String> images, int initialIndex) {
    final fullScreenController = PageController(initialPage: initialIndex);
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) {
        var activeIndex = initialIndex;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => Stack(
            children: [
              PageView.builder(
                controller: fullScreenController,
                itemCount: images.length,
                onPageChanged: (idx) => setDialogState(() => activeIndex = idx),
                itemBuilder: (_, index) => InteractiveViewer(
                  child: Center(
                    child: SafeWebImage(
                      images[index],
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.broken_image_rounded,
                        color: Colors.white54,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: MediaQuery.of(ctx).padding.top + 12,
                right: 16,
                child: IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
              if (images.length > 1)
                Positioned(
                  bottom: MediaQuery.of(ctx).padding.bottom + 24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${activeIndex + 1} / ${images.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ).whenComplete(fullScreenController.dispose);
  }

  Widget _overlayIconButton({
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
      ),
    );
  }

  static const ColorFilter _grayscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0,      0,      0,      1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MarketItem?>(
      stream: _communityService.streamMarketItemById(widget.item.id),
      initialData: widget.item,
      builder: (context, snapshot) {
        final item = snapshot.data ?? widget.item;
        final liveStatus = _isUpdatingStatus ? _currentStatus : item.status;
        final images = item.allImages;
        final isSoldOut = liveStatus == 'Sold Out';

        return Scaffold(
      backgroundColor: _bg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                SizedBox(
                  height: 340,
                  width: double.infinity,
                  child: ColorFiltered(
                    colorFilter: isSoldOut
                        ? _grayscaleFilter
                        : const ColorFilter.mode(
                            Colors.transparent,
                            BlendMode.dst,
                          ),
                    child: images.isNotEmpty
                        ? PageView.builder(
                            controller: _pageController,
                            itemCount: images.length,
                            onPageChanged: (idx) =>
                                setState(() => _currentPage = idx),
                            itemBuilder: (_, index) => GestureDetector(
                              onTap: () => _openFullScreenImage(images, index),
                              child: SafeWebImage(
                                images[index],
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: _inner,
                                  child: const Center(
                                    child: Icon(
                                      Icons.broken_image_rounded,
                                      size: 48,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Container(
                            color: _inner,
                            child: const Center(
                              child: Icon(
                                Icons.weekend_rounded,
                                size: 64,
                                color: _textSecondary,
                              ),
                            ),
                          ),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  left: 14,
                  child: _overlayIconButton(
                    icon: Icons.arrow_back_rounded,
                    iconColor: _textPrimary,
                    onTap: () => Navigator.of(context).pop(),
                    tooltip: 'Back',
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  right: 14,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _overlayIconButton(
                        icon: _isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        iconColor: _isFavorite ? Colors.redAccent : _textPrimary,
                        onTap: _toggleFavorite,
                        tooltip: _isFavorite ? 'Remove favorite' : 'Save favorite',
                      ),
                      const SizedBox(width: 8),
                      if (_isOwner) ...[
                        GestureDetector(
                          onTap: () => _openEditSheet(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.edit_rounded, size: 15, color: _accent),
                                SizedBox(width: 5),
                                Text(
                                  'Edit',
                                  style: TextStyle(
                                    color: _textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _overlayIconButton(
                          icon: Icons.delete_outline_rounded,
                          iconColor: Colors.redAccent,
                          onTap: _confirmAndDeleteListing,
                          tooltip: 'Delete listing',
                        ),
                      ] else
                        _overlayIconButton(
                          icon: Icons.flag_outlined,
                          iconColor: Colors.redAccent,
                          onTap: _openReportSheet,
                          tooltip: 'Report listing',
                        ),
                    ],
                  ),
                ),
                if (images.length > 1)
                  Positioned(
                    bottom: 14,
                    left: 0,
                    right: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(images.length, (i) {
                        final active = i == _currentPage;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: active ? 20 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: active
                                ? _accent
                                : Colors.white.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        );
                      }),
                    ),
                  ),
                if (images.length > 1)
                  Positioned(
                    bottom: 12,
                    right: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${_currentPage + 1}/${images.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFDCE1EF).withValues(alpha: 0.7),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '₹${item.price.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: Colors.green,
                              ),
                            ),
                            const Spacer(),
                            _pillBadge(
                              liveStatus,
                              bg: _statusBgColor(liveStatus),
                              fg: _statusFgColor(liveStatus),
                            ),
                            const SizedBox(width: 6),
                            _pillBadge(
                              item.category,
                              bg: _accentSoft,
                              fg: _accent,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: _textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _pillBadge(
                              item.condition,
                              bg: _inner,
                              fg: _textSecondary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 17,
                              color: _accent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.city,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: _textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              size: 15,
                              color: _textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Posted ${_formatTimeAgo(item.createdAt)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_isOwner) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFDCE1EF)
                                .withValues(alpha: 0.7),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Listing Status',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Let buyers know if this item is still available',
                            style: TextStyle(
                              fontSize: 12,
                              color: _textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: _listingStatuses.map((status) {
                              final selected = liveStatus == status;
                              final fg = _statusFgColor(status);
                              final bg = _statusBgColor(status);
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: status == _listingStatuses.last
                                        ? 0
                                        : 8,
                                  ),
                                  child: GestureDetector(
                                    onTap: _isUpdatingStatus
                                        ? null
                                        : () => _changeStatus(status),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected ? fg : bg,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: selected
                                              ? fg
                                              : fg.withValues(alpha: 0.25),
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          status,
                                          style: TextStyle(
                                            color: selected ? Colors.white : fg,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFDCE1EF).withValues(alpha: 0.7),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.description.trim().isEmpty
                              ? 'No additional description provided.'
                              : item.description.trim(),
                          style: const TextStyle(
                            fontSize: 14,
                            color: _textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFDCE1EF).withValues(alpha: 0.7),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: _accentSoft,
                          backgroundImage:
                              (item.sellerAvatar != null &&
                                  item.sellerAvatar!.isNotEmpty)
                              ? cachedImageProvider(item.sellerAvatar!)
                              : null,
                          child:
                              (item.sellerAvatar == null ||
                                  item.sellerAvatar!.isEmpty)
                              ? Text(
                                  item.sellerName.isNotEmpty
                                      ? item.sellerName[0].toUpperCase()
                                      : 'R',
                                  style: const TextStyle(
                                    color: _accent,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.sellerName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isOwner
                                    ? 'Your listing'
                                    : 'OneRoom Community Seller',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!_isOwner)
                          TextButton.icon(
                            onPressed: _openReportSheet,
                            icon: const Icon(
                              Icons.flag_outlined,
                              size: 16,
                              color: Colors.redAccent,
                            ),
                            label: const Text(
                              'Report',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: _card,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: _isOwner
              ? Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openEditSheet(item),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit Listing'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _accent,
                          side: const BorderSide(color: _accent),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: widget.onShowBuyerChats,
                        icon: const Icon(Icons.forum_outlined, size: 18),
                        label: const Text('Buyer Chats'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed:
                        liveStatus == 'Sold Out' ? null : widget.onChatWithSeller,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                    ),
                    label: Text(
                      liveStatus == 'Sold Out' ? 'Sold Out' : 'Chat with Seller',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      disabledForegroundColor: Colors.grey.shade600,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
      },
    );
  }

  Widget _pillBadge(String label, {required Color bg, required Color fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

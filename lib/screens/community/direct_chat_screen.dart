// lib/screens/community/direct_chat_screen.dart
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import '../../models/direct_message.dart';
import '../../models/direct_chat_thread.dart';
import '../../models/market_item.dart';
import '../../services/community_service.dart';
import '../../services/notification_service.dart';

class DirectChatScreen extends StatefulWidget {
  final String chatId;
  final String currentUid;
  final String otherUserName;
  final String otherUserGender;
  final String? otherUserAvatar;
  final String? otherUid;
  final String? currentUserName;
  final String? currentUserGender;
  final String? currentUserAvatar;
  final bool? isDarkMode;
  final MarketItem? marketItem;

  const DirectChatScreen({
    super.key,
    required this.chatId,
    required this.currentUid,
    required this.otherUserName,
    required this.otherUserGender,
    this.otherUserAvatar,
    this.otherUid,
    this.currentUserName,
    this.currentUserGender,
    this.currentUserAvatar,
    this.isDarkMode,
    this.marketItem,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen>
    with WidgetsBindingObserver {
  final _communityService = CommunityService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _audioPlayer = AudioPlayer();
  final _picker = ImagePicker();
  String? _lastTopMessageId;
  bool _isSending = false;
  final List<_PendingMediaUpload> _pendingUploads = [];
  late bool _isDarkMode;

  // Swipe to Reply, Delete & WhatsApp-style Selection State
  DirectMessage? _replyingTo;
  Set<String> _deletedForMeMessageIds = {};
  final Set<String> _selectedMessageIds = {};
  final Set<String> _markedReadIds = {};
  List<DirectMessage> _latestMessages = [];
  StreamSubscription<DirectChatThread?>? _chatThreadSub;
  DirectChatThread? _chatThread;
  bool get _isSelectionMode => _selectedMessageIds.isNotEmpty;

  static const _securityChannel =
      MethodChannel('com.oneroom.app/screen_security');
  bool _showMarketSafetyNotice = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService().activeDirectChatId = widget.chatId;
    _isDarkMode = widget.isDarkMode ?? false;
    _loadThemePreference();
    _loadDeletedMessages();

    // Protect private chat from screenshot and screen recording
    _securityChannel.invokeMethod('enableSecureMode').catchError((_) {});

    _chatThreadSub = _communityService
        .streamDirectChatThread(widget.chatId)
        .listen((thread) {
      if (mounted) {
        setState(() => _chatThread = thread);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService().activeDirectChatId = widget.chatId;
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      if (NotificationService().activeDirectChatId == widget.chatId) {
        NotificationService().activeDirectChatId = null;
      }
    }
  }

  Future<void> _loadThemePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDark = prefs.getBool('roomie_lounge_dark_mode');
      if (savedDark != null && mounted) {
        setState(() {
          _isDarkMode = savedDark;
        });
      }
    } catch (e) {
      debugPrint('Error loading theme preference in chat: $e');
    }
  }

  Future<void> _toggleTheme() async {
    setState(() {
      _isDarkMode = !_isDarkMode;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('roomie_lounge_dark_mode', _isDarkMode);
    } catch (e) {
      debugPrint('Error saving theme in chat: $e');
    }
  }

  // Pitch Black Palette Matching Roomie Lounge
  Color get _bgColor =>
      _isDarkMode ? const Color(0xFF000000) : const Color(0xFFF8FAFC);

  Color get _surfaceColor =>
      _isDarkMode ? const Color(0xFF101010) : const Color(0xFFFFFFFF);

  Color get _surfaceVariant =>
      _isDarkMode ? const Color(0xFF181818) : const Color(0xFFF1F5F9);

  Color get _borderColor =>
      _isDarkMode ? const Color(0xFF262626) : const Color(0xFFE2E8F0);

  Color get _textPrimary =>
      _isDarkMode ? const Color(0xFFFFFFFF) : const Color(0xFF0F172A);

  Color get _textSecondary =>
      _isDarkMode ? const Color(0xFF9E9E9E) : const Color(0xFF64748B);

  Color get _accentColor =>
      _isDarkMode ? const Color(0xFF6366F1) : const Color(0xFF4F46E5);

  Color get _shadowDark => _isDarkMode
      ? Colors.black.withValues(alpha: 0.5)
      : const Color(0xFFD1D5DB).withValues(alpha: 0.35);

  void _playMessageChime() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/message_tone.wav'));
    } catch (e) {
      debugPrint('Error playing message tone: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (NotificationService().activeDirectChatId == widget.chatId) {
      NotificationService().activeDirectChatId = null;
    }
    _securityChannel.invokeMethod('disableSecureMode').catchError((_) {});
    _chatThreadSub?.cancel();
    _audioPlayer.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    if (_chatThread?.isAnyBlocked == true ||
        _chatThread?.isHiddenFor(widget.currentUid) == true) {
      return;
    }
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final replying = _replyingTo;
    _messageController.clear();
    setState(() {
      _isSending = true;
      _replyingTo = null;
    });

    try {
      final replyDisplay = replying != null
          ? (replying.text.isNotEmpty
              ? replying.text
              : (replying.isVideo ? '🎥 Video' : '📷 Photo'))
          : null;

      await _communityService.sendDirectMessage(
        chatId: widget.chatId,
        senderUid: widget.currentUid,
        text: text,
        recipientUid: widget.otherUid,
        senderName: widget.currentUserName ??
            FirebaseAuth.instance.currentUser?.displayName ??
            'Roomie',
        senderGender: widget.currentUserGender ?? 'unspecified',
        senderAvatar: widget.currentUserAvatar ??
            FirebaseAuth.instance.currentUser?.photoURL,
        replyToId: replying?.id,
        replyToText: replyDisplay,
        replyToSender: replying != null
            ? (replying.senderUid == widget.currentUid
                ? 'You'
                : widget.otherUserName)
            : null,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send message: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  // ==========================================
  // SWIPE-TO-REPLY & MESSAGE OPTIONS HELPERS
  // ==========================================
  void _startReply(DirectMessage msg) {
    HapticFeedback.lightImpact();
    setState(() {
      _replyingTo = msg;
    });
  }

  void _cancelReply() {
    setState(() {
      _replyingTo = null;
    });
  }

  Future<void> _loadDeletedMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(
              'deleted_direct_${widget.chatId}_${widget.currentUid}') ??
          [];
      if (mounted) {
        setState(() {
          _deletedForMeMessageIds = list.toSet();
        });
      }
    } catch (e) {
      debugPrint('Error loading deleted direct messages: $e');
    }
  }

  Future<void> _deleteMessagesForMe(Iterable<String> messageIds) async {
    setState(() {
      _deletedForMeMessageIds.addAll(messageIds);
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'deleted_direct_${widget.chatId}_${widget.currentUid}',
        _deletedForMeMessageIds.toList(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '🗑️ Deleted ${messageIds.length == 1 ? "message" : "${messageIds.length} messages"} for you'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting direct messages for me: $e');
    }
  }

  void _toggleMessageSelection(DirectMessage msg) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedMessageIds.contains(msg.id)) {
        _selectedMessageIds.remove(msg.id);
      } else {
        _selectedMessageIds.add(msg.id);
      }
    });
  }

  void _clearSelection() {
    if (_selectedMessageIds.isEmpty) return;
    setState(() => _selectedMessageIds.clear());
  }

  bool get _areAllSelected =>
      _latestMessages.isNotEmpty &&
      _latestMessages.every((m) => _selectedMessageIds.contains(m.id));

  void _selectAllMessages() {
    if (_latestMessages.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_areAllSelected) {
        _selectedMessageIds.clear();
      } else {
        _selectedMessageIds
          ..clear()
          ..addAll(_latestMessages.map((m) => m.id));
      }
    });
  }

  List<DirectMessage> get _selectedMessages =>
      _latestMessages.where((m) => _selectedMessageIds.contains(m.id)).toList();

  void _showAttachmentOptions() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: _borderColor, width: 1.2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _borderColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Share Media',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildAttachmentOption(
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery\nPhoto',
                  color: const Color(0xFF8B5CF6),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndPreviewMedia(
                        source: ImageSource.gallery, mediaType: 'image');
                  },
                ),
                _buildAttachmentOption(
                  icon: Icons.camera_alt_rounded,
                  label: 'Take\nPhoto',
                  color: const Color(0xFFEC4899),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndPreviewMedia(
                        source: ImageSource.camera, mediaType: 'image');
                  },
                ),
                _buildAttachmentOption(
                  icon: Icons.video_library_rounded,
                  label: 'Gallery\nVideo',
                  color: const Color(0xFF3B82F6),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndPreviewMedia(
                        source: ImageSource.gallery, mediaType: 'video');
                  },
                ),
                _buildAttachmentOption(
                  icon: Icons.videocam_rounded,
                  label: 'Record\nVideo',
                  color: const Color(0xFF10B981),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndPreviewMedia(
                        source: ImageSource.camera, mediaType: 'video');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentOption({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndPreviewMedia({
    required ImageSource source,
    required String mediaType,
  }) async {
    try {
      XFile? picked;
      if (mediaType == 'image') {
        picked = await _picker.pickImage(source: source, imageQuality: 85);
      } else {
        picked = await _picker.pickVideo(
          source: source,
          maxDuration: const Duration(minutes: 3),
        );
      }
      if (picked == null || !mounted) return;

      final file = File(picked.path);
      final caption = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => _MediaPreviewScreen(
            file: file,
            mediaType: mediaType,
            recipientName: widget.otherUserName,
            accentColor: _accentColor,
          ),
        ),
      );

      if (caption == null || !mounted) return;
      await _uploadAndSendMedia(
        file: file,
        mediaType: mediaType,
        caption: caption,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick media: $e')),
        );
      }
    }
  }

  Future<void> _uploadAndSendMedia({
    required File file,
    required String mediaType,
    required String caption,
  }) async {
    final replying = _replyingTo;
    final replyDisplay = replying != null
        ? (replying.text.isNotEmpty
            ? replying.text
            : (replying.isVideo ? '🎥 Video' : '📷 Photo'))
        : null;
    final replySender = replying != null
        ? (replying.senderUid == widget.currentUid
            ? 'You'
            : widget.otherUserName)
        : null;

    final pending = _PendingMediaUpload(
      tempId: 'pending_${DateTime.now().microsecondsSinceEpoch}',
      file: file,
      mediaType: mediaType,
      caption: caption,
      replyToText: replyDisplay,
      replyToSender: replySender,
    );

    setState(() {
      _replyingTo = null;
      _pendingUploads.insert(0, pending);
    });

    try {
      final downloadUrl = await _communityService.uploadDirectChatMedia(
        chatId: widget.chatId,
        file: file,
        mediaType: mediaType,
        onProgress: (progress) {
          if (mounted) {
            setState(() => pending.progress = progress);
          }
        },
      );

      final user = FirebaseAuth.instance.currentUser;
      final senderName = widget.currentUserName ?? user?.displayName ?? 'Roomie';

      await _communityService.sendDirectMessage(
        chatId: widget.chatId,
        senderUid: widget.currentUid,
        text: caption,
        recipientUid: widget.otherUid,
        senderName: senderName,
        senderGender: widget.currentUserGender,
        senderAvatar: widget.currentUserAvatar,
        replyToId: replying?.id,
        replyToText: replyDisplay,
        replyToSender: replySender,
        mediaUrl: downloadUrl,
        mediaType: mediaType,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send media: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pendingUploads.removeWhere((p) => p.tempId == pending.tempId);
        });
      }
    }
  }

  Widget _buildPendingMediaBubble(_PendingMediaUpload pending) {
    final hasReply =
        pending.replyToText != null && pending.replyToText!.isNotEmpty;
    final isPureMedia = pending.caption.isEmpty && !hasReply;

    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isPureMedia ? Colors.transparent : _accentColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(4),
          ),
          boxShadow: isPureMedia
              ? null
              : [
                  BoxShadow(
                    color: _accentColor.withValues(alpha: 0.25),
                    offset: const Offset(1, 2),
                    blurRadius: 4,
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasReply)
              Container(
                margin: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(8),
                  border: const Border(
                    left: BorderSide(color: Colors.white, width: 3.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pending.replyToSender ?? 'Roomie',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pending.replyToText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            Stack(
              children: [
                if (pending.mediaType == 'image')
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 250,
                      maxHeight: 290,
                      minWidth: 160,
                      minHeight: 140,
                    ),
                    child: Image.file(
                      pending.file,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  Container(
                    width: 235,
                    height: 190,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF1E1B4B), Color(0xFF0F172A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.movie_creation_outlined,
                          size: 64,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                        const Positioned(
                          bottom: 8,
                          left: 8,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.videocam_rounded,
                                  color: Colors.white70, size: 14),
                              SizedBox(width: 4),
                              Text(
                                'Video',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                // Small WhatsApp-style circular loader on bottom-right corner
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    width: 24,
                    height: 24,
                    padding: const EdgeInsets.all(4.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: CircularProgressIndicator(
                      value: pending.progress > 0.02 && pending.progress < 1.0
                          ? pending.progress
                          : null,
                      strokeWidth: 2.2,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
              ],
            ),
            if (pending.caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Text(
                  pending.caption,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.3,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openMediaViewer(DirectMessage msg) {
    if (!msg.hasMedia) return;
    final senderName =
        msg.senderUid == widget.currentUid ? 'You' : widget.otherUserName;
    final canDeleteForEveryone = msg.senderUid == widget.currentUid;

    if (msg.isVideo) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _WhatsAppVideoPlayerScreen(
            message: msg,
            senderName: senderName,
            canDeleteForEveryone: canDeleteForEveryone,
            onDeleteForMe: () => _deleteMessagesForMe([msg.id]),
            onDeleteForEveryone: canDeleteForEveryone
                ? () => _communityService.deleteDirectMessageForEveryone(
                      chatId: widget.chatId,
                      messageId: msg.id,
                    )
                : null,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _WhatsAppImageViewerScreen(
            message: msg,
            senderName: senderName,
            canDeleteForEveryone: canDeleteForEveryone,
            onDeleteForMe: () => _deleteMessagesForMe([msg.id]),
            onDeleteForEveryone: canDeleteForEveryone
                ? () => _communityService.deleteDirectMessageForEveryone(
                      chatId: widget.chatId,
                      messageId: msg.id,
                    )
                : null,
          ),
        ),
      );
    }
  }

  void _copySelectedMessages() {
    final selected = _selectedMessages;
    if (selected.isEmpty) return;
    final text = selected.reversed.map((m) => m.text).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    _clearSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            '📋 Copied ${selected.length == 1 ? "message" : "${selected.length} messages"} to clipboard'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showWhatsAppDeleteDialog() {
    final selected = _selectedMessages;
    if (selected.isEmpty) return;
    final canDeleteForEveryone =
        selected.every((m) => m.senderUid == widget.currentUid);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: _surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _borderColor),
        ),
        title: Text(
          'Delete ${selected.length == 1 ? "message" : "${selected.length} messages"}?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: _textPrimary,
          ),
        ),
        content: Text(
          canDeleteForEveryone
              ? 'Choose whether to remove from your device only or for everyone in this chat.'
              : 'Remove selected message(s) from your view.',
          style: TextStyle(fontSize: 13.5, color: _textSecondary),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: TextStyle(color: _textSecondary)),
          ),
          TextButton(
            onPressed: () {
              final ids = selected.map((m) => m.id).toList();
              Navigator.pop(dialogCtx);
              _clearSelection();
              _deleteMessagesForMe(ids);
            },
            child: Text(
              'Delete for me',
              style: TextStyle(
                color: Colors.orangeAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (canDeleteForEveryone)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                _clearSelection();
                for (final msg in selected) {
                  await _communityService.deleteDirectMessageForEveryone(
                    chatId: widget.chatId,
                    messageId: msg.id,
                  );
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '🗑️ Deleted ${selected.length == 1 ? "message" : "${selected.length} messages"} for everyone'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text(
                'Delete for everyone',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  String _getGenderBadge(String gender) {
    switch (gender.toLowerCase()) {
      case 'male':
        return '♂️';
      case 'female':
        return '♀️';
      default:
        return '👤';
    }
  }

  Widget _buildSafetyBullet(String label, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: _accentColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: TextStyle(
                fontSize: 11.2,
                height: 1.38,
                color: _isDarkMode ? Colors.white70 : const Color(0xFF5E667A),
              ),
              children: [
                TextSpan(
                  text: '$label ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _isDarkMode
                        ? Colors.white
                        : const Color(0xFF1A1F36),
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar({
    required String? avatarUrl,
    required String displayName,
    required double radius,
  }) {
    final initial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'R';
    Widget fallback() => Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            color: _accentColor.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: TextStyle(
              color: _accentColor,
              fontWeight: FontWeight.bold,
              fontSize: radius * 0.85,
            ),
          ),
        );

    if (avatarUrl == null || avatarUrl.trim().isEmpty) return fallback();
    final url = avatarUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      final file = File(url);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback(),
          ),
        );
      }
      return fallback();
    }
    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectionMode) {
          _clearSelection();
        }
      },
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: _isSelectionMode
            ? AppBar(
                backgroundColor: _surfaceColor,
                elevation: 0.5,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: _textPrimary),
                  onPressed: _clearSelection,
                ),
                title: Text(
                  '${_selectedMessageIds.length}',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
                actions: [
                  if (_selectedMessageIds.length == 1)
                    IconButton(
                      tooltip: 'Reply',
                      icon: Icon(Icons.reply_rounded, color: _textPrimary),
                      onPressed: () {
                        final msg = _selectedMessages.first;
                        _clearSelection();
                        _startReply(msg);
                      },
                    ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: Icon(Icons.copy_rounded, color: _textPrimary),
                    onPressed: _copySelectedMessages,
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent),
                    onPressed: _showWhatsAppDeleteDialog,
                  ),
                  IconButton(
                    tooltip: _areAllSelected ? 'Deselect all' : 'Select all',
                    icon: Icon(
                      Icons.select_all_rounded,
                      color: _areAllSelected ? _accentColor : _textPrimary,
                    ),
                    onPressed: _selectAllMessages,
                  ),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(height: 1, color: _borderColor),
                ),
              )
            : AppBar(
                backgroundColor: _surfaceColor,
                elevation: 0,
                titleSpacing: 0,
                iconTheme: IconThemeData(color: _textPrimary),
                title: Row(
                  children: [
                    _buildAvatar(
                      avatarUrl: widget.otherUserAvatar,
                      displayName: widget.otherUserName,
                      radius: 19,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.otherUserName,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: _textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _getGenderBadge(widget.otherUserGender),
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                          ),
                          const Text(
                            '🔒 Anonymous & Encrypted',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.green,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: _isDarkMode
                        ? 'Switch to Light Mode'
                        : 'Switch to Dark Mode',
                    icon: Icon(
                      _isDarkMode
                          ? Icons.wb_sunny_rounded
                          : Icons.nightlight_round,
                      color:
                          _isDarkMode ? Colors.amberAccent : Colors.indigo[400],
                    ),
                    onPressed: _toggleTheme,
                  ),
                  const SizedBox(width: 4),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(height: 1, color: _borderColor),
                ),
              ),
        body: Column(
          children: [
            if (widget.marketItem != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isDarkMode
                      ? const Color(0xFF1A1D2B)
                      : const Color(0xFFF3F5FD),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _accentColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: widget.marketItem!.imageUrl != null
                          ? Image.network(
                              widget.marketItem!.imageUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 48,
                                height: 48,
                                color: _accentColor.withValues(alpha: 0.12),
                                child: Icon(
                                  Icons.shopping_bag_rounded,
                                  color: _accentColor,
                                ),
                              ),
                            )
                          : Container(
                              width: 48,
                              height: 48,
                              color: _accentColor.withValues(alpha: 0.12),
                              child: Icon(
                                Icons.shopping_bag_rounded,
                                color: _accentColor,
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.marketItem!.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: _isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '₹${widget.marketItem!.price.toStringAsFixed(0)} • ${widget.marketItem!.condition} • ${widget.marketItem!.city}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: _isDarkMode
                                  ? Colors.white70
                                  : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Market',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_showMarketSafetyNotice &&
                (widget.marketItem != null || widget.chatId.startsWith('mkt_')))
              Container(
                margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                decoration: BoxDecoration(
                  color: _isDarkMode
                      ? const Color(0xFF1A1D2B)
                      : const Color(0xFFF8FAFF),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _isDarkMode
                        ? _borderColor
                        : _accentColor.withValues(alpha: 0.22),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _isDarkMode
                          ? Colors.black.withValues(alpha: 0.25)
                          : const Color(0xFFD0D8EC).withValues(alpha: 0.45),
                      offset: const Offset(0, 4),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: _accentColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.gpp_maybe_outlined,
                            size: 16,
                            color: _accentColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Marketplace Safety Notice',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _isDarkMode
                                  ? Colors.white
                                  : const Color(0xFF1A1F36),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () =>
                              setState(() => _showMarketSafetyNotice = false),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _isDarkMode
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(0xFFEEF2FA),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: _isDarkMode
                                      ? Colors.white70
                                      : const Color(0xFF5E667A),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'Dismiss',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _isDarkMode
                                        ? Colors.white70
                                        : const Color(0xFF5E667A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildSafetyBullet(
                      'No Liability:',
                      'One Room (Urban Blend) does not take responsibility for transactions, item condition, or fraud.',
                    ),
                    const SizedBox(height: 4),
                    _buildSafetyBullet(
                      'Meet Safely:',
                      'Always meet in a public place—never in private, at night, or where you feel uncomfortable.',
                    ),
                    const SizedBox(height: 4),
                    _buildSafetyBullet(
                      'Inspect First:',
                      'Never send money in advance before checking item quality and quantity.',
                    ),
                  ],
                ),
              ),
            // Compact Security Disclaimer (hidden on Marketplace product chat)
            if (widget.marketItem == null && !widget.chatId.startsWith('mkt_'))
              Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: _isDarkMode
                    ? const Color(0xFF101010)
                    : _accentColor.withValues(alpha: 0.07),
                border: Border(
                  bottom: BorderSide(
                    color: _isDarkMode
                        ? _borderColor
                        : _accentColor.withValues(alpha: 0.15),
                    width: 0.6,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 12,
                    color: _isDarkMode ? Colors.white60 : _accentColor,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Personal details (phone & email) are protected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: _isDarkMode ? Colors.white60 : _accentColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Message Stream
          Expanded(
            child: StreamBuilder<List<DirectMessage>>(
              stream: _communityService.streamDirectMessages(widget.chatId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allMessages = snapshot.data ?? [];
                final messages = allMessages
                    .where((m) => !_deletedForMeMessageIds.contains(m.id))
                    .toList();
                _latestMessages = messages;

                // Mark unread incoming messages as read (blue ticks)
                final unreadIds = allMessages
                    .where((m) =>
                        m.senderUid != widget.currentUid &&
                        !m.isRead &&
                        !_markedReadIds.contains(m.id))
                    .map((m) => m.id)
                    .toList();
                if (unreadIds.isNotEmpty) {
                  _markedReadIds.addAll(unreadIds);
                  Future.microtask(() => _communityService.markDirectMessagesAsRead(
                        chatId: widget.chatId,
                        messageIds: unreadIds,
                      ));
                }
                if (messages.isNotEmpty) {
                  final latestMsg = messages.first;
                  if (_lastTopMessageId != null &&
                      _lastTopMessageId != latestMsg.id &&
                      latestMsg.senderUid != widget.currentUid) {
                    _playMessageChime();
                  }
                  _lastTopMessageId = latestMsg.id;
                }

                if (messages.isEmpty && _pendingUploads.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.waving_hand_rounded,
                              size: 48, color: Colors.amber[700]),
                          const SizedBox(height: 12),
                          Text(
                            'Say hi to ${widget.otherUserName}!',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'You are now connected. Start chatting safely.',
                            style: TextStyle(
                              fontSize: 13,
                              color: _textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  itemCount: _pendingUploads.length + messages.length,
                  itemBuilder: (context, index) {
                    if (index < _pendingUploads.length) {
                      return _buildPendingMediaBubble(_pendingUploads[index]);
                    }
                    final msg = messages[index - _pendingUploads.length];
                    final isMe = msg.senderUid == widget.currentUid;

                    final hasReply =
                        msg.replyToText != null && msg.replyToText!.isNotEmpty;
                    final isPureMedia =
                        msg.hasMedia && msg.text.isEmpty && !hasReply;

                    final bubbleWidget = Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: msg.hasMedia
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                        clipBehavior: Clip.antiAlias,
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.75,
                        ),
                        decoration: BoxDecoration(
                          color: isPureMedia
                              ? Colors.transparent
                              : (isMe ? _accentColor : _surfaceVariant),
                          border: (isMe || msg.hasMedia)
                              ? null
                              : Border.all(color: _borderColor, width: 1.1),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: isMe
                                ? const Radius.circular(18)
                                : const Radius.circular(4),
                            bottomRight: isMe
                                ? const Radius.circular(4)
                                : const Radius.circular(18),
                          ),
                          boxShadow: isPureMedia
                              ? null
                              : [
                                  BoxShadow(
                                    color: isMe
                                        ? _accentColor.withValues(alpha: 0.25)
                                        : _shadowDark,
                                    offset: const Offset(1, 2),
                                    blurRadius: 4,
                                  ),
                                ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Quoted Reply Preview
                            if (hasReply)
                              Container(
                                margin: msg.hasMedia
                                    ? const EdgeInsets.fromLTRB(8, 8, 8, 6)
                                    : const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? Colors.black.withValues(alpha: 0.22)
                                      : (_isDarkMode
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border(
                                    left: BorderSide(
                                      color: isMe ? Colors.white : _accentColor,
                                      width: 3.5,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      msg.replyToSender ?? 'Roomie',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color:
                                            isMe ? Colors.white : _accentColor,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      msg.replyToText!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isMe
                                            ? Colors.white
                                                .withValues(alpha: 0.85)
                                            : _textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            // Media Attachment (Borderless Edge-to-Edge Image / Video)
                            if (msg.isImage)
                              GestureDetector(
                                onTap: _isSelectionMode
                                    ? () => _toggleMessageSelection(msg)
                                    : () => _openMediaViewer(msg),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 250,
                                    maxHeight: 290,
                                    minWidth: 160,
                                    minHeight: 140,
                                  ),
                                  child: Image.network(
                                    msg.mediaUrl!,
                                    fit: BoxFit.cover,
                                      loadingBuilder: (context, child, progress) {
                                        if (progress == null) return child;
                                        return Container(
                                          width: 210,
                                          height: 180,
                                          color: Colors.black12,
                                          child: const Center(
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          ),
                                        );
                                      },
                                      errorBuilder: (_, __, ___) => Container(
                                        width: 210,
                                        height: 140,
                                        color: Colors.black26,
                                        child: const Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.broken_image_rounded,
                                                color: Colors.white70,
                                                size: 32),
                                            SizedBox(height: 4),
                                            Text('Image unavailable',
                                                style: TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 11)),
                                          ],
                                        ),
                                      ),
                                  ),
                                ),
                              )
                            else if (msg.isVideo)
                              GestureDetector(
                                onTap: _isSelectionMode
                                    ? () => _toggleMessageSelection(msg)
                                    : () => _openMediaViewer(msg),
                                child: Container(
                                  width: 235,
                                  height: 190,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0xFF1E1B4B),
                                        Color(0xFF0F172A),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Icon(
                                        Icons.movie_creation_outlined,
                                        size: 64,
                                        color: Colors.white
                                            .withValues(alpha: 0.12),
                                      ),
                                      Container(
                                        width: 54,
                                        height: 54,
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.6),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.8),
                                            width: 1.5,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.play_arrow_rounded,
                                          color: Colors.white,
                                          size: 34,
                                        ),
                                      ),
                                      Positioned(
                                        bottom: 8,
                                        left: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.55),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.videocam_rounded,
                                                  color: Colors.white,
                                                  size: 13),
                                              SizedBox(width: 4),
                                              Text(
                                                'Video',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (msg.text.isNotEmpty)
                              Padding(
                                padding: msg.hasMedia
                                    ? const EdgeInsets.fromLTRB(12, 8, 12, 2)
                                    : EdgeInsets.zero,
                                child: Text(
                                  msg.text,
                                  style: TextStyle(
                                    color: isMe ? Colors.white : _textPrimary,
                                    fontSize: 15,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            if (!isPureMedia)
                              Padding(
                                padding: msg.hasMedia
                                    ? const EdgeInsets.fromLTRB(12, 2, 10, 6)
                                    : const EdgeInsets.only(top: 3),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      DateFormat('hh:mm a')
                                          .format(msg.timestamp),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isMe
                                            ? Colors.white70
                                            : _textSecondary,
                                      ),
                                    ),
                                    if (isMe) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        msg.isPending
                                            ? Icons.access_time_rounded
                                            : (msg.isRead || msg.isDelivered)
                                                ? Icons.done_all_rounded
                                                : Icons.done_rounded,
                                        size: 14.5,
                                        color: msg.isRead
                                            ? const Color(0xFF38BDF8)
                                            : Colors.white70,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            if (isPureMedia)
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  margin: const EdgeInsets.only(top: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        DateFormat('hh:mm a')
                                            .format(msg.timestamp),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.white,
                                        ),
                                      ),
                                      if (isMe) ...[
                                        const SizedBox(width: 4),
                                        Icon(
                                          msg.isPending
                                              ? Icons.access_time_rounded
                                              : (msg.isRead || msg.isDelivered)
                                                  ? Icons.done_all_rounded
                                                  : Icons.done_rounded,
                                          size: 14,
                                          color: msg.isRead
                                              ? const Color(0xFF38BDF8)
                                              : Colors.white,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );

                    // Wrap with Swipe-to-Reply (WhatsApp style) and Selection Mode
                    final isSelected = _selectedMessageIds.contains(msg.id);
                    return Dismissible(
                      key: ValueKey('swipe_direct_${msg.id}'),
                      direction: _isSelectionMode
                          ? DismissDirection.none
                          : DismissDirection.startToEnd,
                      confirmDismiss: (direction) async {
                        _startReply(msg);
                        return false; // Does not remove item from list!
                      },
                      background: Container(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: 16),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _accentColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.reply_rounded,
                              color: _accentColor, size: 20),
                        ),
                      ),
                      child: GestureDetector(
                        onLongPress: () => _toggleMessageSelection(msg),
                        onTap: _isSelectionMode
                            ? () => _toggleMessageSelection(msg)
                            : null,
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _accentColor.withValues(alpha: 0.16)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: bubbleWidget,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // WhatsApp-style Reply Preview Bar
          if (_replyingTo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: _surfaceColor,
                border: Border(
                  top: BorderSide(color: _borderColor, width: 1),
                  left: BorderSide(color: _accentColor, width: 4),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, color: _accentColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Replying to ${_replyingTo!.senderUid == widget.currentUid ? "You" : widget.otherUserName}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _accentColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _replyingTo!.text.isNotEmpty
                              ? _replyingTo!.text
                              : (_replyingTo!.isVideo ? '🎥 Video' : '📷 Photo'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: _textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded,
                        size: 18, color: _textSecondary),
                    onPressed: _cancelReply,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                  ),
                ],
              ),
            ),

          // Message Input Field (Hidden when blocked or unfriended)
          if (_chatThread?.isAnyBlocked == true)
            SafeArea(
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  border: Border(top: BorderSide(color: _borderColor, width: 1)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.block_rounded,
                        color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _chatThread!.isBlockedBy(widget.currentUid)
                            ? 'You blocked ${widget.otherUserName}. Unblock in Friends to message.'
                            : 'You cannot send messages to this user.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_chatThread?.isHiddenFor(widget.currentUid) == true)
            SafeArea(
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  border: Border(top: BorderSide(color: _borderColor, width: 1)),
                ),
                child: Text(
                  'You are no longer connected with ${widget.otherUserName}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
              ),
            )
          else
            SafeArea(
              child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              decoration: BoxDecoration(
                color: _surfaceColor,
                border: Border(top: BorderSide(color: _borderColor, width: 1)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: _surfaceVariant,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: _borderColor, width: 1.2),
                          ),
                          padding: const EdgeInsets.only(left: 14, right: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _messageController,
                                  style: TextStyle(
                                      color: _textPrimary, fontSize: 14.5),
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  decoration: InputDecoration(
                                    hintText: 'Type a message...',
                                    hintStyle: TextStyle(
                                      color:
                                          _textSecondary.withValues(alpha: 0.7),
                                      fontSize: 14,
                                    ),
                                    filled: false,
                                    fillColor: Colors.transparent,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    errorBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _sendMessage(),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Attach photo or video',
                                icon: Icon(Icons.attach_file_rounded,
                                    color: _textSecondary, size: 21),
                                onPressed: _showAttachmentOptions,
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(6),
                              ),
                              IconButton(
                                tooltip: 'Take photo',
                                icon: Icon(Icons.camera_alt_rounded,
                                    color: _textSecondary, size: 20),
                                onPressed: () => _pickAndPreviewMedia(
                                    source: ImageSource.camera,
                                    mediaType: 'image'),
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(6),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: _sendMessage,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _accentColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: _accentColor.withValues(alpha: 0.35),
                                offset: const Offset(1, 3),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Center(
                            child: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded,
                                    color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_rounded,
                          size: 11,
                          color: _textSecondary.withValues(alpha: 0.8)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Your messages are encrypted & private',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.2,
                            color: _textSecondary.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ============================================================================
// WHATSAPP-STYLE MEDIA PREVIEW & CAPTION SCREEN (BEFORE SENDING)
// ============================================================================
class _MediaPreviewScreen extends StatefulWidget {
  final File file;
  final String mediaType; // 'image' or 'video'
  final String recipientName;
  final Color accentColor;

  const _MediaPreviewScreen({
    required this.file,
    required this.mediaType,
    required this.recipientName,
    required this.accentColor,
  });

  @override
  State<_MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends State<_MediaPreviewScreen> {
  final _captionController = TextEditingController();
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _videoError = false;

  @override
  void initState() {
    super.initState();
    if (widget.mediaType == 'video') {
      _initVideoPreview();
    }
  }

  Future<void> _initVideoPreview() async {
    try {
      final controller = VideoPlayerController.file(widget.file);
      await controller.initialize();
      final chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: false,
        looping: false,
        aspectRatio: controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 16 / 9,
      );
      if (mounted) {
        setState(() {
          _videoController = controller;
          _chewieController = chewie;
        });
      } else {
        chewie.dispose();
        controller.dispose();
      }
    } catch (e) {
      if (mounted) setState(() => _videoError = true);
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Send to ${widget.recipientName}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: widget.mediaType == 'image'
                  ? InteractiveViewer(
                      child: Image.file(widget.file, fit: BoxFit.contain),
                    )
                  : _videoError
                      ? const Text(
                          'Unable to preview video',
                          style: TextStyle(color: Colors.white70),
                        )
                      : (_chewieController != null &&
                              _videoController != null &&
                              _videoController!.value.isInitialized)
                          ? AspectRatio(
                              aspectRatio: _videoController!.value.aspectRatio,
                              child: Chewie(controller: _chewieController!),
                            )
                          : const CircularProgressIndicator(color: Colors.white),
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              color: const Color(0xFF111827),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2937),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: _captionController,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 14.5),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Add a caption...',
                          hintStyle:
                              TextStyle(color: Colors.white54, fontSize: 14),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () =>
                        Navigator.pop(context, _captionController.text.trim()),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: widget.accentColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 21),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingMediaUpload {
  final String tempId;
  final File file;
  final String mediaType; // 'image' or 'video'
  final String caption;
  final String? replyToText;
  final String? replyToSender;
  double progress = 0.0;

  _PendingMediaUpload({
    required this.tempId,
    required this.file,
    required this.mediaType,
    required this.caption,
    this.replyToText,
    this.replyToSender,
  });
}

// ============================================================================
// MEDIA VIEWER HELPERS (DOWNLOAD, METADATA DETAILS, DELETE)
// ============================================================================
String _formatBytes(int bytes) {
  if (bytes <= 0) return 'Unknown';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

Future<void> _downloadMediaToDevice(
  BuildContext context,
  String url,
  String mediaType,
) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(
      content: Text('⬇️ Downloading media...'),
      duration: Duration(seconds: 2),
    ),
  );
  try {
    final client = HttpClient();
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
    }
    client.close();

    final ext = mediaType == 'video' ? 'mp4' : 'jpg';
    final fileName =
        'OneRoom_${DateTime.now().millisecondsSinceEpoch}.$ext';

    Directory? targetDir;
    if (Platform.isAndroid) {
      final downloads = Directory('/storage/emulated/0/Download');
      if (await downloads.exists()) {
        targetDir = downloads;
      }
    }
    targetDir ??= await getApplicationDocumentsDirectory();

    final file = File('${targetDir.path}/$fileName');
    await file.writeAsBytes(bytes);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('✅ Saved to ${file.path}'),
        duration: const Duration(seconds: 3),
      ),
    );
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('Failed to download: $e')),
    );
  }
}

Future<void> _showMediaDetailsSheet(
  BuildContext context, {
  required DirectMessage message,
  required String senderName,
  String? resolution,
  Duration? videoDuration,
}) async {
  FullMetadata? storageMeta;
  String? resolvedDims = resolution;
  int? byteSize;

  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF111827),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          // Fetch metadata once
          if (storageMeta == null && byteSize == null && message.hasMedia) {
            Future.microtask(() async {
              try {
                final ref =
                    FirebaseStorage.instance.refFromURL(message.mediaUrl!);
                final meta = await ref.getMetadata();
                if (resolvedDims == null && message.isImage) {
                  try {
                    final client = HttpClient();
                    final req =
                        await client.getUrl(Uri.parse(message.mediaUrl!));
                    final resp = await req.close();
                    final raw = <int>[];
                    await for (final chunk in resp) {
                      raw.addAll(chunk);
                    }
                    client.close();
                    final codec = await ui
                        .instantiateImageCodec(Uint8List.fromList(raw));
                    final frame = await codec.getNextFrame();
                    resolvedDims =
                        '${frame.image.width} × ${frame.image.height} px';
                    byteSize = raw.length;
                  } catch (_) {}
                }
                if (ctx.mounted) {
                  setSheetState(() {
                    storageMeta = meta;
                    byteSize ??= meta.size;
                  });
                }
              } catch (_) {
                if (ctx.mounted) {
                  setSheetState(() => byteSize = 0);
                }
              }
            });
          }

          final dateStr =
              DateFormat('dd MMM yyyy').format(message.timestamp);
          final timeStr = DateFormat('hh:mm:ss a').format(message.timestamp);
          final sizeStr = storageMeta?.size != null
              ? _formatBytes(storageMeta!.size!)
              : (byteSize != null && byteSize! > 0
                  ? _formatBytes(byteSize!)
                  : 'Loading...');
          final mimeStr = storageMeta?.contentType ??
              (message.isVideo ? 'video/mp4' : 'image/jpeg');
          final fileName = storageMeta?.name ??
              (message.isVideo ? 'chat_video.mp4' : 'chat_image.jpg');

          Widget detailRow(IconData icon, String label, String value) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: Colors.white60),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 96,
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(
                        message.isVideo
                            ? Icons.video_file_rounded
                            : Icons.image_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        message.isVideo ? 'Video Details' : 'Image Details',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 8),
                  detailRow(Icons.person_outline_rounded, 'Sent by', senderName),
                  detailRow(Icons.calendar_today_rounded, 'Date', dateStr),
                  detailRow(Icons.access_time_rounded, 'Time', timeStr),
                  detailRow(Icons.data_usage_rounded, 'File Size', sizeStr),
                  detailRow(Icons.description_outlined, 'Type', mimeStr),
                  detailRow(Icons.insert_drive_file_outlined, 'File Name',
                      fileName),
                  if (resolvedDims != null)
                    detailRow(Icons.aspect_ratio_rounded, 'Dimensions',
                        resolvedDims!),
                  if (videoDuration != null && videoDuration.inSeconds > 0)
                    detailRow(
                      Icons.timer_outlined,
                      'Duration',
                      '${videoDuration.inMinutes}:${(videoDuration.inSeconds % 60).toString().padLeft(2, '0')}',
                    ),
                  if (message.text.isNotEmpty)
                    detailRow(Icons.notes_rounded, 'Caption', message.text),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

Future<void> _confirmMediaDelete(
  BuildContext context, {
  required bool canDeleteForEveryone,
  required Future<void> Function() onDeleteForMe,
  Future<void> Function()? onDeleteForEveryone,
}) async {
  final nav = Navigator.of(context);
  await showDialog(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Delete media?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Text(
        canDeleteForEveryone
            ? 'Choose whether to remove from your view only or for everyone in this chat.'
            : 'Remove this media from your view.',
        style: const TextStyle(color: Colors.white70, fontSize: 13.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx),
          child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
        ),
        TextButton(
          onPressed: () async {
            Navigator.pop(dialogCtx);
            await onDeleteForMe();
            if (nav.canPop()) nav.pop();
          },
          child: const Text(
            'Delete for me',
            style: TextStyle(
                color: Colors.orangeAccent, fontWeight: FontWeight.bold),
          ),
        ),
        if (canDeleteForEveryone && onDeleteForEveryone != null)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await onDeleteForEveryone();
              if (nav.canPop()) nav.pop();
            },
            child: const Text(
              'Delete for everyone',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
      ],
    ),
  );
}

// ============================================================================
// WHATSAPP-STYLE FULL-SCREEN IMAGE VIEWER
// ============================================================================
class _WhatsAppImageViewerScreen extends StatelessWidget {
  final DirectMessage message;
  final String senderName;
  final bool canDeleteForEveryone;
  final Future<void> Function() onDeleteForMe;
  final Future<void> Function()? onDeleteForEveryone;

  const _WhatsAppImageViewerScreen({
    required this.message,
    required this.senderName,
    required this.canDeleteForEveryone,
    required this.onDeleteForMe,
    this.onDeleteForEveryone,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = message.mediaUrl ?? '';
    final caption = message.text;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          senderName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            color: const Color(0xFF1E293B),
            onSelected: (value) {
              if (value == 'download') {
                _downloadMediaToDevice(context, imageUrl, 'image');
              } else if (value == 'details') {
                _showMediaDetailsSheet(
                  context,
                  message: message,
                  senderName: senderName,
                );
              } else if (value == 'delete') {
                _confirmMediaDelete(
                  context,
                  canDeleteForEveryone: canDeleteForEveryone,
                  onDeleteForMe: onDeleteForMe,
                  onDeleteForEveryone: onDeleteForEveryone,
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'download',
                child: Row(
                  children: [
                    Icon(Icons.download_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 10),
                    Text('Download', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'details',
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        color: Colors.white, size: 19),
                    SizedBox(width: 10),
                    Text('Details', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent, size: 19),
                    SizedBox(width: 10),
                    Text('Delete', style: TextStyle(color: Colors.redAccent)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const CircularProgressIndicator(color: Colors.white);
                },
                errorBuilder: (_, __, ___) => const Text(
                  'Failed to load image',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ),
          if (caption.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  color: Colors.black.withValues(alpha: 0.65),
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// WHATSAPP-STYLE FULL-SCREEN VIDEO PLAYER (CHEWIE)
// ============================================================================
class _WhatsAppVideoPlayerScreen extends StatefulWidget {
  final DirectMessage message;
  final String senderName;
  final bool canDeleteForEveryone;
  final Future<void> Function() onDeleteForMe;
  final Future<void> Function()? onDeleteForEveryone;

  const _WhatsAppVideoPlayerScreen({
    required this.message,
    required this.senderName,
    required this.canDeleteForEveryone,
    required this.onDeleteForMe,
    this.onDeleteForEveryone,
  });

  @override
  State<_WhatsAppVideoPlayerScreen> createState() =>
      _WhatsAppVideoPlayerScreenState();
}

class _WhatsAppVideoPlayerScreenState
    extends State<_WhatsAppVideoPlayerScreen> {
  late VideoPlayerController _videoController;
  ChewieController? _chewieController;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      _videoController = VideoPlayerController.networkUrl(
          Uri.parse(widget.message.mediaUrl ?? ''));
      await _videoController.initialize();
      _chewieController = ChewieController(
        videoPlayerController: _videoController,
        autoPlay: true,
        looping: false,
        aspectRatio: _videoController.value.aspectRatio > 0
            ? _videoController.value.aspectRatio
            : 16 / 9,
        allowFullScreen: true,
        allowMuting: true,
        showControls: true,
      );
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error initializing chat video player: $e');
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final videoUrl = widget.message.mediaUrl ?? '';
    final caption = widget.message.text;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.senderName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            color: const Color(0xFF1E293B),
            onSelected: (value) {
              if (value == 'download') {
                _downloadMediaToDevice(context, videoUrl, 'video');
              } else if (value == 'details') {
                final size = _videoController.value.isInitialized
                    ? _videoController.value.size
                    : null;
                final dims = size != null && size.width > 0
                    ? '${size.width.toInt()} × ${size.height.toInt()} px'
                    : null;
                _showMediaDetailsSheet(
                  context,
                  message: widget.message,
                  senderName: widget.senderName,
                  resolution: dims,
                  videoDuration: _videoController.value.isInitialized
                      ? _videoController.value.duration
                      : null,
                );
              } else if (value == 'delete') {
                _confirmMediaDelete(
                  context,
                  canDeleteForEveryone: widget.canDeleteForEveryone,
                  onDeleteForMe: widget.onDeleteForMe,
                  onDeleteForEveryone: widget.onDeleteForEveryone,
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'download',
                child: Row(
                  children: [
                    Icon(Icons.download_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 10),
                    Text('Download', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'details',
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        color: Colors.white, size: 19),
                    SizedBox(width: 10),
                    Text('Details', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent, size: 19),
                    SizedBox(width: 10),
                    Text('Delete', style: TextStyle(color: Colors.redAccent)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _hasError
                  ? const Text(
                      'Could not play video',
                      style: TextStyle(color: Colors.white70),
                    )
                  : (_chewieController != null &&
                          _videoController.value.isInitialized)
                      ? Chewie(controller: _chewieController!)
                      : const CircularProgressIndicator(color: Colors.white),
            ),
          ),
          if (caption.isNotEmpty)
            SafeArea(
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                color: Colors.black87,
                child: Text(
                  caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 14.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

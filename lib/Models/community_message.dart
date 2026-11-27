// lib/models/community_message.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class CommunityMessage {
  final String id;
  final String senderUid;
  final String senderName;
  final String senderGender;
  final String? senderAvatar;
  final String text;
  final DateTime timestamp;
  final List<String> likes;
  final String? replyToId;
  final String? replyToText;
  final String? replyToSender;
  final bool isDeleted;
  final String? deletedByUid;
  final String? deletedByRole;
  final String senderRole; // 'creator', 'admin', 'moderator', 'user'
  final bool isGhost;

  CommunityMessage({
    required this.id,
    required this.senderUid,
    required this.senderName,
    required this.senderGender,
    this.senderAvatar,
    required this.text,
    required this.timestamp,
    this.likes = const [],
    this.replyToId,
    this.replyToText,
    this.replyToSender,
    this.isDeleted = false,
    this.deletedByUid,
    this.deletedByRole,
    this.senderRole = 'user',
    this.isGhost = false,
  });

  factory CommunityMessage.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return CommunityMessage(
      id: doc.id,
      senderUid: (data['senderUid'] ?? '').toString(),
      senderName: (data['senderName'] ?? 'Roomie').toString(),
      senderGender: (data['senderGender'] ?? 'unspecified').toString(),
      senderAvatar: data['senderAvatar'] as String?,
      text: (data['text'] ?? '').toString(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      likes: List<String>.from(data['likes'] ?? const []),
      replyToId: data['replyToId'] as String?,
      replyToText: data['replyToText'] as String?,
      replyToSender: data['replyToSender'] as String?,
      isDeleted: data['isDeleted'] ?? false,
      deletedByUid: data['deletedByUid'] as String?,
      deletedByRole: data['deletedByRole'] as String?,
      senderRole: (data['senderRole'] ?? 'user').toString(),
      isGhost: data['isGhost'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'senderUid': senderUid,
      'senderName': senderName,
      'senderGender': senderGender,
      if (senderAvatar != null) 'senderAvatar': senderAvatar,
      'text': text,
      'timestamp': Timestamp.fromDate(timestamp),
      'likes': likes,
      if (replyToId != null) 'replyToId': replyToId,
      if (replyToText != null) 'replyToText': replyToText,
      if (replyToSender != null) 'replyToSender': replyToSender,
      'isDeleted': isDeleted,
      if (deletedByUid != null) 'deletedByUid': deletedByUid,
      if (deletedByRole != null) 'deletedByRole': deletedByRole,
      'senderRole': senderRole,
      if (isGhost) 'isGhost': true,
    };
  }
}

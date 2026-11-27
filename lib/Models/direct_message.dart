// lib/models/direct_message.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class DirectMessage {
  final String id;
  final String senderUid;
  final String text;
  final DateTime timestamp;
  final bool isDelivered;
  final bool isRead;
  final bool isPending;
  final String? replyToId;
  final String? replyToText;
  final String? replyToSender;
  final String? mediaUrl;
  final String? mediaType; // 'image' or 'video'

  DirectMessage({
    required this.id,
    required this.senderUid,
    required this.text,
    required this.timestamp,
    this.isDelivered = false,
    this.isRead = false,
    this.isPending = false,
    this.replyToId,
    this.replyToText,
    this.replyToSender,
    this.mediaUrl,
    this.mediaType,
  });

  bool get hasMedia => mediaUrl != null && mediaUrl!.isNotEmpty;
  bool get isImage => hasMedia && mediaType == 'image';
  bool get isVideo => hasMedia && mediaType == 'video';

  factory DirectMessage.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return DirectMessage(
      id: doc.id,
      senderUid: (data['senderUid'] ?? '').toString(),
      text: (data['text'] ?? '').toString(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isDelivered: data['isDelivered'] ?? false,
      isRead: data['isRead'] ?? false,
      isPending: doc.metadata.hasPendingWrites,
      replyToId: data['replyToId'] as String?,
      replyToText: data['replyToText'] as String?,
      replyToSender: data['replyToSender'] as String?,
      mediaUrl: data['mediaUrl'] as String?,
      mediaType: data['mediaType'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'senderUid': senderUid,
      'text': text,
      'timestamp': Timestamp.fromDate(timestamp),
      'isDelivered': isDelivered,
      'isRead': isRead,
      if (replyToId != null) 'replyToId': replyToId,
      if (replyToText != null) 'replyToText': replyToText,
      if (replyToSender != null) 'replyToSender': replyToSender,
      if (mediaUrl != null) 'mediaUrl': mediaUrl,
      if (mediaType != null) 'mediaType': mediaType,
    };
  }
}

// lib/models/friend_request.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class FriendRequest {
  final String id;
  final String fromUid;
  final String fromName;
  final String fromGender;
  final String? fromAvatar;
  final String toUid;
  final String toName;
  final String status; // 'pending', 'accepted', 'declined'
  final DateTime timestamp;

  FriendRequest({
    required this.id,
    required this.fromUid,
    required this.fromName,
    required this.fromGender,
    this.fromAvatar,
    required this.toUid,
    required this.toName,
    this.status = 'pending',
    required this.timestamp,
  });

  factory FriendRequest.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return FriendRequest(
      id: doc.id,
      fromUid: (data['fromUid'] ?? '').toString(),
      fromName: (data['fromName'] ?? 'Roomie').toString(),
      fromGender: (data['fromGender'] ?? 'unspecified').toString(),
      fromAvatar: data['fromAvatar'] as String?,
      toUid: (data['toUid'] ?? '').toString(),
      toName: (data['toName'] ?? 'Roomie').toString(),
      status: (data['status'] ?? 'pending').toString(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'fromUid': fromUid,
      'fromName': fromName,
      'fromGender': fromGender,
      'fromAvatar': fromAvatar,
      'toUid': toUid,
      'toName': toName,
      'status': status,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }
}

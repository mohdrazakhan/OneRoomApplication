// lib/models/direct_chat_thread.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class DirectChatThread {
  final String id;
  final List<String> memberUids;
  final Map<String, String> memberNames;
  final Map<String, String> memberGenders;
  final Map<String, String?> memberAvatars;
  final String lastMessage;
  final DateTime lastMessageTime;
  final String lastSenderUid;
  final List<String> blockedByUids;
  final List<String> hiddenForUids;

  DirectChatThread({
    required this.id,
    required this.memberUids,
    required this.memberNames,
    required this.memberGenders,
    required this.memberAvatars,
    required this.lastMessage,
    required this.lastMessageTime,
    required this.lastSenderUid,
    this.blockedByUids = const [],
    this.hiddenForUids = const [],
  });

  bool isBlockedBy(String uid) => blockedByUids.contains(uid);
  bool get isAnyBlocked => blockedByUids.isNotEmpty;
  bool isHiddenFor(String uid) => hiddenForUids.contains(uid);

  factory DirectChatThread.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return DirectChatThread(
      id: doc.id,
      memberUids: List<String>.from(data['memberUids'] ?? const []),
      memberNames: Map<String, String>.from(data['memberNames'] ?? const {}),
      memberGenders:
          Map<String, String>.from(data['memberGenders'] ?? const {}),
      memberAvatars:
          Map<String, String?>.from(data['memberAvatars'] ?? const {}),
      lastMessage: (data['lastMessage'] ?? '').toString(),
      lastMessageTime:
          (data['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastSenderUid: (data['lastSenderUid'] ?? '').toString(),
      blockedByUids: List<String>.from(data['blockedByUids'] ?? const []),
      hiddenForUids: List<String>.from(data['hiddenForUids'] ?? const []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'memberUids': memberUids,
      'memberNames': memberNames,
      'memberGenders': memberGenders,
      'memberAvatars': memberAvatars,
      'lastMessage': lastMessage,
      'lastMessageTime': Timestamp.fromDate(lastMessageTime),
      'lastSenderUid': lastSenderUid,
      if (blockedByUids.isNotEmpty) 'blockedByUids': blockedByUids,
      if (hiddenForUids.isNotEmpty) 'hiddenForUids': hiddenForUids,
    };
  }

  String getOtherUserName(String currentUid) {
    for (final uid in memberUids) {
      if (uid != currentUid) {
        return memberNames[uid] ?? 'Roomie';
      }
    }
    return 'Roomie';
  }

  String getOtherUserGender(String currentUid) {
    for (final uid in memberUids) {
      if (uid != currentUid) {
        return memberGenders[uid] ?? 'unspecified';
      }
    }
    return 'unspecified';
  }

  String? getOtherUserAvatar(String currentUid) {
    for (final uid in memberUids) {
      if (uid != currentUid) {
        return memberAvatars[uid];
      }
    }
    return null;
  }

  String getOtherUserId(String currentUid) {
    for (final uid in memberUids) {
      if (uid != currentUid) {
        return uid;
      }
    }
    return '';
  }
}

// lib/models/community_block.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class CommunityBlock {
  final String id;
  final String blockedUid;
  final String blockedName;
  final String blockedByUid;
  final String blockedByName;
  final String blockedByRole;
  final String reason;
  final int durationMinutes; // 60, 180, 360, 1440, 4320, or -1 (indefinite)
  final DateTime blockedAt;
  final DateTime? expiresAt;
  final String status; // 'active', 'appealed', 'unblocked', 'expired'
  final String? appealText;
  final DateTime? appealSubmittedAt;
  final DateTime? appealRepliedAt;
  final String? appealDecision; // 'pending', 'accepted', 'rejected'
  final String? appealReply;

  CommunityBlock({
    required this.id,
    required this.blockedUid,
    required this.blockedName,
    required this.blockedByUid,
    required this.blockedByName,
    required this.blockedByRole,
    required this.reason,
    required this.durationMinutes,
    required this.blockedAt,
    this.expiresAt,
    this.status = 'active',
    this.appealText,
    this.appealSubmittedAt,
    this.appealRepliedAt,
    this.appealDecision,
    this.appealReply,
  });

  bool get isActive {
    if (status != 'active' && status != 'appealed') return false;
    if (expiresAt != null && DateTime.now().isAfter(expiresAt!)) return false;
    return true;
  }

  /// SLA Check:
  /// Moderator must reply to appeal within 1 hour (60 min)
  /// Admin must reply to appeal within 3 hours (180 min)
  bool get hasSlaExpired {
    if (status != 'appealed' || appealSubmittedAt == null) return false;
    final elapsed = DateTime.now().difference(appealSubmittedAt!);
    if (blockedByRole.toLowerCase() == 'moderator') {
      return elapsed.inMinutes >= 60;
    } else if (blockedByRole.toLowerCase() == 'admin') {
      return elapsed.inMinutes >= 180;
    }
    return false;
  }

  Duration? get remainingDuration {
    if (expiresAt == null) return null;
    final diff = expiresAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  Duration? get remainingSlaDuration {
    if (status != 'appealed' || appealSubmittedAt == null) return null;
    final role = blockedByRole.toLowerCase();
    if (role != 'moderator' && role != 'admin') {
      // Developer blocks have no SLA auto-unblock
      return null;
    }
    final int slaMinutes = role == 'moderator' ? 60 : 180;
    final deadline =
        appealSubmittedAt!.add(Duration(minutes: slaMinutes));
    final diff = deadline.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String get durationLabel {
    if (durationMinutes == -1) return 'Indefinite (Until Unblocked)';
    if (durationMinutes < 60) return '$durationMinutes min';
    if (durationMinutes % 1440 == 0) {
      final days = durationMinutes ~/ 1440;
      return '$days day${days > 1 ? 's' : ''}';
    }
    final hours = durationMinutes ~/ 60;
    return '$hours hour${hours > 1 ? 's' : ''}';
  }

  factory CommunityBlock.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return CommunityBlock(
      id: doc.id,
      blockedUid: (data['blockedUid'] ?? '').toString(),
      blockedName: (data['blockedName'] ?? 'Roommate').toString(),
      blockedByUid: (data['blockedByUid'] ?? '').toString(),
      blockedByName: (data['blockedByName'] ?? 'Staff').toString(),
      blockedByRole: (data['blockedByRole'] ?? 'moderator').toString(),
      reason: (data['reason'] ?? 'Violation of community guidelines').toString(),
      durationMinutes: (data['durationMinutes'] as num?)?.toInt() ?? 60,
      blockedAt:
          (data['blockedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      expiresAt: (data['expiresAt'] as Timestamp?)?.toDate(),
      status: (data['status'] ?? 'active').toString(),
      appealText: data['appealText'] as String?,
      appealSubmittedAt:
          (data['appealSubmittedAt'] as Timestamp?)?.toDate(),
      appealRepliedAt: (data['appealRepliedAt'] as Timestamp?)?.toDate(),
      appealDecision: data['appealDecision'] as String?,
      appealReply: data['appealReply'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'blockedUid': blockedUid,
      'blockedName': blockedName,
      'blockedByUid': blockedByUid,
      'blockedByName': blockedByName,
      'blockedByRole': blockedByRole,
      'reason': reason,
      'durationMinutes': durationMinutes,
      'blockedAt': Timestamp.fromDate(blockedAt),
      if (expiresAt != null) 'expiresAt': Timestamp.fromDate(expiresAt!),
      'status': status,
      if (appealText != null) 'appealText': appealText,
      if (appealSubmittedAt != null)
        'appealSubmittedAt': Timestamp.fromDate(appealSubmittedAt!),
      if (appealRepliedAt != null)
        'appealRepliedAt': Timestamp.fromDate(appealRepliedAt!),
      if (appealDecision != null) 'appealDecision': appealDecision,
      if (appealReply != null) 'appealReply': appealReply,
    };
  }
}

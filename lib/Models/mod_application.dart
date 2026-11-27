// lib/models/mod_application.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class ModApplication {
  final String id;
  final String applicantUid;
  final String applicantName;
  final String applicantGender;
  final String? applicantAvatar;
  final String? applicantEmail;
  final String reason;
  final String experience;
  final DateTime submittedAt;
  final String status; // 'pending', 'accepted', 'rejected'
  final String? reviewedByUid;
  final String? reviewedByName;
  final DateTime? reviewedAt;

  ModApplication({
    required this.id,
    required this.applicantUid,
    required this.applicantName,
    required this.applicantGender,
    this.applicantAvatar,
    this.applicantEmail,
    required this.reason,
    required this.experience,
    required this.submittedAt,
    this.status = 'pending',
    this.reviewedByUid,
    this.reviewedByName,
    this.reviewedAt,
  });

  factory ModApplication.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ModApplication(
      id: doc.id,
      applicantUid: (data['applicantUid'] ?? '').toString(),
      applicantName: (data['applicantName'] ?? 'Roommate').toString(),
      applicantGender: (data['applicantGender'] ?? 'unspecified').toString(),
      applicantAvatar: data['applicantAvatar'] as String?,
      applicantEmail: data['applicantEmail'] as String?,
      reason: (data['reason'] ?? '').toString(),
      experience: (data['experience'] ?? '').toString(),
      submittedAt:
          (data['submittedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      status: (data['status'] ?? 'pending').toString(),
      reviewedByUid: data['reviewedByUid'] as String?,
      reviewedByName: data['reviewedByName'] as String?,
      reviewedAt: (data['reviewedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'applicantUid': applicantUid,
      'applicantName': applicantName,
      'applicantGender': applicantGender,
      if (applicantAvatar != null) 'applicantAvatar': applicantAvatar,
      if (applicantEmail != null) 'applicantEmail': applicantEmail,
      'reason': reason,
      'experience': experience,
      'submittedAt': Timestamp.fromDate(submittedAt),
      'status': status,
      if (reviewedByUid != null) 'reviewedByUid': reviewedByUid,
      if (reviewedByName != null) 'reviewedByName': reviewedByName,
      if (reviewedAt != null)
        'reviewedAt': Timestamp.fromDate(reviewedAt!),
    };
  }
}

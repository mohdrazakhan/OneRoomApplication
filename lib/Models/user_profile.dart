// lib/models/user_profile.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfile {
  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final String? phoneNumber;
  final bool phoneVerified;
  final String? tagline;
  final String? gender;
  final DateTime? dateOfBirth;
  final List<String> joinedRooms; // optional list of roomIds
  final bool notificationsEnabled;
  final bool taskRemindersEnabled;
  final bool expenseRemindersEnabled;
  final bool chatNotificationsEnabled;
  final bool expensePaymentAlertsEnabled;
  final bool communityNotificationsEnabled;
  final List<String> roomOrder; // Custom defined order of rooms
  final String subscriptionTier; // 'free', 'standard', 'plus'
  final bool isDeleted;
  final DateTime? deletedAt;

  // Backwards compatibility helpers
  bool get isPremium => true; // Premium features enabled for EVERYONE
  bool get isAdFree => subscriptionTier == 'plus';

  bool get canReactivate {
    if (!isDeleted) return false;
    if (deletedAt == null) return true;
    return DateTime.now().difference(deletedAt!).inDays < 7;
  }

  int get reactivationDaysLeft {
    if (!isDeleted || deletedAt == null) return 7;
    final elapsed = DateTime.now().difference(deletedAt!).inDays;
    return (7 - elapsed).clamp(0, 7);
  }

  UserProfile({
    required this.uid,
    this.displayName,
    this.email,
    this.photoUrl,
    this.phoneNumber,
    this.phoneVerified = false,
    this.tagline,
    this.gender,
    this.dateOfBirth,
    List<String>? joinedRooms,
    this.notificationsEnabled = true,
    this.taskRemindersEnabled = true,
    this.expenseRemindersEnabled = true,
    this.chatNotificationsEnabled = true,
    this.expensePaymentAlertsEnabled = true,
    this.communityNotificationsEnabled = true,
    List<String>? roomOrder,
    this.subscriptionTier = 'free',
    this.isDeleted = false,
    this.deletedAt,
  }) : joinedRooms = joinedRooms ?? [],
       roomOrder = roomOrder ?? [];

  factory UserProfile.fromDoc(DocumentSnapshot doc) {
    if (doc.data() == null) {
      // Handle the case where the document exists but has no data
      // This might happen if we just created the user auth but not the profile doc yet?
      // Or simply throw or return default.
      return UserProfile(uid: doc.id);
    }
    return UserProfile.fromMap(doc.data() as Map<String, dynamic>, doc.id);
  }

  factory UserProfile.fromMap(Map<String, dynamic> map, String uid) {
    // Logic to determine tier
    String tier = map['subscriptionTier'] as String? ?? 'free';

    // Legacy mapping: if no tier defined, but isPremium is true, assume standard or plus.
    // Let's map legacy isPremium to Standard (or Plus if we want to be generous).
    // Given the user request "two premium plan", let's map legacy to Standard to maintain "ads remain same" functionality?
    // User said "unlimited access all app feature but ads remain same" is one plan.
    // The previous implementation had NO ads for premium.
    // So if a user was previously Premium, they expected NO ads.
    // Therefore, legacy isPremium should map to 'plus' (No Ads).
    if (tier == 'free' && map['isPremium'] == true) {
      tier = 'plus';
    }

    return UserProfile(
      uid: uid,
      displayName: map['displayName'],
      email: map['email'],
      photoUrl: map['photoUrl'],
      phoneNumber: map['phoneNumber'],
      phoneVerified: map['phoneVerified'] ?? false,
      tagline: map['tagline'],
      gender: map['gender'],
      dateOfBirth: map['dateOfBirth'] is Timestamp
          ? (map['dateOfBirth'] as Timestamp).toDate()
          : map['dateOfBirth'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['dateOfBirth'] as int)
          : null,
      joinedRooms: List<String>.from(map['joinedRooms'] ?? const []),
      notificationsEnabled: map['notificationsEnabled'] ?? true,
      taskRemindersEnabled: map['taskRemindersEnabled'] ?? true,
      expenseRemindersEnabled: map['expenseRemindersEnabled'] ?? true,
      chatNotificationsEnabled: map['chatNotificationsEnabled'] ?? true,
      expensePaymentAlertsEnabled: map['expensePaymentAlertsEnabled'] ?? true,
      communityNotificationsEnabled:
          map['communityNotificationsEnabled'] ?? true,
      roomOrder: List<String>.from(map['roomOrder'] ?? const []),
      subscriptionTier: tier,
      isDeleted: map['isDeleted'] ?? false,
      deletedAt: map['deletedAt'] is Timestamp
          ? (map['deletedAt'] as Timestamp).toDate()
          : map['deletedAt'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['deletedAt'] as int)
          : null,
    );
  }

  Map<String, dynamic> toMapForCreate() {
    return {
      'displayName': displayName,
      'email': email,
      'photoUrl': photoUrl,
      'phoneNumber': phoneNumber,
      'phoneVerified': phoneVerified,
      'tagline': tagline,
      'gender': gender,
      'dateOfBirth': dateOfBirth != null
          ? Timestamp.fromDate(dateOfBirth!)
          : null,
      'joinedRooms': joinedRooms,
      'notificationsEnabled': notificationsEnabled,
      'taskRemindersEnabled': taskRemindersEnabled,
      'expenseRemindersEnabled': expenseRemindersEnabled,
      'chatNotificationsEnabled': chatNotificationsEnabled,
      'expensePaymentAlertsEnabled': expensePaymentAlertsEnabled,
      'communityNotificationsEnabled': communityNotificationsEnabled,
      'roomOrder': roomOrder,
      'subscriptionTier': subscriptionTier,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  UserProfile copyWith({
    String? uid,
    String? displayName,
    String? email,
    String? photoUrl,
    String? phoneNumber,
    bool? phoneVerified,
    String? tagline,
    String? gender,
    DateTime? dateOfBirth,
    List<String>? joinedRooms,
    bool? notificationsEnabled,
    bool? taskRemindersEnabled,
    bool? expenseRemindersEnabled,
    bool? chatNotificationsEnabled,
    bool? expensePaymentAlertsEnabled,
    bool? communityNotificationsEnabled,
    List<String>? roomOrder,
    String? subscriptionTier,
  }) => UserProfile(
    uid: uid ?? this.uid,
    displayName: displayName ?? this.displayName,
    email: email ?? this.email,
    photoUrl: photoUrl ?? this.photoUrl,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    phoneVerified: phoneVerified ?? this.phoneVerified,
    tagline: tagline ?? this.tagline,
    gender: gender ?? this.gender,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
    joinedRooms: joinedRooms ?? List<String>.from(this.joinedRooms),
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
    expenseRemindersEnabled:
        expenseRemindersEnabled ?? this.expenseRemindersEnabled,
    chatNotificationsEnabled:
        chatNotificationsEnabled ?? this.chatNotificationsEnabled,
    expensePaymentAlertsEnabled:
        expensePaymentAlertsEnabled ?? this.expensePaymentAlertsEnabled,
    communityNotificationsEnabled:
        communityNotificationsEnabled ?? this.communityNotificationsEnabled,
    roomOrder: roomOrder ?? List<String>.from(this.roomOrder),
    subscriptionTier: subscriptionTier ?? this.subscriptionTier,
  );
}

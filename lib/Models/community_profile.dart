// lib/models/community_profile.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class CommunityProfile {
  final String uid;
  final String displayName;
  final String gender; // 'male', 'female', 'other', 'unspecified'
  final String? avatarUrl;
  final String? bio;
  final String? city;
  final bool isOptedIn;
  final DateTime createdAt;
  final DateTime lastActive;
  final String role; // 'creator', 'admin', 'moderator', 'user'
  final bool moderationSuspended;
  final bool isGhostMode;
  final String? ghostName;
  final String? ghostAvatar;

  CommunityProfile({
    required this.uid,
    required this.displayName,
    required this.gender,
    this.avatarUrl,
    this.bio,
    this.city,
    this.isOptedIn = true,
    required this.createdAt,
    required this.lastActive,
    this.role = 'user',
    this.moderationSuspended = false,
    this.isGhostMode = false,
    this.ghostName,
    this.ghostAvatar,
  });

  factory CommunityProfile.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return CommunityProfile(
      uid: doc.id,
      displayName: (data['displayName'] ?? 'Roomie').toString(),
      gender: (data['gender'] ?? 'unspecified').toString(),
      avatarUrl: data['avatarUrl'] as String?,
      bio: data['bio'] as String?,
      city: data['city'] as String?,
      isOptedIn: data['isOptedIn'] ?? true,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastActive:
          (data['lastActive'] as Timestamp?)?.toDate() ?? DateTime.now(),
      role: (data['role'] ?? 'user').toString(),
      moderationSuspended: data['moderationSuspended'] ?? false,
      isGhostMode: data['isGhostMode'] ?? false,
      ghostName: data['ghostName'] as String?,
      ghostAvatar: data['ghostAvatar'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'displayName': displayName,
      'gender': gender,
      'avatarUrl': avatarUrl,
      'bio': bio,
      'city': city,
      'isOptedIn': isOptedIn,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastActive': Timestamp.fromDate(lastActive),
      'role': role,
      'moderationSuspended': moderationSuspended,
      'isGhostMode': isGhostMode,
      if (ghostName != null) 'ghostName': ghostName,
      if (ghostAvatar != null) 'ghostAvatar': ghostAvatar,
    };
  }

  CommunityProfile copyWith({
    String? displayName,
    String? gender,
    String? avatarUrl,
    String? bio,
    String? city,
    bool? isOptedIn,
    DateTime? lastActive,
    String? role,
    bool? moderationSuspended,
    bool? isGhostMode,
    String? ghostName,
    String? ghostAvatar,
  }) {
    return CommunityProfile(
      uid: uid,
      displayName: displayName ?? this.displayName,
      gender: gender ?? this.gender,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      city: city ?? this.city,
      isOptedIn: isOptedIn ?? this.isOptedIn,
      createdAt: createdAt,
      lastActive: lastActive ?? this.lastActive,
      role: role ?? this.role,
      moderationSuspended: moderationSuspended ?? this.moderationSuspended,
      isGhostMode: isGhostMode ?? this.isGhostMode,
      ghostName: ghostName ?? this.ghostName,
      ghostAvatar: ghostAvatar ?? this.ghostAvatar,
    );
  }
}

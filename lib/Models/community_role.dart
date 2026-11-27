// lib/models/community_role.dart

const String kCreatorEmail = 'mohdrazakhan32@gmail.com';

enum CommunityRole { user, moderator, admin, creator }

extension CommunityRoleExt on CommunityRole {
  String get name {
    switch (this) {
      case CommunityRole.creator:
        return 'creator';
      case CommunityRole.admin:
        return 'admin';
      case CommunityRole.moderator:
        return 'moderator';
      case CommunityRole.user:
        return 'user';
    }
  }

  String get displayName {
    switch (this) {
      case CommunityRole.creator:
        return 'Developer';
      case CommunityRole.admin:
        return 'Admin';
      case CommunityRole.moderator:
        return 'Moderator';
      case CommunityRole.user:
        return 'Roommate';
    }
  }

  String get symbol {
    switch (this) {
      case CommunityRole.creator:
        return '👨‍💻';
      case CommunityRole.admin:
        return '🛡️';
      case CommunityRole.moderator:
        return '⚔️';
      case CommunityRole.user:
        return '';
    }
  }

  String get badgeText {
    switch (this) {
      case CommunityRole.creator:
        return '👨‍💻 Developer';
      case CommunityRole.admin:
        return '🛡️ Admin';
      case CommunityRole.moderator:
        return '⚔️ Mod';
      case CommunityRole.user:
        return '';
    }
  }

  bool get isStaff =>
      this == CommunityRole.creator ||
      this == CommunityRole.admin ||
      this == CommunityRole.moderator;

  bool get canMakeAdmin => this == CommunityRole.creator;

  bool get canMakeModerator =>
      this == CommunityRole.creator || this == CommunityRole.admin;

  /// Whether this role is allowed to change the role of [target].
  /// - Developer (creator): can manage Admin, Moderator, Roommate (not Developer)
  /// - Admin: can manage Moderator and Roommate only (not Developer or Admin)
  /// - Moderator / Roommate: cannot change anyone's role
  bool canManageRoleOf(CommunityRole target) {
    switch (this) {
      case CommunityRole.creator:
        return target != CommunityRole.creator;
      case CommunityRole.admin:
        return target == CommunityRole.moderator ||
            target == CommunityRole.user;
      case CommunityRole.moderator:
      case CommunityRole.user:
        return false;
    }
  }

  bool get canBlock => isStaff;

  /// Whether this role is allowed to block [target].
  /// - Developer (creator): can block Admin, Moderator, Roommate (not Developer)
  /// - Admin: can block Moderator, Roommate (not Developer or Admin)
  /// - Moderator: can block Roommate only (not Developer, Admin, or Moderator)
  bool canBlockRole(CommunityRole target) {
    switch (this) {
      case CommunityRole.creator:
        return target != CommunityRole.creator;
      case CommunityRole.admin:
        return target == CommunityRole.moderator ||
            target == CommunityRole.user;
      case CommunityRole.moderator:
        return target == CommunityRole.user;
      case CommunityRole.user:
        return false;
    }
  }

  /// Whether this role is allowed to unblock or review an appeal
  /// for a block created by [blockerRole].
  /// - Developer block: ONLY Developer can unblock
  /// - Admin block: ONLY Admin or Developer can unblock
  /// - Moderator block: Moderator, Admin, or Developer can unblock
  bool canUnblockBlockBy(CommunityRole blockerRole) {
    switch (blockerRole) {
      case CommunityRole.creator:
        return this == CommunityRole.creator;
      case CommunityRole.admin:
        return this == CommunityRole.creator || this == CommunityRole.admin;
      case CommunityRole.moderator:
      case CommunityRole.user:
        return isStaff;
    }
  }
}

CommunityRole parseCommunityRole(String? roleStr, {String? email}) {
  if (email != null && email.toLowerCase().trim() == kCreatorEmail) {
    return CommunityRole.creator;
  }
  switch (roleStr?.toLowerCase().trim()) {
    case 'creator':
      return CommunityRole.creator;
    case 'admin':
      return CommunityRole.admin;
    case 'moderator':
    case 'mod':
      return CommunityRole.moderator;
    default:
      return CommunityRole.user;
  }
}

// lib/services/local_cache_service.dart
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fast local snapshot cache backed by [SharedPreferences].
///
/// Hydrates UI state (profile, rooms, member names, balances, expenses, chats,
/// tasks) on frame 1 while live Firestore listeners sync in the background.
class LocalCacheService {
  LocalCacheService._internal();
  static final LocalCacheService _instance = LocalCacheService._internal();
  factory LocalCacheService() => _instance;

  static const String _keyLastUid = 'cache_v1_last_uid';
  static const String _keyProfilesMap = 'cache_v1_member_profiles';

  SharedPreferences? _prefs;
  Future<void>? _initFuture;

  /// Initialize [SharedPreferences] once. Safe to call multiple times.
  Future<void> init() {
    _initFuture ??= _doInit();
    return _initFuture!;
  }

  Future<void> _doInit() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('⚠️ LocalCacheService init failed: $e');
    }
  }

  Future<SharedPreferences?> _ensurePrefs() async {
    if (_prefs != null) return _prefs;
    await init();
    return _prefs;
  }

  // ---------------------------------------------------------------------------
  // Last Signed-In UID
  // ---------------------------------------------------------------------------

  String? get lastUid => _prefs?.getString(_keyLastUid);

  Future<void> setLastUid(String? uid) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    if (uid == null || uid.isEmpty) {
      await prefs.remove(_keyLastUid);
    } else {
      await prefs.setString(_keyLastUid, uid);
    }
  }

  // ---------------------------------------------------------------------------
  // User Profile
  // ---------------------------------------------------------------------------

  Map<String, dynamic>? getUserProfileSync(String uid) {
    final raw = _prefs?.getString('cache_v1_user_profile_$uid');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return _fromJsonSafe(decoded) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Failed to read cached user profile: $e');
    }
    return null;
  }

  Future<void> saveUserProfile(String uid, Map<String, dynamic> data) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    try {
      await prefs.setString(
        'cache_v1_user_profile_$uid',
        jsonEncode(_toJsonSafe(data)),
      );
    } catch (e) {
      debugPrint('⚠️ Failed to save user profile cache: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Rooms & Room Order
  // ---------------------------------------------------------------------------

  List<Map<String, dynamic>>? getRoomsSync(String uid) {
    final raw = _prefs?.getString('cache_v1_rooms_$uid');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => _fromJsonSafe(Map<String, dynamic>.from(e))
                as Map<String, dynamic>)
            .toList();
      }
    } catch (e) {
      debugPrint('⚠️ Failed to read cached rooms: $e');
    }
    return null;
  }

  Future<void> saveRooms(String uid, List<Map<String, dynamic>> rooms) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    try {
      await prefs.setString(
        'cache_v1_rooms_$uid',
        jsonEncode(_toJsonSafe(rooms)),
      );
    } catch (e) {
      debugPrint('⚠️ Failed to save rooms cache: $e');
    }
  }

  List<String> getRoomOrderSync(String uid) {
    return _prefs?.getStringList('cache_v1_room_order_$uid') ?? const [];
  }

  Future<void> saveRoomOrder(String uid, List<String> order) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    await prefs.setStringList('cache_v1_room_order_$uid', order);
  }

  // ---------------------------------------------------------------------------
  // Persistent Member Profiles Cache (names, emails, avatars)
  // ---------------------------------------------------------------------------

  Map<String, Map<String, dynamic>> getMemberProfilesSync() {
    final raw = _prefs?.getString(_keyProfilesMap);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <String, Map<String, dynamic>>{};
        decoded.forEach((key, value) {
          if (key is String && value is Map) {
            result[key] = _fromJsonSafe(Map<String, dynamic>.from(value))
                as Map<String, dynamic>;
          }
        });
        return result;
      }
    } catch (e) {
      debugPrint('⚠️ Failed to read cached member profiles: $e');
    }
    return {};
  }

  Future<void> saveMemberProfiles(
    Map<String, Map<String, dynamic>> profiles,
  ) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    try {
      // Keep cache bounded to 200 most recent profiles
      final entries = profiles.entries.toList();
      final trimmed = entries.length > 200
          ? Map<String, Map<String, dynamic>>.fromEntries(
              entries.sublist(entries.length - 200),
            )
          : profiles;
      await prefs.setString(_keyProfilesMap, jsonEncode(_toJsonSafe(trimmed)));
    } catch (e) {
      debugPrint('⚠️ Failed to save member profiles cache: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Per-Room Net Balance Summary (for instant RoomCard balance chips)
  // ---------------------------------------------------------------------------

  double? getRoomBalanceSync(String uid, String roomId) {
    return _prefs?.getDouble('cache_v1_balance_${uid}_$roomId');
  }

  Future<void> saveRoomBalance(String uid, String roomId, double net) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    await prefs.setDouble('cache_v1_balance_${uid}_$roomId', net);
  }

  // ---------------------------------------------------------------------------
  // Generic Per-Room List Cache (Expenses, Chats, Tasks)
  // ---------------------------------------------------------------------------

  List<Map<String, dynamic>>? getRoomListSync(String category, String roomId) {
    final raw = _prefs?.getString('cache_v1_${category}_$roomId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => _fromJsonSafe(Map<String, dynamic>.from(e))
                as Map<String, dynamic>)
            .toList();
      }
    } catch (e) {
      debugPrint('⚠️ Failed to read $category cache for $roomId: $e');
    }
    return null;
  }

  Future<void> saveRoomList(
    String category,
    String roomId,
    List<Map<String, dynamic>> items, {
    int maxItems = 80,
  }) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    try {
      final bounded = items.length > maxItems ? items.sublist(0, maxItems) : items;
      await prefs.setString(
        'cache_v1_${category}_$roomId',
        jsonEncode(_toJsonSafe(bounded)),
      );
    } catch (e) {
      debugPrint('⚠️ Failed to save $category cache for $roomId: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Sign-out / Cleanup
  // ---------------------------------------------------------------------------

  Future<void> clearUserSession(String? uid) async {
    final prefs = await _ensurePrefs();
    if (prefs == null) return;
    await prefs.remove(_keyLastUid);
    if (uid != null && uid.isNotEmpty) {
      await prefs.remove('cache_v1_user_profile_$uid');
      await prefs.remove('cache_v1_rooms_$uid');
      await prefs.remove('cache_v1_room_order_$uid');
    }
  }

  // ---------------------------------------------------------------------------
  // JSON Safe Helpers (handle Firestore Timestamp & DateTime)
  // ---------------------------------------------------------------------------

  dynamic _toJsonSafe(dynamic value) {
    if (value is Timestamp) {
      return {'__ts': value.millisecondsSinceEpoch};
    }
    if (value is DateTime) {
      return {'__ts': value.millisecondsSinceEpoch};
    }
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), _toJsonSafe(v)),
      );
    }
    if (value is List) {
      return value.map(_toJsonSafe).toList();
    }
    return value;
  }

  dynamic _fromJsonSafe(dynamic value) {
    if (value is Map) {
      if (value.length == 1 && value.containsKey('__ts')) {
        final ms = value['__ts'];
        if (ms is int) {
          return Timestamp.fromMillisecondsSinceEpoch(ms);
        }
      }
      return value.map(
        (k, v) => MapEntry(k.toString(), _fromJsonSafe(v)),
      );
    }
    if (value is List) {
      return value.map(_fromJsonSafe).toList();
    }
    return value;
  }
}

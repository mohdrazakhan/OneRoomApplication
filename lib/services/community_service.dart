// lib/services/community_service.dart
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/community_profile.dart';
import '../models/community_message.dart';
import '../models/market_item.dart';
import '../models/friend_request.dart';
import '../models/direct_message.dart';
import '../utils/image_compressor.dart';
import '../models/direct_chat_thread.dart';
import '../models/community_role.dart';
import '../models/community_block.dart';
import '../models/mod_application.dart';

enum RelationshipState {
  none,
  outgoingPending,
  incomingPending,
  connected,
  blockedByMe,
  blockedByOther,
}

class RelationshipInfo {
  final RelationshipState state;
  final FriendRequest? incomingRequest;
  final String? outgoingRequestId;
  final DirectChatThread? chatThread;

  const RelationshipInfo({
    required this.state,
    this.incomingRequest,
    this.outgoingRequestId,
    this.chatThread,
  });
}

class CommunityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  static final Set<String> _inFlightFriendRequests = {};

  Future<void> _awaitOfflineFirst(
    Future<void> operation, {
    Duration timeout = const Duration(milliseconds: 400),
  }) async {
    try {
      await operation.timeout(timeout);
    } on TimeoutException {
      // Queued locally in Firestore persistence; will sync when online.
    }
  }

  CollectionReference get _profilesCol =>
      _firestore.collection('community_profiles');
  CollectionReference get _poolMessagesCol =>
      _firestore.collection('community_pool_messages');
  CollectionReference get _marketItemsCol =>
      _firestore.collection('community_market_items');
  CollectionReference get _friendRequestsCol =>
      _firestore.collection('community_friend_requests');
  CollectionReference get _directChatsCol =>
      _firestore.collection('community_direct_chats');
  CollectionReference get _genderRequestsCol =>
      _firestore.collection('community_gender_requests');
  CollectionReference get _blocksCol =>
      _firestore.collection('community_chat_blocks');
  CollectionReference get _modApplicationsCol =>
      _firestore.collection('community_mod_applications');

  // ==========================================
  // PROFILE & PRIVACY MANAGEMENT
  // ==========================================

  /// Check if user has opted into the community
  Future<CommunityProfile?> getProfile(String uid) async {
    try {
      final doc = await _profilesCol.doc(uid).get();
      if (!doc.exists) return null;
      return CommunityProfile.fromDoc(doc);
    } catch (e) {
      debugPrint('Error getting community profile: $e');
      return null;
    }
  }

  /// Opt-in to community (Saves only Display Name, Gender, Avatar, and optional City. NEVER phone or email)
  Future<CommunityProfile> joinCommunity({
    required String uid,
    required String displayName,
    required String gender,
    String? avatarUrl,
    String? city,
    String? bio,
  }) async {
    final existingDoc = await _profilesCol.doc(uid).get();
    DateTime createdAt = DateTime.now();
    if (existingDoc.exists) {
      final data = existingDoc.data() as Map<String, dynamic>?;
      if (data != null && data['createdAt'] != null) {
        createdAt = (data['createdAt'] as Timestamp).toDate();
      }
    }

    final now = DateTime.now();
    final isCreatorUser =
        FirebaseAuth.instance.currentUser?.email?.toLowerCase().trim() ==
        kCreatorEmail;
    final profile = CommunityProfile(
      uid: uid,
      displayName: displayName.trim().isEmpty ? 'Roomie' : displayName.trim(),
      gender: gender,
      avatarUrl: avatarUrl,
      city: city?.trim(),
      bio: bio?.trim(),
      isOptedIn: true,
      role: isCreatorUser ? 'creator' : 'user',
      createdAt: createdAt,
      lastActive: now,
    );

    await _profilesCol.doc(uid).set(profile.toMap(), SetOptions(merge: true));
    return profile;
  }

  /// Toggle community participation off
  Future<void> leaveCommunity(String uid) async {
    await _profilesCol.doc(uid).update({'isOptedIn': false});
  }

  /// Toggle community pool visibility (kept for backward compatibility)
  Future<void> setPoolVisibility(String uid, bool isOptedIn) async {
    await _profilesCol.doc(uid).update({'isOptedIn': isOptedIn});
  }

  /// Toggle Ghost Mode for Public Chat with auto-assigned unique Gen-Z name & avatar.
  /// When disabled, temporary ghost identity is cleared (old ghost messages remain anonymous).
  Future<Map<String, dynamic>> toggleGhostMode({
    required String uid,
    required bool enable,
  }) async {
    if (!enable) {
      await _profilesCol.doc(uid).update({
        'isGhostMode': false,
        'ghostName': FieldValue.delete(),
        'ghostAvatar': FieldValue.delete(),
      });
      return {'isGhostMode': false, 'ghostName': null, 'ghostAvatar': null};
    }

    const genZNames = [
      'PixelPhantom',
      'VibeSpecter',
      'NeonDrifter',
      'AstroGhost',
      'ChillWraith',
      'CyberShadow',
      'LunarVibe',
      'EchoNomad',
      'VelvetDrift',
      'GlitchFox',
      'NovaSpark',
      'ZestSpirit',
      'RetroPulse',
      'CosmicDusk',
      'MidnightAura',
      'CloudHopper',
      'PrismByte',
      'ZeroGravity',
      'MochiMist',
      'BobaGhost',
      'VaporWave',
      'SynthHawk',
      'LoFiSoul',
      'PixelNinja',
      'AuraWalker',
      'FluxRider',
      'HyperComet',
      'DreamCinder',
      'GhostieVibes',
      'ShadowSlay',
    ];
    const avatarStyles = [
      'bottts',
      'adventurer',
      'micah',
      'fun-emoji',
      'avataaars',
    ];

    final usedNames = <String>{};
    final usedAvatars = <String>{};
    try {
      final activeGhosts =
          await _profilesCol.where('isGhostMode', isEqualTo: true).get();
      for (final doc in activeGhosts.docs) {
        if (doc.id == uid) continue;
        final d = doc.data() as Map<String, dynamic>?;
        final gn = d?['ghostName'] as String?;
        final ga = d?['ghostAvatar'] as String?;
        if (gn != null) usedNames.add(gn);
        if (ga != null) usedAvatars.add(ga);
      }
    } catch (_) {}

    final rand = Random();
    final availableNames =
        genZNames.where((n) => !usedNames.contains(n)).toList();
    final pickedName = availableNames.isNotEmpty
        ? availableNames[rand.nextInt(availableNames.length)]
        : '${genZNames[rand.nextInt(genZNames.length)]}_${10 + rand.nextInt(89)}';

    String pickedAvatar;
    int attempts = 0;
    do {
      final style = avatarStyles[rand.nextInt(avatarStyles.length)];
      final seed =
          '${pickedName}_${DateTime.now().millisecondsSinceEpoch}_${rand.nextInt(9999)}';
      pickedAvatar = 'https://api.dicebear.com/7.x/$style/png?seed=$seed';
      attempts++;
    } while (usedAvatars.contains(pickedAvatar) && attempts < 5);

    await _profilesCol.doc(uid).update({
      'isGhostMode': true,
      'ghostName': pickedName,
      'ghostAvatar': pickedAvatar,
    });

    return {
      'isGhostMode': true,
      'ghostName': pickedName,
      'ghostAvatar': pickedAvatar,
    };
  }

  /// Update Lounge-only Avatar URL
  Future<void> updateLoungeAvatar(String uid, String avatarUrl) async {
    await _profilesCol.doc(uid).update({'avatarUrl': avatarUrl});
  }

  /// Lock & set Gender for Lounge (Permanent selection - cannot be changed)
  Future<void> lockGender(String uid, String gender) async {
    await _profilesCol.doc(uid).update({'gender': gender});
  }

  /// Submit a gender change request (reviewed by Admin or Developer only)
  Future<void> submitGenderChangeRequest({
    required CommunityProfile user,
    required String requestedGender,
    required String reason,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw Exception('Please provide a reason for changing your gender.');
    }

    final existing = await _genderRequestsCol
        .where('uid', isEqualTo: user.uid)
        .get();
    final hasPending = existing.docs.any((d) {
      final data = d.data() as Map<String, dynamic>?;
      return data?['status'] == 'pending';
    });
    if (hasPending) {
      throw Exception('You already have a pending gender change request.');
    }

    await _genderRequestsCol.add({
      'uid': user.uid,
      'userName': user.displayName,
      'currentGender': user.gender,
      'requestedGender': requestedGender,
      'reason': trimmedReason,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Stream the current user's pending gender change request (if any)
  Stream<Map<String, dynamic>?> streamMyPendingGenderRequest(String uid) {
    return _genderRequestsCol
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      for (final doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>? ?? {};
        if (data['status'] == 'pending') {
          return {...data, 'id': doc.id};
        }
      }
      return null;
    });
  }

  /// Stream all pending gender change requests (Admin & Developer only)
  Stream<List<Map<String, dynamic>>> streamPendingGenderRequests() {
    return _genderRequestsCol
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => {
                ...(doc.data() as Map<String, dynamic>? ?? {}),
                'id': doc.id,
              })
          .toList();
      list.sort((a, b) {
        final ta = (a['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        final tb = (b['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// Review a gender change request (Admin or Developer only)
  Future<void> reviewGenderChangeRequest({
    required String requestId,
    required String targetUid,
    required String requestedGender,
    required bool accept,
    required String reviewerUid,
    required String reviewerName,
  }) async {
    await _genderRequestsCol.doc(requestId).update({
      'status': accept ? 'approved' : 'rejected',
      'reviewedByUid': reviewerUid,
      'reviewedByName': reviewerName,
      'reviewedAt': FieldValue.serverTimestamp(),
    });

    if (accept) {
      await _profilesCol.doc(targetUid).update({'gender': requestedGender});
    }
  }

  /// Upload custom Lounge avatar to Firebase Storage (under users/{uid}/)
  Future<String?> uploadLoungeAvatar({
    required String uid,
    required File imageFile,
  }) async {
    try {
      final ref = _storage.ref().child('users').child(uid).child('community_avatar.jpg');
      final bytes = await ImageCompressor.compressFileToMax2Mb(imageFile);
      final uploadTask = await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await uploadTask.ref.getDownloadURL();
      await updateLoungeAvatar(uid, downloadUrl);
      return downloadUrl;
    } catch (e) {
      debugPrint('Error uploading lounge avatar: $e');
      return null;
    }
  }

  /// Get or automatically create/opt-in community profile
  Future<CommunityProfile> getOrCreateProfile({
    required String uid,
    required String displayName,
    String? avatarUrl,
    String? gender,
  }) async {
    final existing = await getProfile(uid);
    if (existing != null) {
      final isCreatorUser =
          FirebaseAuth.instance.currentUser?.email?.toLowerCase().trim() ==
          kCreatorEmail;
      if (isCreatorUser && existing.role != 'creator') {
        try {
          await _profilesCol.doc(uid).update({'role': 'creator'});
          return existing.copyWith(role: 'creator');
        } catch (_) {
          // If Firestore rules block role update on an existing doc, return
          // the creator role in-memory so the developer still has full UI access.
          return existing.copyWith(role: 'creator');
        }
      }
      return existing;
    }
    return await joinCommunity(
      uid: uid,
      displayName:
          displayName.trim().isNotEmpty ? displayName.trim() : 'Roomie',
      gender: gender ?? 'unspecified',
      avatarUrl: avatarUrl,
    );
  }

  /// Stream active profiles in community pool
  Stream<List<CommunityProfile>> streamActiveProfiles({int limit = 50}) {
    return _profilesCol
        .where('isOptedIn', isEqualTo: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => CommunityProfile.fromDoc(doc)).toList());
  }

  /// Submit developer query / support report
  Future<void> submitDeveloperQuery({
    required String uid,
    required String userName,
    required String category,
    required String subject,
    required String message,
    String? contact,
  }) async {
    final safeTitle = '[$category] ${subject.trim()}';
    final safeDescription =
        '${message.trim()}\n\n---\nSent by: $userName (UID: $uid)';
    final safeContact = (contact?.trim().isNotEmpty == true)
        ? contact!.trim()
        : 'community_user';

    await _firestore.collection('bug_reports').add({
      'title': safeTitle,
      'description': safeDescription,
      'contact': safeContact,
      'userId': uid,
      'attachments': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
      'category': category,
      'userName': userName,
    });
  }

  // ==========================================
  // 💬 PUBLIC POOL CHAT
  // ==========================================

  /// Stream global public pool chat
  Stream<List<CommunityMessage>> streamPublicMessages({int limit = 75}) {
    return _poolMessagesCol
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => CommunityMessage.fromDoc(doc)).toList());
  }

  /// Send a message to the public pool
  Future<void> sendPublicMessage({
    required String senderUid,
    required String senderName,
    required String senderGender,
    String? senderAvatar,
    required String text,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String senderRole = 'user',
    bool isGhost = false,
  }) async {
    if (text.trim().isEmpty) return;

    final data = <String, dynamic>{
      'senderUid': senderUid,
      'senderName': senderName,
      'senderGender': senderGender,
      if (senderAvatar != null && senderAvatar.isNotEmpty)
        'senderAvatar': senderAvatar,
      'text': text.trim(),
      'timestamp': FieldValue.serverTimestamp(),
      'likes': <String>[],
      'isDeleted': false,
      'senderRole': senderRole,
      if (isGhost) 'isGhost': true,
    };
    if (replyToId != null) data['replyToId'] = replyToId;
    if (replyToText != null) data['replyToText'] = replyToText;
    if (replyToSender != null) data['replyToSender'] = replyToSender;

    await _awaitOfflineFirst(_poolMessagesCol.add(data));

    // Update last active
    _profilesCol.doc(senderUid).update({
      'lastActive': FieldValue.serverTimestamp(),
    }).catchError((_) {});
  }

  /// Soft-delete public pool message for everyone (not hard deleted, marked inactive)
  Future<void> softDeletePublicMessage({
    required String messageId,
    required String deletedByUid,
    required String deletedByRole,
  }) async {
    await _poolMessagesCol.doc(messageId).update({
      'isDeleted': true,
      'deletedByUid': deletedByUid,
      'deletedByRole': deletedByRole,
    });
  }

  /// Restore an inactive message (Creator/Developer only)
  Future<void> restorePublicMessage({required String messageId}) async {
    await _poolMessagesCol.doc(messageId).update({
      'isDeleted': false,
      'deletedByUid': FieldValue.delete(),
      'deletedByRole': FieldValue.delete(),
    });
  }

  /// Like or unlike a public message
  Future<void> toggleLikePublicMessage(String messageId, String uid) async {
    final docRef = _poolMessagesCol.doc(messageId);
    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data() as Map<String, dynamic>? ?? {};
    final likes = List<String>.from(data['likes'] ?? []);

    if (likes.contains(uid)) {
      likes.remove(uid);
    } else {
      likes.add(uid);
    }
    await docRef.update({'likes': likes});
  }

  // ==========================================
  // 🏷️ FLEA MARKET (BUY & SELL ROOM ITEMS)
  // ==========================================

  /// Stream flea market items
  Stream<List<MarketItem>> streamMarketItems({String? category, String? city}) {
    Query query =
        _marketItemsCol.orderBy('createdAt', descending: true).limit(100);

    if (category != null && category != 'All') {
      query = query.where('category', isEqualTo: category);
    }

    return query.snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((doc) => MarketItem.fromDoc(doc))
          .where((item) => !item.isDeleted)
          .toList();
      if (city != null && city.trim().isNotEmpty && city != 'All Cities') {
        return items
            .where((item) =>
                item.city.toLowerCase().contains(city.trim().toLowerCase()))
            .toList();
      }
      return items;
    });
  }

  Stream<MarketItem?> streamMarketItemById(String itemId) {
    return _marketItemsCol.doc(itemId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return MarketItem.fromDoc(doc);
    });
  }

  Future<List<String>> _uploadMarketImages(
    List<File> files,
    String sellerUid,
  ) async {
    if (files.isEmpty) return const [];
    final baseTs = DateTime.now().millisecondsSinceEpoch;
    return Future.wait(
      List.generate(files.length, (i) async {
        final filename = 'market_$baseTs${i}_$sellerUid.jpg';
        final ref = _storage.ref().child('community_market').child(filename);
        final bytes = await ImageCompressor.compressFileToMax2Mb(files[i]);
        final uploadTask = await ref.putData(
          bytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        return uploadTask.ref.getDownloadURL();
      }),
    );
  }

  /// Post a new item to the market
  Future<void> postMarketItem({
    required String sellerUid,
    required String sellerName,
    required String sellerGender,
    String? sellerAvatar,
    required String title,
    required String description,
    required double price,
    required String category,
    required String condition,
    required String city,
    File? imageFile,
    List<File> imageFiles = const [],
  }) async {
    final filesToUpload = <File>[
      if (imageFile != null) imageFile,
      ...imageFiles,
    ].take(6).toList();

    final uploadedUrls = await _uploadMarketImages(filesToUpload, sellerUid);

    final item = MarketItem(
      id: '',
      sellerUid: sellerUid,
      sellerName: sellerName,
      sellerGender: sellerGender,
      sellerAvatar: sellerAvatar,
      title: title.trim(),
      description: description.trim(),
      price: price,
      category: category,
      condition: condition,
      imageUrl: uploadedUrls.isNotEmpty ? uploadedUrls.first : null,
      imageUrls: uploadedUrls,
      city: city.trim(),
      isSold: false,
      createdAt: DateTime.now(),
    );

    await _marketItemsCol.add(item.toMap());
  }

  /// Update an existing market item (preserves sellerUid and createdAt per Firestore rules)
  Future<void> updateMarketItem({
    required String itemId,
    required String sellerUid,
    required String title,
    required String description,
    required double price,
    required String category,
    required String condition,
    required String city,
    String? existingImageUrl,
    List<String> existingImageUrls = const [],
    File? newImageFile,
    List<File> newImageFiles = const [],
  }) async {
    final finalUrls = <String>[
      if (existingImageUrls.isNotEmpty)
        ...existingImageUrls
      else if (existingImageUrl != null && existingImageUrl.isNotEmpty)
        existingImageUrl,
    ];

    final remainingSlots = (6 - finalUrls.length).clamp(0, 6);
    final filesToUpload = <File>[
      if (newImageFile != null) newImageFile,
      ...newImageFiles,
    ].take(remainingSlots).toList();

    final newUrls = await _uploadMarketImages(filesToUpload, sellerUid);
    finalUrls.addAll(newUrls);

    await _marketItemsCol.doc(itemId).update({
      'title': title.trim(),
      'description': description.trim(),
      'price': price,
      'category': category,
      'condition': condition,
      'city': city.trim(),
      'imageUrl': finalUrls.isNotEmpty ? finalUrls.first : null,
      'imageUrls': finalUrls,
    });
  }

  /// Update listing status ('Available', 'Reserved', 'Sold Out')
  Future<void> updateMarketItemStatus(String itemId, String status) async {
    final isSold = status == 'Sold Out';
    try {
      await _marketItemsCol.doc(itemId).update({
        'status': status,
        'isSold': isSold,
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && status != 'Reserved') {
        await _marketItemsCol.doc(itemId).update({'isSold': isSold});
      } else {
        rethrow;
      }
    }
  }

  /// Soft-delete a market listing (keeps record, media, and chats in Firestore)
  Future<void> softDeleteMarketItem(String itemId) async {
    await _marketItemsCol.doc(itemId).update({'status': 'Deleted'});
  }

  /// Mark an item as sold
  Future<void> markItemAsSold(String itemId) async {
    await updateMarketItemStatus(itemId, 'Sold Out');
  }

  /// Report a market listing
  Future<void> reportMarketItem({
    required String itemId,
    required String itemTitle,
    required String sellerUid,
    required String reporterUid,
    required String reporterName,
    required String reason,
    String? details,
  }) async {
    final extra = (details ?? '').trim();
    final descBuffer = StringBuffer()
      ..writeln('Reason: $reason')
      ..writeln('Listing ID: $itemId')
      ..writeln('Listing Title: $itemTitle')
      ..writeln('Seller UID: $sellerUid')
      ..writeln('Reported by: $reporterName (UID: $reporterUid)');
    if (extra.isNotEmpty) {
      descBuffer.writeln('Details: $extra');
    }

    await _firestore.collection('bug_reports').add({
      'title': '[Market Report] $reason - $itemTitle',
      'description': descBuffer.toString().trim(),
      'contact': 'market_report',
      'userId': reporterUid,
      'attachments': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
      'category': 'Market Report',
      'userName': reporterName,
    });
  }

  static String _favoritesPrefKey(String uid) => 'market_favorites_$uid';

  Future<Set<String>> getFavoriteMarketItemIds(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_favoritesPrefKey(uid)) ?? const <String>[];
    return list.toSet();
  }

  Future<bool> toggleFavoriteMarketItem(String uid, String itemId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _favoritesPrefKey(uid);
    final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
    final isNowFavorite = !current.contains(itemId);
    if (isNowFavorite) {
      current.add(itemId);
    } else {
      current.remove(itemId);
    }
    await prefs.setStringList(key, current.toList());
    return isNowFavorite;
  }

  // ==========================================
  // 🤝 FRIEND REQUESTS & CONNECTIONS
  // ==========================================

  /// Check the current relationship between [myUid] and [otherUid].
  Future<RelationshipInfo> getRelationshipInfo(
    String myUid,
    String otherUid,
  ) async {
    if (myUid == otherUid) {
      return const RelationshipInfo(state: RelationshipState.none);
    }

    final uids = [myUid, otherUid]..sort();
    final chatId = '${uids[0]}_${uids[1]}';

    try {
      final chatDoc = await _directChatsCol.doc(chatId).get();
      if (chatDoc.exists) {
        final thread = DirectChatThread.fromDoc(chatDoc);
        if (thread.isAnyBlocked) {
          if (thread.isBlockedBy(myUid)) {
            return RelationshipInfo(
              state: RelationshipState.blockedByMe,
              chatThread: thread,
            );
          }
          return RelationshipInfo(
            state: RelationshipState.blockedByOther,
            chatThread: thread,
          );
        }
        if (!thread.isHiddenFor(myUid) && !thread.isHiddenFor(otherUid)) {
          return RelationshipInfo(
            state: RelationshipState.connected,
            chatThread: thread,
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error checking chat relationship: $e');
    }

    try {
      // Query by toUid == myUid so Firestore security rules are always satisfied (no composite index needed)
      final incomingSnap = await _friendRequestsCol
          .where('toUid', isEqualTo: myUid)
          .get();
      for (final doc in incomingSnap.docs) {
        final req = FriendRequest.fromDoc(doc);
        if (req.fromUid == otherUid && req.status == 'pending') {
          return RelationshipInfo(
            state: RelationshipState.incomingPending,
            incomingRequest: req,
          );
        }
      }

      final outgoingSnap = await _friendRequestsCol
          .where('fromUid', isEqualTo: myUid)
          .get();
      for (final doc in outgoingSnap.docs) {
        final req = FriendRequest.fromDoc(doc);
        if (req.toUid == otherUid && req.status == 'pending') {
          return RelationshipInfo(
            state: RelationshipState.outgoingPending,
            outgoingRequestId: doc.id,
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error checking friend requests: $e');
    }

    return const RelationshipInfo(state: RelationshipState.none);
  }

  /// Send a friend request (strictly one active request per user pair)
  Future<String> sendFriendRequest({
    required CommunityProfile sender,
    required String toUid,
    required String toName,
  }) async {
    if (sender.uid == toUid) return 'Cannot send request to yourself';

    final pairKey = '${sender.uid}_$toUid';
    if (_inFlightFriendRequests.contains(pairKey)) {
      return 'Request already being sent...';
    }
    _inFlightFriendRequests.add(pairKey);

    try {
      final safeSenderName = sender.displayName.trim().isNotEmpty
          ? sender.displayName.trim()
          : 'Roomie';
      final safeSenderGender = sender.gender.trim().isNotEmpty
          ? sender.gender.trim()
          : 'unspecified';
      final safeToName =
          toName.trim().isNotEmpty ? toName.trim() : 'Roomie';
      final safeAvatar = (sender.avatarUrl != null &&
              sender.avatarUrl!.trim().isNotEmpty)
          ? sender.avatarUrl!.trim()
          : null;

      // Check relationship, blocks, and reverse pending requests
      final rel = await getRelationshipInfo(sender.uid, toUid);
      switch (rel.state) {
        case RelationshipState.blockedByMe:
          return 'You blocked this user. Unblock them first to connect.';
        case RelationshipState.blockedByOther:
          return 'Unable to send request to this user.';
        case RelationshipState.connected:
          return 'You are already connected!';
        case RelationshipState.outgoingPending:
          return 'You have already sent a friend request to $safeToName.';
        case RelationshipState.incomingPending:
          return '$safeToName already sent you a request! Confirm it to connect.';
        case RelationshipState.none:
          break;
      }

      // Remove any previously declined doc with the deterministic ID before creating a fresh one
      final deterministicRef = _friendRequestsCol.doc(pairKey);
      try {
        final outgoingSnap = await _friendRequestsCol
            .where('fromUid', isEqualTo: sender.uid)
            .get();
        for (final doc in outgoingSnap.docs) {
          final data = doc.data() as Map<String, dynamic>?;
          if (data?['toUid'] == toUid) {
            final st = data?['status'];
            if (st == 'pending') {
              return 'You have already sent a friend request to $safeToName.';
            }
            if (st == 'accepted') {
              return 'You are already connected!';
            }
            if (doc.id == pairKey && st == 'declined') {
              await doc.reference.delete();
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ Note checking prior requests: $e');
      }

      await deterministicRef.set({
        'fromUid': sender.uid,
        'fromName': safeSenderName,
        'fromGender': safeSenderGender,
        'fromAvatar': safeAvatar,
        'toUid': toUid,
        'toName': safeToName,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });
      debugPrint('✅ Friend request created with doc ID: $pairKey to UID: $toUid');

      // Send push / in-app notification to the recipient
      try {
        final notifRef = _firestore.collection('notifications').doc();
        await notifRef.set({
          'userId': toUid,
          'roomId': 'community',
          'type': 'friend_request',
          'title': '👋 Connection Request',
          'message': '$safeSenderName sent you a connection request!',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
          'senderUid': sender.uid,
          'senderName': safeSenderName,
          'senderGender': safeSenderGender,
          'senderAvatar': safeAvatar,
        });
      } catch (e) {
        debugPrint('⚠️ Error creating friend request notification: $e');
      }

      return 'Friend request sent!';
    } finally {
      _inFlightFriendRequests.remove(pairKey);
    }
  }

  /// Stream incoming friend requests (Index-free, in-memory filtered & sorted)
  Stream<List<FriendRequest>> streamIncomingRequests(String uid) {
    return _friendRequestsCol
        .where('toUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => FriendRequest.fromDoc(doc))
          .where((req) => req.status == 'pending')
          .toList();
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// Stream ALL incoming friend requests (pending, accepted, declined)
  Stream<List<FriendRequest>> streamAllIncomingRequests(String uid) {
    return _friendRequestsCol
        .where('toUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => FriendRequest.fromDoc(doc))
          .toList();
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// Stream ALL outgoing/sent friend requests by this user
  Stream<List<FriendRequest>> streamSentRequests(String uid) {
    return _friendRequestsCol
        .where('fromUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => FriendRequest.fromDoc(doc))
          .toList();
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// Cancel/withdraw a pending sent friend request
  Future<void> cancelSentRequest(String requestId) async {
    await _friendRequestsCol.doc(requestId).delete();
  }

  /// Respond to a friend request (Accept or Decline)
  Future<void> respondToFriendRequest({
    required FriendRequest request,
    required CommunityProfile currentUser,
    required bool accept,
  }) async {
    final newStatus = accept ? 'accepted' : 'declined';
    await _friendRequestsCol.doc(request.id).update({'status': newStatus});

    if (accept) {
      // Create or locate the direct chat thread
      final memberUids = [request.fromUid, request.toUid]..sort();
      final chatId = '${memberUids[0]}_${memberUids[1]}';

      try {
        final chatRef = _directChatsCol.doc(chatId);
        final chatSnap = await chatRef.get();
        if (!chatSnap.exists) {
          await chatRef.set({
            'memberUids': memberUids,
            'memberNames': {
              request.fromUid: request.fromName,
              request.toUid: currentUser.displayName,
            },
            'memberGenders': {
              request.fromUid: request.fromGender,
              request.toUid: currentUser.gender,
            },
            'memberAvatars': {
              request.fromUid: request.fromAvatar,
              request.toUid: currentUser.avatarUrl,
            },
            'lastMessage': 'Connected on OneRoom Community!',
            'lastMessageTime': FieldValue.serverTimestamp(),
            'lastSenderUid': currentUser.uid,
            'hiddenForUids': <String>[],
          });
        } else {
          await chatRef.update({
            'hiddenForUids': FieldValue.arrayRemove([currentUser.uid]),
            'lastMessage': 'Connected on OneRoom Community!',
            'lastMessageTime': FieldValue.serverTimestamp(),
            'lastSenderUid': currentUser.uid,
          });
        }
        debugPrint('✅ Direct chat thread ensured: $chatId');
      } catch (e) {
        debugPrint('⚠️ Error ensuring direct chat: $e');
      }
    }
  }

  // ==========================================
  // 💬 1-ON-1 DIRECT CHATS
  // ==========================================

  /// Ensure any accepted friend request has an active direct chat thread
  Future<void> syncAcceptedConnections(CommunityProfile currentUser) async {
    try {
      // 1. Check incoming requests accepted by currentUser
      final receivedReqs = await _friendRequestsCol
          .where('toUid', isEqualTo: currentUser.uid)
          .get();

      for (final doc in receivedReqs.docs) {
        final data = doc.data() as Map<String, dynamic>? ?? {};
        if (data['status'] == 'accepted') {
          final otherUid = (data['fromUid'] ?? '').toString();
          if (otherUid.isNotEmpty) {
            final memberUids = [otherUid, currentUser.uid]..sort();
            final chatId = '${memberUids[0]}_${memberUids[1]}';
            final chatRef = _directChatsCol.doc(chatId);
            final chatSnap = await chatRef.get();
            if (!chatSnap.exists) {
              await chatRef.set({
                'memberUids': memberUids,
                'memberNames': {
                  otherUid: (data['fromName'] ?? 'Roomie').toString(),
                  currentUser.uid: currentUser.displayName,
                },
                'memberGenders': {
                  otherUid: (data['fromGender'] ?? 'unspecified').toString(),
                  currentUser.uid: currentUser.gender,
                },
                'memberAvatars': {
                  otherUid: data['fromAvatar'],
                  currentUser.uid: currentUser.avatarUrl,
                },
                'lastMessage': 'Connected on OneRoom Community!',
                'lastMessageTime': FieldValue.serverTimestamp(),
                'lastSenderUid': currentUser.uid,
              });
              debugPrint(
                '✅ Created direct chat for accepted incoming request: $chatId',
              );
            } else {
              final cData = chatSnap.data() as Map<String, dynamic>? ?? {};
              final hidden = List<String>.from(cData['hiddenForUids'] ?? const []);
              if (hidden.contains(currentUser.uid)) {
                await chatRef.update({
                  'hiddenForUids': FieldValue.arrayRemove([currentUser.uid]),
                });
              }
            }
          }
        }
      }

      // 2. Check outgoing requests sent by currentUser that were accepted by the other user
      final sentReqs = await _friendRequestsCol
          .where('fromUid', isEqualTo: currentUser.uid)
          .get();

      for (final doc in sentReqs.docs) {
        final data = doc.data() as Map<String, dynamic>? ?? {};
        if (data['status'] == 'accepted') {
          final otherUid = (data['toUid'] ?? '').toString();
          if (otherUid.isNotEmpty) {
            final memberUids = [currentUser.uid, otherUid]..sort();
            final chatId = '${memberUids[0]}_${memberUids[1]}';
            final chatRef = _directChatsCol.doc(chatId);
            final chatSnap = await chatRef.get();
            if (!chatSnap.exists) {
              await chatRef.set({
                'memberUids': memberUids,
                'memberNames': {
                  currentUser.uid: currentUser.displayName,
                  otherUid: (data['toName'] ?? 'Roomie').toString(),
                },
                'memberGenders': {
                  currentUser.uid: currentUser.gender,
                  otherUid: 'unspecified',
                },
                'memberAvatars': {
                  currentUser.uid: currentUser.avatarUrl,
                  otherUid: null,
                },
                'lastMessage': 'Connected on OneRoom Community!',
                'lastMessageTime': FieldValue.serverTimestamp(),
                'lastSenderUid': currentUser.uid,
              });
              debugPrint(
                '✅ Created direct chat for accepted outgoing request: $chatId',
              );
            } else {
              final cData = chatSnap.data() as Map<String, dynamic>? ?? {};
              final hidden = List<String>.from(cData['hiddenForUids'] ?? const []);
              if (hidden.contains(currentUser.uid)) {
                await chatRef.update({
                  'hiddenForUids': FieldValue.arrayRemove([currentUser.uid]),
                });
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error in syncAcceptedConnections: $e');
    }
  }

  /// Get or create a dedicated Marketplace Seller Chat thread (no friend request required)
  Future<String> getOrCreateMarketChat({
    required MarketItem item,
    required CommunityProfile buyer,
  }) async {
    final memberUids = [buyer.uid, item.sellerUid]..sort();
    final safeItemId = item.id.replaceAll('_', '');
    final chatId = 'mkt_${safeItemId}_${memberUids[0]}_${memberUids[1]}';
    final docRef = _directChatsCol.doc(chatId);
    final existing = await docRef.get();

    if (!existing.exists) {
      await docRef.set({
        'memberUids': memberUids,
        'memberNames': {
          buyer.uid: buyer.displayName,
          item.sellerUid: item.sellerName,
        },
        'memberGenders': {
          buyer.uid: buyer.gender,
          item.sellerUid: item.sellerGender,
        },
        'memberAvatars': {
          buyer.uid: buyer.avatarUrl,
          item.sellerUid: item.sellerAvatar,
        },
        'lastMessage': '🏷️ Inquiry about ${item.title}',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastSenderUid': buyer.uid,
      });
    }
    return chatId;
  }

  /// Stream marketplace chat threads for a specific item & seller/buyer
  Stream<List<DirectChatThread>> streamMarketChatsForItem({
    required String itemId,
    required String uid,
  }) {
    final safeItemId = itemId.replaceAll('_', '');
    final prefix = 'mkt_${safeItemId}_';
    return _directChatsCol
        .where('memberUids', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .where((doc) => doc.id.startsWith(prefix))
          .map((doc) => DirectChatThread.fromDoc(doc))
          .toList();
      list.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
      return list;
    });
  }

  /// Stream user's direct chat threads (Index-free, in-memory sorted)
  Stream<List<DirectChatThread>> streamDirectChats(String uid) {
    return _directChatsCol
        .where('memberUids', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => DirectChatThread.fromDoc(doc))
          .where((chat) => !chat.id.startsWith('mkt_') && !chat.isHiddenFor(uid))
          .toList();
      list.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
      return list;
    });
  }

  /// Stream unread incoming message count for a 1-on-1 direct chat
  Stream<int> streamDirectChatUnreadCount(String chatId, String currentUid) {
    return _directChatsCol
        .doc(chatId)
        .collection('messages')
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snap) {
      int count = 0;
      for (final d in snap.docs) {
        final data = d.data() as Map<String, dynamic>? ?? {};
        if ((data['senderUid'] ?? '').toString() != currentUid) {
          count++;
        }
      }
      return count;
    });
  }

  /// Shared helper that sums unread incoming counts across a stream of chat threads.
  Stream<int> _streamSummedUnreadForThreads(
    Stream<List<DirectChatThread>> threadsStream,
    String currentUid,
  ) {
    final counts = <String, int>{};
    final subs = <String, StreamSubscription<int>>{};
    StreamSubscription<List<DirectChatThread>>? parentSub;
    late final StreamController<int> controller;

    void emitTotal() {
      if (controller.isClosed) return;
      int total = 0;
      for (final c in counts.values) {
        total += c;
      }
      controller.add(total);
    }

    controller = StreamController<int>.broadcast(
      onListen: () {
        parentSub = threadsStream.listen(
          (threads) {
            final activeIds = threads.map((t) => t.id).toSet();
            final staleIds =
                subs.keys.where((id) => !activeIds.contains(id)).toList();
            for (final id in staleIds) {
              subs[id]?.cancel();
              subs.remove(id);
              counts.remove(id);
            }
            for (final t in threads) {
              if (!subs.containsKey(t.id)) {
                counts[t.id] = 0;
                subs[t.id] =
                    streamDirectChatUnreadCount(t.id, currentUid).listen(
                  (c) {
                    counts[t.id] = c;
                    emitTotal();
                  },
                  onError: (_) {},
                );
              }
            }
            if (threads.isEmpty) emitTotal();
          },
          onError: (_) {},
        );
      },
      onCancel: () {
        parentSub?.cancel();
        for (final s in subs.values) {
          s.cancel();
        }
        subs.clear();
        counts.clear();
      },
    );

    return controller.stream;
  }

  /// Stream total unread incoming messages across Market or Friend direct chats.
  Stream<int> streamTotalUnreadDirectChatsCount(
    String uid, {
    required bool isMarket,
  }) {
    final threadsStream = _directChatsCol
        .where('memberUids', arrayContains: uid)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => DirectChatThread.fromDoc(doc))
              .where(
                (chat) => isMarket
                    ? chat.id.startsWith('mkt_')
                    : (!chat.id.startsWith('mkt_') && !chat.isHiddenFor(uid)),
              )
              .toList(),
        );
    return _streamSummedUnreadForThreads(threadsStream, uid);
  }

  /// Stream total unread incoming messages for a specific Market item.
  Stream<int> streamUnreadForMarketItem({
    required String itemId,
    required String uid,
  }) {
    return _streamSummedUnreadForThreads(
      streamMarketChatsForItem(itemId: itemId, uid: uid),
      uid,
    );
  }

  /// Block or unblock a friend in 1-on-1 direct chat
  Future<void> toggleBlockDirectChat({
    required String chatId,
    required String currentUid,
    required bool block,
  }) async {
    await _directChatsCol.doc(chatId).update({
      'blockedByUids': block
          ? FieldValue.arrayUnion([currentUid])
          : FieldValue.arrayRemove([currentUid]),
    });
  }

  /// Stream a single direct chat thread (for real-time block/unfriend status)
  Stream<DirectChatThread?> streamDirectChatThread(String chatId) {
    return _directChatsCol.doc(chatId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return DirectChatThread.fromDoc(doc);
    });
  }

  /// Unfriend a user: remove friendship for BOTH users and delete request docs
  Future<void> unfriendDirectChat({
    required String chatId,
    required String currentUid,
    required String otherUid,
  }) async {
    final uidsToHide = <String>[
      currentUid,
      if (otherUid.isNotEmpty) otherUid,
    ];
    await _directChatsCol.doc(chatId).update({
      'hiddenForUids': FieldValue.arrayUnion(uidsToHide),
    });

    if (otherUid.isEmpty) return;
    try {
      final outgoing = await _friendRequestsCol
          .where('fromUid', isEqualTo: currentUid)
          .where('toUid', isEqualTo: otherUid)
          .get();
      for (final doc in outgoing.docs) {
        await doc.reference.delete();
      }
      final incoming = await _friendRequestsCol
          .where('fromUid', isEqualTo: otherUid)
          .where('toUid', isEqualTo: currentUid)
          .get();
      for (final doc in incoming.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      debugPrint('⚠️ Error removing friend request docs on unfriend: $e');
    }
  }

  /// Stream messages in a 1-on-1 chat (includes metadata changes for offline pending clock -> 1-tick transition)
  Stream<List<DirectMessage>> streamDirectMessages(String chatId) {
    return _directChatsCol
        .doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true)
        .map((snapshot) =>
            snapshot.docs.map((doc) => DirectMessage.fromDoc(doc)).toList());
  }

  /// Send a direct message
  /// Upload image or video for a 1-on-1 direct chat
  Future<String> uploadDirectChatMedia({
    required String chatId,
    required File file,
    required String mediaType, // 'image' or 'video'
    void Function(double progress)? onProgress,
  }) async {
    final ext = mediaType == 'video' ? 'mp4' : 'jpg';
    final contentType = mediaType == 'video' ? 'video/mp4' : 'image/jpeg';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    final ref = _storage
        .ref()
        .child('community_direct_chats')
        .child(chatId)
        .child(fileName);
    final UploadTask task;
    if (mediaType == 'image') {
      final bytes = await ImageCompressor.compressFileToMax2Mb(file);
      task = ref.putData(bytes, SettableMetadata(contentType: contentType));
    } else {
      task = ref.putFile(file, SettableMetadata(contentType: contentType));
    }
    if (onProgress != null) {
      task.snapshotEvents.listen((snap) {
        if (snap.totalBytes > 0) {
          onProgress(snap.bytesTransferred / snap.totalBytes);
        }
      });
    }
    final snapshot = await task;
    return await snapshot.ref.getDownloadURL();
  }

  Future<void> sendDirectMessage({
    required String chatId,
    required String senderUid,
    required String text,
    String? recipientUid,
    String? senderName,
    String? senderGender,
    String? senderAvatar,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? mediaUrl,
    String? mediaType,
  }) async {
    final trimmedText = text.trim();
    final hasMedia = mediaUrl != null && mediaUrl.isNotEmpty;
    if (trimmedText.isEmpty && !hasMedia) return;

    // Prevent sending if either user has blocked the chat
    try {
      final chatSnap = await _directChatsCol.doc(chatId).get();
      if (chatSnap.exists) {
        final data = chatSnap.data() as Map<String, dynamic>?;
        final blockedBy = List<String>.from(data?['blockedByUids'] ?? const []);
        if (blockedBy.isNotEmpty) {
          throw Exception('Messaging is disabled because this chat is blocked.');
        }
      }
    } catch (e) {
      if (e.toString().contains('blocked')) rethrow;
    }

    final batch = _firestore.batch();

    final msgRef =
        _directChatsCol.doc(chatId).collection('messages').doc();
    final msgData = <String, dynamic>{
      'senderUid': senderUid,
      'text': trimmedText,
      'timestamp': FieldValue.serverTimestamp(),
      'isDelivered': false,
      'isRead': false,
    };
    if (replyToId != null) msgData['replyToId'] = replyToId;
    if (replyToText != null) msgData['replyToText'] = replyToText;
    if (replyToSender != null) msgData['replyToSender'] = replyToSender;
    if (hasMedia) {
      msgData['mediaUrl'] = mediaUrl;
      msgData['mediaType'] = mediaType ?? 'image';
    }

    batch.set(msgRef, msgData);

    final previewText = trimmedText.isNotEmpty
        ? trimmedText
        : (mediaType == 'video' ? '🎥 Video' : '📷 Photo');

    final chatRef = _directChatsCol.doc(chatId);
    batch.update(chatRef, {
      'lastMessage': previewText,
      'lastMessageTime': FieldValue.serverTimestamp(),
      'lastSenderUid': senderUid,
    });

    // Write notification for the recipient
    String? targetUid = recipientUid;
    if (targetUid == null || targetUid.isEmpty) {
      final parts = chatId.split('_');
      if (parts.length == 2) {
        targetUid = parts[0] == senderUid ? parts[1] : parts[0];
      } else {
        final chatSnap = await _directChatsCol.doc(chatId).get();
        final members = List<String>.from(
          (chatSnap.data() as Map<String, dynamic>?)?['memberUids'] ?? const [],
        );
        targetUid = members.firstWhere(
          (id) => id != senderUid,
          orElse: () => '',
        );
      }
    }

    if (targetUid.isNotEmpty && targetUid != senderUid) {
      final notifRef = _firestore.collection('notifications').doc();
      batch.set(notifRef, {
        'userId': targetUid,
        'roomId': 'community',
        'type': 'direct_chat',
        'title': '💬 ${senderName?.isNotEmpty == true ? senderName : 'New message'}',
        'message': previewText,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
        'chatId': chatId,
        'senderUid': senderUid,
        'senderName': senderName ?? 'Roomie',
        'senderGender': senderGender ?? 'unspecified',
        'senderAvatar': senderAvatar,
      });
    }

    await _awaitOfflineFirst(batch.commit());
  }

  /// Mark incoming direct messages as read (turns ticks blue for sender)
  Future<void> markDirectMessagesAsRead({
    required String chatId,
    required List<String> messageIds,
  }) async {
    if (messageIds.isEmpty) return;
    try {
      final batch = _firestore.batch();
      final messagesCol = _directChatsCol.doc(chatId).collection('messages');
      for (final id in messageIds) {
        batch.update(messagesCol.doc(id), {
          'isRead': true,
          'isDelivered': true,
        });
      }
      await _awaitOfflineFirst(batch.commit());
    } catch (e) {
      debugPrint('Error marking direct messages as read: $e');
    }
  }

  /// Mark incoming undelivered messages in a chat as delivered (2 grey ticks for sender)
  Future<void> markIncomingChatDelivered({
    required String chatId,
    required String currentUid,
  }) async {
    try {
      final messagesCol = _directChatsCol.doc(chatId).collection('messages');
      final snap =
          await messagesCol.where('isDelivered', isEqualTo: false).get();
      final toMark = snap.docs.where((doc) {
        final data = doc.data() as Map<String, dynamic>?;
        return data?['senderUid'] != currentUid;
      }).toList();
      if (toMark.isEmpty) return;
      final batch = _firestore.batch();
      for (final doc in toMark) {
        batch.update(doc.reference, {'isDelivered': true});
      }
      await _awaitOfflineFirst(batch.commit());
    } catch (e) {
      debugPrint('Error marking messages delivered: $e');
    }
  }

  /// Delete a direct message for everyone
  Future<void> deleteDirectMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    await _directChatsCol
        .doc(chatId)
        .collection('messages')
        .doc(messageId)
        .delete();
  }

  // ==========================================
  // 👑 ROLES & PERMISSIONS MANAGEMENT
  // ==========================================

  /// Get live stream of a user's community profile
  Stream<CommunityProfile?> streamProfile(String uid) {
    return _profilesCol.doc(uid).snapshots().map((doc) {
      if (!doc.exists) return null;
      return CommunityProfile.fromDoc(doc);
    });
  }

  /// Real-time map of UID -> current staff role ('creator', 'admin', 'moderator')
  /// so message badges and action sheets always reflect live roles.
  Stream<Map<String, String>> streamStaffRoles() {
    return _profilesCol
        .where('role', whereIn: ['creator', 'admin', 'moderator'])
        .snapshots()
        .map((snapshot) {
      final map = <String, String>{};
      for (final doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>?;
        map[doc.id] = (data?['role'] ?? 'user').toString();
      }
      return map;
    });
  }

  /// Change a user's role (Developer can set Admin/Mod/User; Admin can only set Mod/User on non-staff/mods).
  /// Nobody can assign the Developer ('creator') role or change a Developer's role.
  Future<void> setUserRole({
    required String targetUid,
    required String newRole,
    required String operatorUid,
    required CommunityRole operatorRole,
  }) async {
    final normalizedNewRole = newRole.toLowerCase().trim();
    if (normalizedNewRole == 'creator') {
      throw Exception('Nobody can assign the Developer role.');
    }
    if (targetUid == operatorUid) {
      throw Exception('You cannot change your own role.');
    }
    if (normalizedNewRole != 'admin' &&
        normalizedNewRole != 'moderator' &&
        normalizedNewRole != 'user') {
      throw Exception('Invalid role specified.');
    }

    final targetDoc = await _profilesCol.doc(targetUid).get();
    final targetData = targetDoc.data() as Map<String, dynamic>?;
    final targetCurrentRole = parseCommunityRole(targetData?['role'] as String?);

    if (targetCurrentRole == CommunityRole.creator) {
      throw Exception('Developer role cannot be changed.');
    }

    if (operatorRole == CommunityRole.creator) {
      await _profilesCol.doc(targetUid).update({'role': normalizedNewRole});
    } else if (operatorRole == CommunityRole.admin) {
      if (targetCurrentRole == CommunityRole.admin) {
        throw Exception('Admins cannot change another Admin\'s role.');
      }
      if (normalizedNewRole == 'admin') {
        throw Exception(
            'Admins cannot promote users to Admin. Only Developer can.');
      }
      await _profilesCol.doc(targetUid).update({'role': normalizedNewRole});
    } else {
      throw Exception('Moderators and members cannot change user roles.');
    }
  }

  /// Restore a suspended moderator/admin (Creator only)
  Future<void> restoreModeratorPrivilege(String targetUid) async {
    await _profilesCol.doc(targetUid).update({
      'moderationSuspended': false,
    });
  }

  // ==========================================
  // ⛔ CHAT BLOCKS & APPEALS (WITH SLA AUTO-UNBLOCK)
  // ==========================================

  /// Stream current active block for a user (if any)
  Stream<CommunityBlock?> streamActiveBlockForUser(String uid) {
    return _blocksCol
        .where('blockedUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      for (final doc in snapshot.docs) {
        final block = CommunityBlock.fromDoc(doc);
        if (block.isActive) {
          // Check SLA expiration: If moderator/admin didn't reply in time, auto-unblock
          if (block.hasSlaExpired) {
            unblockDueToSla(block);
            continue;
          }
          return block;
        }
      }
      return null;
    });
  }

  /// Block a user from public chat
  Future<void> blockUser({
    required String blockedUid,
    required String blockedName,
    required String blockedByUid,
    required String blockedByName,
    required CommunityRole blockedByRole,
    required String reason,
    required int durationMinutes,
  }) async {
    if (blockedUid == blockedByUid) {
      throw Exception('You cannot block yourself.');
    }
    if (reason.trim().isEmpty) {
      throw Exception('A reason is mandatory to block a user.');
    }

    // Enforce strict role hierarchy before creating block
    final targetDoc = await _profilesCol.doc(blockedUid).get();
    final targetData = targetDoc.data() as Map<String, dynamic>?;
    final targetRole = parseCommunityRole(
      targetData?['role'] as String?,
      email: targetData?['email'] as String?,
    );
    if (!blockedByRole.canBlockRole(targetRole)) {
      throw Exception(
        '${blockedByRole.displayName} cannot block a ${targetRole.displayName}.',
      );
    }

    final now = DateTime.now();
    final DateTime? expiresAt = durationMinutes == -1
        ? null
        : now.add(Duration(minutes: durationMinutes));

    await _blocksCol.add({
      'blockedUid': blockedUid,
      'blockedName': blockedName,
      'blockedByUid': blockedByUid,
      'blockedByName': blockedByName,
      'blockedByRole': blockedByRole.name,
      'reason': reason.trim(),
      'durationMinutes': durationMinutes,
      'blockedAt': Timestamp.fromDate(now),
      if (expiresAt != null) 'expiresAt': Timestamp.fromDate(expiresAt),
      'status': 'active',
      'appealDecision': 'none',
    });
  }

  /// Submit an appeal for a block
  Future<void> submitAppeal({
    required String blockId,
    required String appealText,
  }) async {
    if (appealText.trim().isEmpty) return;
    await _blocksCol.doc(blockId).update({
      'appealText': appealText.trim(),
      'appealSubmittedAt': FieldValue.serverTimestamp(),
      'status': 'appealed',
      'appealDecision': 'pending',
    });
  }

  /// Review an appeal (respecting blocker role hierarchy)
  Future<void> reviewAppeal({
    required String blockId,
    required String reviewerUid,
    required String reviewerName,
    required CommunityRole reviewerRole,
    required bool accept,
    String? reply,
  }) async {
    final blockDoc = await _blocksCol.doc(blockId).get();
    if (blockDoc.exists) {
      final block = CommunityBlock.fromDoc(blockDoc);
      final blockerRole = parseCommunityRole(block.blockedByRole);
      if (reviewerRole != CommunityRole.creator &&
          (block.blockedUid == reviewerUid ||
              !reviewerRole.canUnblockBlockBy(blockerRole))) {
        throw Exception('You do not have permission to review this appeal.');
      }
    }

    await _blocksCol.doc(blockId).update({
      'status': accept ? 'unblocked' : 'active',
      'appealDecision': accept ? 'accepted' : 'rejected',
      'appealReply':
          reply?.trim() ?? (accept ? 'Appeal accepted.' : 'Appeal rejected.'),
      'appealRepliedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Auto-unblock when Moderator (1h) or Admin (3h) fails to reply to appeal.
  /// Developer (creator) blocks NEVER auto-unblock via SLA and developer is never suspended.
  Future<void> unblockDueToSla(CommunityBlock block) async {
    final blockerRole = parseCommunityRole(block.blockedByRole);
    if (blockerRole == CommunityRole.creator) {
      return;
    }
    try {
      await _blocksCol.doc(block.id).update({
        'status': 'expired',
        'appealDecision': 'auto_accepted_sla',
        'appealReply':
            'Auto-unblocked: Moderator/Admin did not respond within the mandatory time limit.',
      });
      // Suspend that moderator/admin from moderating!
      await _profilesCol.doc(block.blockedByUid).update({
        'moderationSuspended': true,
      });
    } catch (e) {
      debugPrint('Error enforcing SLA unblock: $e');
    }
  }

  /// Manually unblock a user (respecting blocker role hierarchy)
  Future<void> unblockUser(
    String blockId, {
    required CommunityRole unblockerRole,
    required String unblockerUid,
  }) async {
    final blockDoc = await _blocksCol.doc(blockId).get();
    if (blockDoc.exists) {
      final block = CommunityBlock.fromDoc(blockDoc);
      final blockerRole = parseCommunityRole(block.blockedByRole);
      if (unblockerRole != CommunityRole.creator &&
          (block.blockedUid == unblockerUid ||
              !unblockerRole.canUnblockBlockBy(blockerRole))) {
        throw Exception('You do not have permission to unblock this user.');
      }
    }

    await _blocksCol.doc(blockId).update({
      'status': 'unblocked',
      'appealDecision': 'unblocked_by_staff',
    });
  }

  /// Stream all active blocks & appeals for Staff
  Stream<List<CommunityBlock>> streamStaffBlocks() {
    return _blocksCol
        .orderBy('blockedAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => CommunityBlock.fromDoc(doc)).toList());
  }

  // ==========================================
  // ⚔️ MODERATOR APPLICATIONS
  // ==========================================

  /// Stream the latest moderator application submitted by this user
  Stream<ModApplication?> streamUserModApplication(String uid) {
    return _modApplicationsCol
        .where('applicantUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) return null;
      final list = snapshot.docs
          .map((doc) => ModApplication.fromDoc(doc))
          .toList();
      list.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
      return list.first;
    });
  }

  /// Submit an application to become a moderator
  Future<void> applyForModerator({
    required String applicantUid,
    required String applicantName,
    required String applicantGender,
    String? applicantAvatar,
    String? applicantEmail,
    required String reason,
    required String experience,
  }) async {
    final existing = await _modApplicationsCol
        .where('applicantUid', isEqualTo: applicantUid)
        .where('status', isEqualTo: 'pending')
        .get();
    if (existing.docs.isNotEmpty) {
      throw Exception(
          'You already have a pending moderator application under review.');
    }

    await _modApplicationsCol.add({
      'applicantUid': applicantUid,
      'applicantName': applicantName,
      'applicantGender': applicantGender,
      'applicantAvatar': applicantAvatar,
      'applicantEmail': applicantEmail,
      'reason': reason.trim(),
      'experience': experience.trim(),
      'submittedAt': FieldValue.serverTimestamp(),
      'status': 'pending',
    });
  }

  /// Stream pending moderator applications for Admin / Creator review
  Stream<List<ModApplication>> streamPendingModApplications() {
    return _modApplicationsCol
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => ModApplication.fromDoc(doc)).toList());
  }

  /// Review moderator application
  Future<void> reviewModApplication({
    required String applicationId,
    required String targetUid,
    required bool accept,
    required String reviewerUid,
    required String reviewerName,
  }) async {
    final batch = _firestore.batch();
    final appRef = _modApplicationsCol.doc(applicationId);
    batch.update(appRef, {
      'status': accept ? 'accepted' : 'rejected',
      'reviewedByUid': reviewerUid,
      'reviewedByName': reviewerName,
      'reviewedAt': FieldValue.serverTimestamp(),
    });

    if (accept) {
      final profileRef = _profilesCol.doc(targetUid);
      batch.update(profileRef, {'role': 'moderator'});
    }

    await batch.commit();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Predicts an expense category from a product name using:
/// 1. Room-specific manual overrides (`rooms/{roomId}/category_overrides` + local cache)
/// 2. Global AI memory (`product_categories` + local cache) & built-in keywords
/// 3. Optional Firebase AI Logic (Gemini) fallback — ONLY AI results are saved to
///    global `product_categories`, while manual user changes are saved per-room.
class CategoryPredictor {
  CategoryPredictor._();

  static const List<String> categories = [
    'Food',
    'Snacks',
    'Groceries',
    'Utilities',
    'Rent',
    'Transport',
    'Health',
    'Shopping',
    'Electronics',
    'Maintenance',
    'Stationery',
    'Fitness',
    'Trips',
    'Entertainment',
    'Cleaning',
    'Other',
  ];

  static const String _globalPrefsKey = 'category_predictor_learned_v1';
  static const String _globalSyncMillisKey = 'category_predictor_sync_ms_v1';
  static const String _dailyUsageKey = 'category_predictor_ai_daily_v1';
  static const String _globalCollection = 'product_categories';
  static const String _roomOverridesSubcollection = 'category_overrides';
  static const int _maxAiCallsPerDay = 30;
  static int get _effectiveDailyCap => kDebugMode ? 100 : _maxAiCallsPerDay;
  static const Duration _aiCooldown = Duration(seconds: 1);

  static Map<String, String>? _globalCache;
  static final Map<String, Map<String, String>> _roomOverridesCache = {};
  static bool _globalSyncedThisSession = false;
  static final Set<String> _syncedRoomsThisSession = {};
  static final Map<String, String> _sessionAiCache = {};
  static final Map<String, Future<String>> _inFlight = {};
  static DateTime? _lastAiCallAt;

  static final Map<String, List<String>> _keywordMap = {
    'Food': [
      'biryani',
      'lunch',
      'dinner',
      'breakfast',
      'meal',
      'thali',
      'roti',
      'paratha',
      'dosa',
      'idli',
      'zomato',
      'swiggy',
      'restaurant',
      'hotel',
      'tiffin',
      'food',
      'eat',
      'chicken',
      'mutton',
      'fish',
      'paneer',
      'khana',
      'nashta',
      'poha',
      'upma',
      'chole',
      'rajma',
      'kadai',
    ],
    'Snacks': [
      'pizza',
      'burger',
      'roll',
      'rolls',
      'kathi roll',
      'frankie',
      'shawarma',
      'momos',
      'samosa',
      'kachori',
      'pakora',
      'chaat',
      'panipuri',
      'golgappa',
      'vada pav',
      'pav bhaji',
      'sandwich',
      'fries',
      'french fries',
      'noodles',
      'maggi',
      'pasta',
      'nuggets',
      'snack',
      'snacks',
      'chai',
      'tea',
      'coffee',
      'cold coffee',
      'cafe',
      'juice',
      'lassi',
      'shake',
      'ice cream',
      'cake',
      'pastry',
      'donut',
      'mithai',
      'sweets',
      'chips',
      'namkeen',
      'kurkure',
      'fast food',
    ],
    'Groceries': [
      'milk',
      'doodh',
      'bread',
      'egg',
      'eggs',
      'anda',
      'ande',
      'rice',
      'chawal',
      'atta',
      'flour',
      'maida',
      'besan',
      'suji',
      'dal',
      'lentils',
      'oil',
      'tel',
      'ghee',
      'butter',
      'makhan',
      'curd',
      'dahi',
      'paneer',
      'sugar',
      'cheeni',
      'salt',
      'namak',
      'spice',
      'masala',
      'haldi',
      'mirch',
      'jeera',
      'onion',
      'pyaz',
      'potato',
      'aloo',
      'tomato',
      'tamatar',
      'vegetable',
      'vegetables',
      'veggies',
      'sabzi',
      'bhaji',
      'fruit',
      'fruits',
      'fal',
      'apple',
      'banana',
      'kela',
      'mango',
      'aam',
      'papaya',
      'papeeta',
      'grocery',
      'groceries',
      'kirana',
      'ration',
      'blinkit',
      'zepto',
      'instamart',
      'bigbasket',
      'dmart',
      'supermarket',
      'biscuit',
      'biscuits',
      'chips',
      'water bottle',
      'water',
      'pani',
      'paani',
      'mineral water',
      'bisleri',
    ],
    'Utilities': [
      'electricity',
      'electric',
      'power',
      'bijli',
      'light bill',
      'wifi',
      'internet',
      'broadband',
      'fiber',
      'jiofiber',
      'airtel',
      'recharge',
      'mobile bill',
      'gas',
      'cylinder',
      'lpg',
      'piped gas',
      'water bill',
      'pani bill',
      'bill',
      'utility',
      'utilities',
      'dth',
      'cable',
      'inverter',
    ],
    'Rent': [
      'rent',
      'kiraya',
      'room rent',
      'house rent',
      'flat rent',
      'pg',
      'hostel',
      'deposit',
      'security deposit',
      'maintenance',
      'society',
      'brokerage',
      'lease',
    ],
    'Transport': [
      'uber',
      'ola',
      'rapido',
      'auto',
      'rickshaw',
      'cab',
      'taxi',
      'bus',
      'metro',
      'train',
      'ticket',
      'flight',
      'petrol',
      'diesel',
      'fuel',
      'cng',
      'parking',
      'toll',
      'bike',
      'scooter',
      'travel',
      'commute',
      'fare',
      'kiraya auto',
      'bhada',
    ],
    'Health': [
      'medicine',
      'dawa',
      'dawai',
      'tablet',
      'syrup',
      'paracetamol',
      'dolo',
      'crocin',
      'pharmacy',
      'medical',
      'doctor',
      'clinic',
      'hospital',
      'checkup',
      'blood test',
      'bandage',
      'first aid',
      'dettol',
      'ors',
      'vitamin',
      'gym',
      'protein',
    ],
    'Shopping': [
      'clothes',
      'kapde',
      'shirt',
      'tshirt',
      'jeans',
      'shoes',
      'chappal',
      'slipper',
      'sandal',
      'bag',
      'backpack',
      'watch',
      'perfume',
      'deo',
      'cream',
      'lotion',
      'amazon',
      'flipkart',
      'myntra',
      'meesho',
      'shopping',
      'gift',
      'bedsheet',
      'pillow',
      'towel',
      'curtain',
      'umbrella',
    ],
    'Electronics': [
      'laptop',
      'phone',
      'mobile',
      'charger',
      'cable',
      'adapter',
      'earphone',
      'earphones',
      'headphone',
      'headphones',
      'airpods',
      'powerbank',
      'mouse',
      'keyboard',
      'pendrive',
      'ssd',
      'router',
      'extension board',
      'bulb',
      'led',
      'fan',
      'cooler',
      'heater',
      'kettle',
      'iron',
      'mixer',
      'fridge',
      'tv',
      'speaker',
      'battery',
    ],
    'Maintenance': [
      'repair',
      'plumber',
      'electrician',
      'carpenter',
      'painter',
      'ac service',
      'ro service',
      'filter',
      'key',
      'lock',
      'tala',
      'paint',
      'hardware',
      'pipe',
      'tap',
      'nal',
      'switch',
      'socket',
      'wiring',
      'furniture',
      'mattress',
      'pest control',
    ],
    'Stationery': [
      'book',
      'books',
      'kitab',
      'notebook',
      'copy',
      'register',
      'pen',
      'pencil',
      'stationery',
      'xerox',
      'photocopy',
      'printout',
      'printing',
      'tuition',
      'coaching',
      'course',
      'udemy',
      'coursera',
      'exam',
      'exam fee',
      'college fee',
      'library',
      'assignment',
      'notes',
      'office',
      'coworking',
      'desk',
      'chair',
      'ergonomic',
      'id card',
      'badge',
      'courier',
      'post',
      'stamps',
      'folder',
      'file',
      'whiteboard',
      'marker',
      'webcam',
      'mic',
      'workstation',
    ],
    'Fitness': [
      'gym',
      'fitness',
      'membership',
      'protein',
      'protien',
      'whey',
      'creatine',
      'supplement',
      'yoga',
      'badminton',
      'cricket',
      'football',
      'turf',
      'sports',
      'swimming',
      'dumbbell',
    ],
    'Trips': [
      'trip',
      'travel',
      'vacation',
      'holiday',
      'tour',
      'flight',
      'irctc',
      'redbus',
      'makemytrip',
      'goibibo',
      'oyo',
      'hotel booking',
      'stay',
      'trek',
      'camping',
      'outing',
      'picnic',
    ],
    'Entertainment': [
      'movie',
      'cinema',
      'pvr',
      'inox',
      'bookmyshow',
      'netflix',
      'prime',
      'hotstar',
      'spotify',
      'youtube',
      'subscription',
      'game',
      'gaming',
      'bowling',
      'party',
      'concert',
      'outing',
      'picnic',
      'trip',
      'park',
    ],
    'Cleaning': [
      'broom',
      'mop',
      'pocha',
      'jhadu',
      'detergent',
      'surf',
      'tide',
      'ariel',
      'vim',
      'dishwash',
      'bartan',
      'harpic',
      'lizol',
      'phenyl',
      'sanitizer',
      'soap',
      'sabun',
      'handwash',
      'shampoo',
      'toothpaste',
      'manjan',
      'brush',
      'toilet paper',
      'tissue',
      'garbage bag',
      'kachra',
      'dustbin',
      'cleaner',
      'cleaning',
      'safai',
      'laundry',
      'dhobi',
      'maid',
      'kaamwali',
      'wash',
    ],
  };

  static String _normalize(String input) {
    return input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Converts a normalized product name into a safe Firestore document ID.
  /// Falls back to base64url encoding for non-ASCII scripts (e.g., Hindi Devanagari).
  static String _toDocId(String normalized) {
    final cleaned = normalized
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.length >= 2) {
      return cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
    }
    final encoded = base64Url.encode(utf8.encode(normalized)).replaceAll('=', '');
    return encoded.length > 100 ? encoded.substring(0, 100) : encoded;
  }

  static String _roomPrefsKey(String roomId) =>
      'category_predictor_room_${roomId}_v1';

  static String _roomSyncMillisKey(String roomId) =>
      'category_predictor_room_sync_${roomId}_v1';

  /// Loads persisted global AI cache and optional room-level overrides into memory,
  /// and incrementally syncs new entries from Firestore in the background.
  static Future<void> warmUp({String? roomId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (_globalCache == null) {
        final raw = prefs.getString(_globalPrefsKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          _globalCache = decoded.map((k, v) => MapEntry(k, v.toString()));
        } else {
          _globalCache = {};
        }
      }

      if (roomId != null && !_roomOverridesCache.containsKey(roomId)) {
        final roomRaw = prefs.getString(_roomPrefsKey(roomId));
        if (roomRaw != null && roomRaw.isNotEmpty) {
          final decoded = jsonDecode(roomRaw) as Map<String, dynamic>;
          _roomOverridesCache[roomId] =
              decoded.map((k, v) => MapEntry(k, v.toString()));
        } else {
          _roomOverridesCache[roomId] = {};
        }
      }
    } catch (_) {
      _globalCache ??= {};
      if (roomId != null) {
        _roomOverridesCache.putIfAbsent(roomId, () => {});
      }
    }

    if (FirebaseAuth.instance.currentUser != null) {
      if (!_globalSyncedThisSession) {
        _globalSyncedThisSession = true;
        unawaited(_syncGlobalAiDatabase());
      }
      if (roomId != null && !_syncedRoomsThisSession.contains(roomId)) {
        _syncedRoomsThisSession.add(roomId);
        unawaited(_syncRoomOverrides(roomId));
      }
    }
  }

  static Future<void> _syncGlobalAiDatabase() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncMs = prefs.getInt(_globalSyncMillisKey) ?? 0;

      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection(_globalCollection)
          .orderBy('updatedAt', descending: false)
          .limit(500);

      if (lastSyncMs > 0) {
        query = query.where(
          'updatedAt',
          isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(lastSyncMs),
        );
      }

      final snap = await query.get().timeout(const Duration(seconds: 5));
      if (snap.docs.isEmpty) return;

      _globalCache ??= {};
      int maxMs = lastSyncMs;
      bool updated = false;

      for (final doc in snap.docs) {
        final data = doc.data();
        final name = (data['name'] as String?)?.trim().toLowerCase();
        final category = data['category'] as String?;
        final ts = data['updatedAt'] as Timestamp?;
        if (ts != null && ts.millisecondsSinceEpoch > maxMs) {
          maxMs = ts.millisecondsSinceEpoch;
        }
        if (name != null &&
            name.isNotEmpty &&
            category != null &&
            categories.contains(category) &&
            category != 'Other') {
          if (_globalCache![name] != category) {
            _globalCache![name] = category;
            updated = true;
          }
        }
      }

      if (updated) {
        await prefs.setString(_globalPrefsKey, jsonEncode(_globalCache));
      }
      if (maxMs > lastSyncMs) {
        await prefs.setInt(_globalSyncMillisKey, maxMs);
      }
    } catch (_) {
      _globalSyncedThisSession = false;
    }
  }

  static Future<void> _syncRoomOverrides(String roomId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncMs = prefs.getInt(_roomSyncMillisKey(roomId)) ?? 0;

      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomId)
          .collection(_roomOverridesSubcollection)
          .orderBy('updatedAt', descending: false)
          .limit(300);

      if (lastSyncMs > 0) {
        query = query.where(
          'updatedAt',
          isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(lastSyncMs),
        );
      }

      final snap = await query.get().timeout(const Duration(seconds: 5));
      if (snap.docs.isEmpty) return;

      final roomMap = _roomOverridesCache.putIfAbsent(roomId, () => {});
      int maxMs = lastSyncMs;
      bool updated = false;

      for (final doc in snap.docs) {
        final data = doc.data();
        final name = (data['name'] as String?)?.trim().toLowerCase();
        final category = data['category'] as String?;
        final ts = data['updatedAt'] as Timestamp?;
        if (ts != null && ts.millisecondsSinceEpoch > maxMs) {
          maxMs = ts.millisecondsSinceEpoch;
        }
        if (name != null &&
            name.isNotEmpty &&
            category != null &&
            categories.contains(category) &&
            category != 'Other') {
          if (roomMap[name] != category) {
            roomMap[name] = category;
            updated = true;
          }
        }
      }

      if (updated) {
        await prefs.setString(_roomPrefsKey(roomId), jsonEncode(roomMap));
      }
      if (maxMs > lastSyncMs) {
        await prefs.setInt(_roomSyncMillisKey(roomId), maxMs);
      }
    } catch (_) {
      _syncedRoomsThisSession.remove(roomId);
    }
  }

  static Future<void> _saveGlobalLocal(
    String normalized,
    String category,
  ) async {
    if (normalized.isEmpty ||
        !categories.contains(category) ||
        category == 'Other') {
      return;
    }
    await warmUp();
    _globalCache![normalized] = category;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_globalPrefsKey, jsonEncode(_globalCache));
    } catch (_) {
      // Ignore persistence errors
    }
  }

  /// Saves an AI-classified mapping to global `product_categories` (only if absent).
  /// Manual user overrides NEVER call this — they stay scoped to the room.
  static Future<void> _saveAiToGlobalDatabase(
    String normalized,
    String category,
  ) async {
    if (normalized.length < 2 ||
        normalized.length > 60 ||
        !categories.contains(category) ||
        category == 'Other') {
      return;
    }
    if (FirebaseAuth.instance.currentUser == null) return;

    final docId = _toDocId(normalized);
    if (docId.length < 2) return;

    try {
      final docRef = FirebaseFirestore.instance
          .collection(_globalCollection)
          .doc(docId);
      final existing = await docRef.get().timeout(const Duration(seconds: 3));
      if (!existing.exists) {
        await docRef.set({
          'name': normalized,
          'category': category,
          'source': 'ai',
          'updatedAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
        debugPrint('CategoryPredictor saved "$normalized" -> "$category" to Firestore');
      }
    } catch (e) {
      debugPrint('CategoryPredictor Firestore save error for "$normalized": $e');
      // Offline or rules not deployed yet: fail silently
    }
  }

  /// Saves a user's manual category change to THAT room's memory (`rooms/{roomId}/category_overrides`)
  /// and local room cache, so all members in that room get it without affecting other rooms.
  static Future<void> learnManualOverride({
    required String roomId,
    required String productName,
    required String category,
  }) async {
    final normalized = _normalize(productName);
    if (normalized.length < 2 ||
        normalized.length > 60 ||
        !categories.contains(category) ||
        category == 'Other') {
      return;
    }

    await warmUp(roomId: roomId);
    final roomMap = _roomOverridesCache.putIfAbsent(roomId, () => {});
    roomMap[normalized] = category;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_roomPrefsKey(roomId), jsonEncode(roomMap));
    } catch (_) {
      // Ignore persistence errors
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final docId = _toDocId(normalized);
    if (docId.length < 2) return;

    try {
      await FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomId)
          .collection(_roomOverridesSubcollection)
          .doc(docId)
          .set({
            'name': normalized,
            'category': category,
            'updatedBy': uid,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Offline or rules not deployed yet: fail silently
    }
  }

  static Future<String?> _fetchRoomOverrideFromDb(
    String roomId,
    String normalized,
  ) async {
    if (FirebaseAuth.instance.currentUser == null) return null;
    final docId = _toDocId(normalized);
    if (docId.length < 2) return null;

    try {
      final snap = await FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomId)
          .collection(_roomOverridesSubcollection)
          .doc(docId)
          .get()
          .timeout(const Duration(seconds: 3));
      if (snap.exists) {
        final cat = snap.data()?['category'] as String?;
        if (cat != null && categories.contains(cat) && cat != 'Other') {
          return cat;
        }
      }
    } catch (_) {
      // Ignore offline/rules errors
    }
    return null;
  }

  static Future<String?> _fetchFromGlobalDatabase(String normalized) async {
    if (FirebaseAuth.instance.currentUser == null) return null;
    final docId = _toDocId(normalized);
    if (docId.length < 2) return null;

    try {
      final snap = await FirebaseFirestore.instance
          .collection(_globalCollection)
          .doc(docId)
          .get()
          .timeout(const Duration(seconds: 3));
      if (snap.exists) {
        final cat = snap.data()?['category'] as String?;
        if (cat != null && categories.contains(cat) && cat != 'Other') {
          debugPrint('CategoryPredictor Firestore DB hit for "$normalized" -> "$cat"');
          return cat;
        }
      }
    } catch (e) {
      debugPrint('CategoryPredictor Firestore read error for "$normalized": $e');
      // Offline or rules not deployed yet: fall through to AI
    }
    return null;
  }

  /// Instant synchronous prediction:
  /// 1. Room-level manual override (if `roomId` provided)
  /// 2. Global AI cache (`SharedPreferences`)
  /// 3. Built-in English/Hinglish keywords
  static String predictLocal(String productName, {String? roomId}) {
    final normalized = _normalize(productName);
    if (normalized.length < 2) return 'Other';

    if (roomId != null) {
      final roomOverride = _roomOverridesCache[roomId]?[normalized];
      if (roomOverride != null && categories.contains(roomOverride)) {
        return roomOverride;
      }
    }

    final globalLearned = _globalCache?[normalized];
    if (globalLearned != null && categories.contains(globalLearned)) {
      return globalLearned;
    }

    for (final entry in _keywordMap.entries) {
      for (final keyword in entry.value) {
        final pattern = RegExp('\\b${RegExp.escape(keyword)}\\b');
        if (pattern.hasMatch(normalized)) {
          return entry.key;
        }
      }
    }

    return 'Other';
  }

  static Future<bool> _canCallAi() async {
    if (FirebaseAuth.instance.currentUser == null) return false;
    final now = DateTime.now();
    if (_lastAiCallAt != null && now.difference(_lastAiCallAt!) < _aiCooldown) {
      return false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = '${now.year}-${now.month}-${now.day}';
      final raw = prefs.getString(_dailyUsageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (decoded['date'] == today &&
            (decoded['count'] as int? ?? 0) >= _effectiveDailyCap) {
          debugPrint(
            'CategoryPredictor: daily AI limit ($_effectiveDailyCap/day) reached',
          );
          return false;
        }
      }
    } catch (_) {
      // Allow if prefs read fails
    }
    return true;
  }

  static Future<void> _recordAiCall() async {
    final now = DateTime.now();
    _lastAiCallAt = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = '${now.year}-${now.month}-${now.day}';
      int count = 0;
      final raw = prefs.getString(_dailyUsageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (decoded['date'] == today) {
          count = (decoded['count'] as int? ?? 0);
        }
      }
      await prefs.setString(
        _dailyUsageKey,
        jsonEncode({'date': today, 'count': count + 1}),
      );
    } catch (_) {
      // Ignore persistence errors
    }
  }

  /// Checks:
  /// 1. Room override (local -> Firestore `rooms/{roomId}/category_overrides`)
  /// 2. Local AI cache & built-in keywords
  /// 3. Global AI database (`product_categories`)
  /// 4. Firebase AI Logic (`gemini-2.5-flash`) — saves AI result to global `product_categories`.
  static Future<String> predictWithAiFallback(
    String productName, {
    String? roomId,
  }) async {
    final normalized = _normalize(productName);
    // Allow English, Hinglish, and Hindi (Devanagari \u0900-\u097F) words; skip pure numbers/symbols.
    if (normalized.length < 2 ||
        normalized.length > 40 ||
        !RegExp(r'[a-zA-Z\u0900-\u097F]{2,}').hasMatch(normalized)) {
      return 'Other';
    }

    // 1. Local room override -> local AI cache -> built-in keywords
    final local = predictLocal(normalized, roomId: roomId);
    if (local != 'Other') return local;

    // 2. Session AI cache
    final cached = _sessionAiCache[normalized];
    if (cached != null) return cached;

    final inflightKey = '${roomId ?? "_"}::$normalized';
    final existingFuture = _inFlight[inflightKey];
    if (existingFuture != null) return existingFuture;

    final future = _resolveFromDbOrAi(normalized, roomId: roomId);
    _inFlight[inflightKey] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(inflightKey);
    }
  }

  /// Checks local cache/keywords + room override DB + global `product_categories` DB.
  /// Never calls AI.
  static Future<String> predictFromLocalOrDatabase(
    String productName, {
    String? roomId,
  }) async {
    final normalized = _normalize(productName);
    if (normalized.length < 2) return 'Other';

    final local = predictLocal(normalized, roomId: roomId);
    if (local != 'Other') return local;

    final cached = _sessionAiCache[normalized];
    if (cached != null) return cached;

    return _lookupDatabaseOnly(normalized, roomId: roomId);
  }

  /// Calls Gemini AI directly for one-time room backfill (caller enforces the 100-call cap).
  /// Saves any non-'Other' result to local + global `product_categories` DB.
  static Future<String> classifyWithAiForBackfill(String productName) async {
    final normalized = _normalize(productName);
    if (normalized.length < 2 ||
        normalized.length > 40 ||
        !RegExp(r'[a-zA-Z\u0900-\u097F]{2,}').hasMatch(normalized)) {
      return 'Other';
    }
    if (FirebaseAuth.instance.currentUser == null) return 'Other';
    final cached = _sessionAiCache[normalized];
    if (cached != null) return cached;
    return _callAiModel(normalized);
  }

  static Future<String> _lookupDatabaseOnly(
    String normalized, {
    String? roomId,
  }) async {
    if (roomId != null) {
      final roomCat = await _fetchRoomOverrideFromDb(roomId, normalized);
      if (roomCat != null) {
        final roomMap = _roomOverridesCache.putIfAbsent(roomId, () => {});
        roomMap[normalized] = roomCat;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_roomPrefsKey(roomId), jsonEncode(roomMap));
        } catch (_) {}
        return roomCat;
      }
    }

    final dbCategory = await _fetchFromGlobalDatabase(normalized);
    if (dbCategory != null) {
      _sessionAiCache[normalized] = dbCategory;
      await _saveGlobalLocal(normalized, dbCategory);
      return dbCategory;
    }

    return 'Other';
  }

  static Future<String> _resolveFromDbOrAi(
    String normalized, {
    String? roomId,
  }) async {
    final dbHit = await _lookupDatabaseOnly(normalized, roomId: roomId);
    if (dbHit != 'Other') return dbHit;

    // 5. Rate-limited & App-Check-enforced Firebase AI Logic fallback
    if (!await _canCallAi()) return 'Other';
    await _recordAiCall();
    return _callAiModel(normalized);
  }

  static Future<String> _callAiModel(String normalized) async {
    try {
      final vertex = FirebaseAI.vertexAI(
        appCheck: FirebaseAppCheck.instance,
        auth: FirebaseAuth.instance,
        location: 'global',
      );
      final generationConfig = GenerationConfig(
        temperature: 0,
        maxOutputTokens: 256,
      );

      final prompt =
          'Classify the Indian household/roommate expense "$normalized" '
          '(which may be in English, Hindi, Hinglish/Romanized Hindi, or a common Indian item/brand) '
          'into exactly ONE of these categories: ${categories.join(', ')}. '
          'Note: raw ingredients/fruits/vegetables/spices/water/kirana items = Groceries; '
          'cooked meals/lunch/dinner/thali/tiffin/restaurant = Food; '
          'fast food/pizza/burger/rolls/momos/samosa/chai/coffee/chips/snacks = Snacks; '
          'medicines/doctor/pharmacy/checkup = Health; '
          'clothes/footwear/personal shopping/bedding = Shopping; '
          'laptop/phone/charger/appliances/bulbs = Electronics; '
          'plumber/electrician/repairs/hardware = Maintenance; '
          'books/notes/xerox/printouts/tuition/office supplies/desk/courier = Stationery; '
          'gym/protein/sports/turf/yoga = Fitness; '
          'weekend trips/flights/trains/hotel stays = Trips; '
          'cleaning supplies/maid/laundry/toiletries = Cleaning; '
          'electricity/gas/wifi/recharge/bills = Utilities; '
          'room rent/maintenance/PG = Rent; '
          'auto/cab/metro/petrol/travel = Transport; '
          'movies/OTT/games/outing = Entertainment. '
          'Always choose the most relevant category from that exact list (use Other only if none fit). '
          'Reply with only the single category name and nothing else.';

      GenerateContentResponse response;
      Future<GenerateContentResponse> runWithVertex(FirebaseAI v) async {
        try {
          return await v
              .generativeModel(
                model: 'gemini-3.5-flash-lite',
                generationConfig: generationConfig,
              )
              .generateContent([Content.text(prompt)])
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          return await v
              .generativeModel(
                model: 'gemini-4-hydrogen',
                generationConfig: generationConfig,
              )
              .generateContent([Content.text(prompt)])
              .timeout(const Duration(seconds: 6));
        }
      }

      try {
        response = await runWithVertex(vertex);
      } catch (_) {
        // Fallback without AppCheck token (e.g., before delayed activation or on sideloaded APKs)
        final vertexNoAppCheck = FirebaseAI.vertexAI(
          auth: FirebaseAuth.instance,
          location: 'global',
        );
        response = await runWithVertex(vertexNoAppCheck);
      }

      final text = response.text?.trim() ?? '';
      debugPrint('CategoryPredictor AI("$normalized") -> "$text"');
      for (final cat in categories) {
        if (cat == 'Other') continue;
        if (text.toLowerCase() == cat.toLowerCase() ||
            text.toLowerCase().contains(cat.toLowerCase())) {
          _sessionAiCache[normalized] = cat;
          await _saveGlobalLocal(normalized, cat);
          await _saveAiToGlobalDatabase(normalized, cat);
          return cat;
        }
      }
    } catch (e) {
      debugPrint('CategoryPredictor AI error for "$normalized": $e');
      // Fallback to authenticated Cloud Function (works even when App Check / Play Integrity is throttled)
      final serverCat = await _callServerAiFallback(normalized);
      if (serverCat != 'Other') {
        _sessionAiCache[normalized] = serverCat;
        await _saveGlobalLocal(normalized, serverCat);
        await _saveAiToGlobalDatabase(normalized, serverCat);
        return serverCat;
      }
    }

    return 'Other';
  }

  static Future<String> _callServerAiFallback(String normalized) async {
    if (kIsWeb) return 'Other';
    final client = HttpClient();
    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null || idToken.isEmpty) return 'Other';

      client.connectionTimeout = const Duration(seconds: 6);
      final req = await client.postUrl(
        Uri.parse(
          'https://us-central1-one-room-2c1a6.cloudfunctions.net/predictExpenseCategory',
        ),
      );
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      req.write(jsonEncode({'name': normalized}));

      final resp = await req.close().timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return 'Other';
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      final rawCat =
          (decoded is Map ? decoded['category'] : null)?.toString() ?? '';
      for (final cat in categories) {
        if (cat != 'Other' && cat.toLowerCase() == rawCat.toLowerCase()) {
          return cat;
        }
      }
    } catch (e) {
      debugPrint('CategoryPredictor server fallback error for "$normalized": $e');
    } finally {
      client.close();
    }
    return 'Other';
  }
}

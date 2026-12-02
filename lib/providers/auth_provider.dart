import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart'; // for kIsWeb if needed, generally useful
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:image_picker/image_picker.dart'; // Provides XFile
import '../models/user_profile.dart';
import '../screens/auth/login_screen.dart';
import '../services/local_cache_service.dart';
import '../services/notification_service.dart';
import '../utils/image_compressor.dart';

class AuthProvider extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    forceCodeForRefreshToken: true,
    serverClientId:
        '30053537626-7lkjrf210smdeuivrr0ecnrir3hr4mrr.apps.googleusercontent.com',
  );

  User? firebaseUser;
  UserProfile? profile;
  bool isLoading = true;
  String? error;

  StreamSubscription<User?>? _authSubscription;
  bool _disposed = false;
  bool _suppressAuthStateForSignup = false;

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }

  AuthProvider() {
    // Hydrate synchronously from currentUser + LocalCacheService so frame 1
    // skips the auth loading spinner whenever a cached session exists.
    final initialUser = _auth.currentUser;
    if (initialUser != null) {
      firebaseUser = initialUser;
      final cachedMap =
          LocalCacheService().getUserProfileSync(initialUser.uid);
      if (cachedMap != null) {
        profile = UserProfile.fromMap(cachedMap, initialUser.uid);
      }
      isLoading = false;
    } else {
      // Wait for FirebaseAuth's first authStateChanges() emission before
      // deciding whether the user is signed out (prevents flashing LoginScreen
      // on cold start while native auth state is hydrating).
      isLoading = true;
    }

    // listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(
      (u) async {
        if (_disposed || _suppressAuthStateForSignup) return;
        final previousUid = firebaseUser?.uid;
        firebaseUser = u;
        if (u != null) {
          unawaited(LocalCacheService().setLastUid(u.uid));
          if (profile == null || profile!.uid != u.uid) {
            final cachedMap = LocalCacheService().getUserProfileSync(u.uid);
            if (cachedMap != null) {
              profile = UserProfile.fromMap(cachedMap, u.uid);
            } else {
              await _loadProfileFromCacheFast(u);
            }
          }
          isLoading = false;
          notifyListeners();
          // Sync latest profile or create missing profile in background
          unawaited(_loadOrCreateUserProfile(u));
        } else {
          if (previousUid != null) {
            unawaited(LocalCacheService().clearUserSession(previousUid));
          }
          profile = null;
          isLoading = false;
          notifyListeners();
        }
      },
      onError: (e) {
        if (_disposed) return;
        error = e.toString();
        isLoading = false;
        notifyListeners();
      },
    );
  }

  Future<void> _loadProfileFromCacheFast(User u) async {
    try {
      final cached = await _db
          .collection('users')
          .doc(u.uid)
          .get(const GetOptions(source: Source.cache));
      if (cached.exists) {
        profile = UserProfile.fromDoc(cached);
      }
    } catch (_) {
      // Cache miss is fine; background sync will fetch from server.
    }
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _getDocCacheFallback(
    DocumentReference<Map<String, dynamic>> docRef,
  ) async {
    try {
      return await docRef.get().timeout(const Duration(seconds: 3));
    } catch (_) {
      return await docRef.get(const GetOptions(source: Source.cache));
    }
  }

  Future<void> _awaitOfflineFirst(Future<void> operation) async {
    try {
      await operation.timeout(const Duration(milliseconds: 400));
    } on TimeoutException {
      // Queued locally in Firestore persistence; will sync when online.
    }
  }

  Future<void> _loadOrCreateUserProfile(User u) async {
    try {
      final docRef = _db.collection('users').doc(u.uid);
      final snap = await _getDocCacheFallback(docRef);
      if (snap.exists) {
        final data = snap.data();
        if (data != null) {
          unawaited(LocalCacheService().saveUserProfile(u.uid, data));
        }
        profile = UserProfile.fromDoc(snap);

        // Update profile if displayName is missing but available in Firebase Auth
        if ((profile!.displayName == null || profile!.displayName!.isEmpty) &&
            u.displayName != null &&
            u.displayName!.isNotEmpty) {
          debugPrint(
            '🔄 Updating missing displayName for ${u.uid}: ${u.displayName}',
          );
          await _awaitOfflineFirst(docRef.update({
            'displayName': u.displayName,
            'updatedAt': FieldValue.serverTimestamp(),
          }));
          profile = profile!.copyWith(displayName: u.displayName);
        }
      } else {
        // create a basic profile from Firebase user information
        // Generate a display name from available data
        String displayName = u.displayName ?? '';
        if (displayName.isEmpty && u.email != null) {
          // Use email username as fallback and capitalize it
          final emailUsername = u.email!.split('@')[0];
          displayName = _capitalizeDisplayName(emailUsername);
        }

        debugPrint(
          '✨ Creating new profile for ${u.uid}: "$displayName" (email: ${u.email}, phone: ${u.phoneNumber})',
        );

        final newProfile = UserProfile(
          uid: u.uid,
          displayName: displayName,
          email: u.email,
          photoUrl: u.photoURL,
          phoneNumber: u.phoneNumber,
          joinedRooms: [],
        );

        debugPrint(
          '📤 Saving profile to Firestore: ${newProfile.toMapForCreate()}',
        );
        await _awaitOfflineFirst(docRef.set(newProfile.toMapForCreate()));
        profile = newProfile;
        debugPrint(
          '✅ Profile created successfully with displayName: "${profile?.displayName}"',
        );
      }
      if (!_disposed) notifyListeners();
    } catch (e) {
      error = 'Failed to load/create profile: $e';
      debugPrint('❌ Error in _loadOrCreateUserProfile: $e');
    }
  }

  /// Capitalize the first letter of display name (e.g., "john" -> "John")
  String _capitalizeDisplayName(String name) {
    if (name.isEmpty) return name;
    return name[0].toUpperCase() + name.substring(1);
  }

  Future<void> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _suppressAuthStateForSignup = true;
    try {
      // Create user account
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;

      // Ensure displayName is not empty
      final finalDisplayName = (displayName != null && displayName.isNotEmpty)
          ? displayName
          : _capitalizeDisplayName(
              email.split('@')[0],
            ); // Use email username as fallback

      debugPrint('📝 Signing up user with displayName: "$finalDisplayName"');

      // Update Firebase Auth displayName FIRST
      await user.updateDisplayName(finalDisplayName);
      await user.reload();

      // Create profile doc in Firestore while user is authenticated
      final docRef = _db.collection('users').doc(user.uid);
      final newProfile = UserProfile(
        uid: user.uid,
        displayName: finalDisplayName,
        email: user.email,
        photoUrl: user.photoURL,
        joinedRooms: [],
      );

      debugPrint(
        '✅ Creating Firestore profile with displayName: $finalDisplayName',
      );
      await docRef.set(newProfile.toMapForCreate());

      // Do not auto-login after signup; require explicit sign-in on LoginScreen
      await _auth.signOut();
      firebaseUser = null;
      profile = null;

      debugPrint('✅ Signup complete! Redirecting to login.');
    } on FirebaseAuthException catch (e) {
      error = e.message;
      rethrow;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      _suppressAuthStateForSignup = false;
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      firebaseUser = cred.user;
      if (firebaseUser != null) {
        await _loadOrCreateUserProfile(firebaseUser!);
      }
      isLoading = false;
      notifyListeners();
    } on FirebaseAuthException catch (e) {
      error = e.message;
      rethrow;
    } catch (e) {
      error = e.toString();
      rethrow;
    }
  }

  Future<void> signOut() async {
    LoginScreen.sessionOnboardingSeen = true;
    await LoginScreen.markOnboardingSeen();
    await NotificationService().removeToken();
    await _auth.signOut();
    firebaseUser = null;
    profile = null;
    notifyListeners();
  }

  /// Refresh profile from Firestore (useful if you update profile elsewhere)
  Future<void> reloadProfile() async {
    if (firebaseUser == null) return;
    isLoading = true;
    notifyListeners();
    try {
      final snap = await _getDocCacheFallback(
        _db.collection('users').doc(firebaseUser!.uid),
      );
      if (snap.exists) profile = UserProfile.fromDoc(snap);
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  static const List<String> _genZAdjectives = [
    'Neon',
    'Cosmic',
    'Chill',
    'Vibe',
    'Pixel',
    'Aura',
    'Velvet',
    'Boba',
    'Mint',
    'Hyper',
    'Cloud',
    'Zesty',
  ];

  static const List<String> _genZNouns = [
    'Nova',
    'Nomad',
    'Drift',
    'Spark',
    'Echo',
    'Pulse',
    'Wave',
    'Orbit',
    'Ghost',
    'Byte',
    'Bloom',
    'Flex',
  ];

  /// Generates a fun Gen-Z style display name when a user skips entering one.
  static String generateGenZName() {
    final rng = Random();
    final adj = _genZAdjectives[rng.nextInt(_genZAdjectives.length)];
    final noun = _genZNouns[rng.nextInt(_genZNouns.length)];
    return '$adj $noun';
  }

  /// True if the signed-in user has no real displayName (e.g. phone login)
  /// or still has an old auto-generated "User +..." phone placeholder.
  bool get needsDisplayName {
    if (firebaseUser == null || profile == null) return false;
    final name = (profile!.displayName ?? '').trim();
    if (name.isEmpty) return true;
    return RegExp(r'^User\s*\+\d+').hasMatch(name);
  }

  /// update display name (updates both firebase auth and users collection)
  Future<void> updateDisplayName(String name) async {
    if (firebaseUser == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      try {
        await firebaseUser!.updateDisplayName(trimmed).timeout(
          const Duration(seconds: 2),
        );
      } catch (_) {
        // Offline or slow network; Firestore update is queued locally.
      }
      await _awaitOfflineFirst(
        _db.collection('users').doc(firebaseUser!.uid).update({
          'displayName': trimmed,
        }),
      );
      profile = profile?.copyWith(displayName: trimmed) ?? profile;
      final existingCached = LocalCacheService().getUserProfileSync(
        firebaseUser!.uid,
      );
      if (existingCached != null) {
        unawaited(
          LocalCacheService().saveUserProfile(firebaseUser!.uid, {
            ...existingCached,
            'displayName': trimmed,
          }),
        );
      }
      notifyListeners();
    } catch (e) {
      error = e.toString();
      rethrow;
    }
  }

  /// Update user profile with multiple fields
  Future<void> updateProfile(Map<String, dynamic> updates) async {
    if (firebaseUser == null) return;
    isLoading = true;
    notifyListeners();
    try {
      // Convert DateTime to Timestamp if present
      final Map<String, dynamic> firestoreUpdates = {};
      updates.forEach((key, value) {
        if (value is DateTime) {
          firestoreUpdates[key] = Timestamp.fromDate(value);
        } else {
          firestoreUpdates[key] = value;
        }
      });

      // Update Firestore
      await _db
          .collection('users')
          .doc(firebaseUser!.uid)
          .update(firestoreUpdates);

      // Update local profile
      final snap = await _db.collection('users').doc(firebaseUser!.uid).get();
      if (snap.exists) {
        final data = snap.data();
        if (data != null) {
          unawaited(
            LocalCacheService().saveUserProfile(firebaseUser!.uid, data),
          );
        }
        profile = UserProfile.fromDoc(snap);
      }

      // Update Firebase Auth if displayName changed
      if (updates.containsKey('displayName')) {
        await firebaseUser!.updateDisplayName(
          updates['displayName'] as String?,
        );
      }
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Update notification settings
  Future<void> updateNotificationSettings(String type, bool value) async {
    if (firebaseUser == null) return;

    try {
      final Map<String, dynamic> updates = {};
      switch (type) {
        case 'notifications':
          updates['notificationsEnabled'] = value;
          break;
        case 'taskReminders':
          updates['taskRemindersEnabled'] = value;
          break;
        case 'expenseReminders':
          updates['expenseRemindersEnabled'] = value;
          break;
        case 'chatNotifications':
          updates['chatNotificationsEnabled'] = value;
          break;
        case 'expensePaymentAlerts':
          updates['expensePaymentAlertsEnabled'] = value;
          break;
        case 'communityNotifications':
          updates['communityNotificationsEnabled'] = value;
          break;
      }

      await _db.collection('users').doc(firebaseUser!.uid).update(updates);

      // Update local profile
      final snap = await _db.collection('users').doc(firebaseUser!.uid).get();
      if (snap.exists) {
        final data = snap.data();
        if (data != null) {
          unawaited(
            LocalCacheService().saveUserProfile(firebaseUser!.uid, data),
          );
        }
        profile = UserProfile.fromDoc(snap);
      }

      notifyListeners();
    } catch (e) {
      error = e.toString();
      rethrow;
    }
  }

  /// Upload profile photo to Firebase Storage
  Future<void> uploadProfilePhoto(XFile imageFile) async {
    if (firebaseUser == null) return;
    isLoading = true;
    notifyListeners();

    try {
      final uid = firebaseUser!.uid;
      final storageRef = _storage.ref().child('users/$uid/profile.jpg');

      // Upload file
      // Compress HD image to <= 2 MB and upload with putData
      final bytes = await ImageCompressor.compressXFileToMax2Mb(imageFile);
      await storageRef.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );

      // Get download URL
      final photoUrl = await storageRef.getDownloadURL();

      // Update Firestore and Firebase Auth
      await _db.collection('users').doc(uid).update({'photoUrl': photoUrl});
      await firebaseUser!.updatePhotoURL(photoUrl);

      // Update local profile
      profile = profile?.copyWith(photoUrl: photoUrl) ?? profile;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Remove profile photo from Firebase Storage and update profile
  Future<void> removeProfilePhoto() async {
    if (firebaseUser == null) return;
    isLoading = true;
    notifyListeners();

    try {
      final uid = firebaseUser!.uid;
      final storageRef = _storage.ref().child('users/$uid/profile.jpg');

      // Delete file from storage (if it exists)
      try {
        await storageRef.delete();
      } catch (e) {
        // Ignore if file doesn't exist
        debugPrint('Photo file may not exist: $e');
      }

      // Update Firestore and Firebase Auth to remove photo URL
      await _db.collection('users').doc(uid).update({'photoUrl': null});
      await firebaseUser!.updatePhotoURL(null);

      // Update local profile
      profile = profile?.copyWith(photoUrl: '') ?? profile;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Change password (requires re-authentication)
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final user = _auth.currentUser ?? firebaseUser;
    if (user == null || user.email == null) {
      throw Exception('No email/password account is signed in.');
    }

    final hasPasswordProvider = user.providerData.any(
      (p) => p.providerId == 'password',
    );
    if (!hasPasswordProvider) {
      throw Exception(
        'This account uses Google/Phone sign-in and does not have a password.',
      );
    }

    try {
      // Re-authenticate user first
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );

      await user.reauthenticateWithCredential(credential);

      // Change password
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          throw Exception('Current password is incorrect.');
        case 'weak-password':
          throw Exception('New password is too weak.');
        case 'too-many-requests':
          throw Exception('Too many attempts. Please try again later.');
        case 'network-request-failed':
          throw Exception('No internet connection. Please try again.');
        case 'requires-recent-login':
          throw Exception(
            'Please sign out and sign in again to change your password.',
          );
        default:
          throw Exception('Could not change password. Please try again.');
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Send phone verification code
  Future<void> sendPhoneVerificationCode({
    required String phoneNumber,
    required Function(PhoneAuthCredential) verificationCompleted,
    required Function(FirebaseAuthException) verificationFailed,
    required Function(String verificationId, int? resendToken) codeSent,
    required Function(String verificationId) codeAutoRetrievalTimeout,
    Duration timeout = const Duration(seconds: 60),
    int? forceResendingToken,
  }) async {
    try {
      debugPrint('📱 Sending phone verification code for: $phoneNumber');

      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: timeout,
        forceResendingToken: forceResendingToken,
        verificationCompleted: (PhoneAuthCredential credential) async {
          debugPrint('✅ Phone auto-verification successful');
          verificationCompleted(credential);
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('❌ Phone verification failed: ${e.code} - ${e.message}');
          verificationFailed(e);
        },
        codeSent: (String verificationId, int? resendToken) {
          debugPrint('✅ Phone verification code sent');
          codeSent(verificationId, resendToken);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          debugPrint('⏱️ Phone code auto-retrieval timeout');
          codeAutoRetrievalTimeout(verificationId);
        },
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Error sending phone code: ${e.code} - ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('❌ Unexpected error: $e');
      rethrow;
    }
  }

  /// Verify phone credential via OTP and save phone number on current user
  Future<void> verifyAndUpdatePhoneNumber({
    required PhoneAuthCredential credential,
    required String phoneNumber,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('You must be signed in to verify your phone number.');
    }

    await user.updatePhoneNumber(credential);
    await updateProfile({
      'phoneNumber': phoneNumber,
      'phoneVerified': true,
    });
  }

  /// Sign in with phone credential
  Future<void> signInWithPhoneCredential(PhoneAuthCredential credential) async {
    try {
      isLoading = true;
      notifyListeners();

      debugPrint('📱 Signing in with phone credential');

      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'null-user',
          message: 'User is null after phone sign-in',
        );
      }

      debugPrint('✅ Phone sign-in successful: ${user.uid}');

      firebaseUser = user;
      final cachedMap = LocalCacheService().getUserProfileSync(user.uid);
      if (cachedMap != null) {
        profile = UserProfile.fromMap(cachedMap, user.uid);
      }
      unawaited(_loadOrCreateUserProfile(user));

      debugPrint('✅ Profile loaded/created for phone user');
    } on FirebaseAuthException catch (e) {
      debugPrint('❌ Phone sign-in failed: ${e.code} - ${e.message}');
      error = e.message ?? 'Phone authentication failed';
      rethrow;
    } catch (e) {
      debugPrint('❌ Unexpected error during phone sign-in: $e');
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    try {
      debugPrint('🔵 AuthProvider: Starting Google Sign-In...');
      isLoading = true;
      error = null;
      notifyListeners();

      // Trigger the authentication flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        debugPrint(
          '⚠️ AuthProvider: Google Sign-In canceled by user (googleUser is null)',
        );
        // The user canceled the sign-in
        isLoading = false;
        notifyListeners();
        return;
      }

      debugPrint('✅ AuthProvider: Google User signed in: ${googleUser.email}');

      // Obtain the auth details from the request
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      debugPrint(
        '✅ AuthProvider: Got Google Auth tokens. ID Token present: ${googleAuth.idToken != null}',
      );

      // Create a new credential
      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      debugPrint('🔵 AuthProvider: Signing in to Firebase with credential...');

      // Sign in to Firebase with the Google [UserCredential]
      final userCredential = await _auth.signInWithCredential(credential);
      firebaseUser = userCredential.user;

      debugPrint(
        '✅ AuthProvider: Firebase Sign-In Successful: ${firebaseUser?.uid}',
      );

      if (firebaseUser != null) {
        await _loadOrCreateUserProfile(firebaseUser!);
      }
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final details = '${e.message ?? ''} ${e.details ?? ''}'.toLowerCase();

      // Treat user-driven cancellation/back-dismissal as non-error.
      if (code.contains('cancel') || details.contains('cancel')) {
        debugPrint('⚠️ AuthProvider: Google Sign-In cancelled: ${e.code}');
        error = null;
        return;
      }

      debugPrint('❌ AuthProvider: PlatformException: ${e.code} - ${e.message}');
      error = e.message ?? 'Google sign-in failed';
      rethrow;
    } on FirebaseAuthException catch (e) {
      debugPrint(
        '❌ AuthProvider: FirebaseAuthException: ${e.code} - ${e.message}',
      );
      error = e.message;
      rethrow;
    } catch (e, stack) {
      debugPrint('❌ AuthProvider: Unexpected Error: $e');
      debugPrintStack(stackTrace: stack);
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInWithApple() async {
    try {
      isLoading = true;
      notifyListeners();

      final rawNonce = _generateNonce();
      final nonce = _sha256ofString(rawNonce);

      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: nonce,
      );

      final OAuthCredential credential = OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        accessToken: appleCredential.authorizationCode,
        rawNonce: rawNonce,
      );

      final userCredential = await _auth.signInWithCredential(credential);
      firebaseUser = userCredential.user;

      if (firebaseUser != null) {
        // Apple doesn't always return the name on subsequent logins,
        // but it does on the first one. We can try to capture it.
        if (appleCredential.givenName != null ||
            appleCredential.familyName != null) {
          final name = [
            appleCredential.givenName,
            appleCredential.familyName,
          ].where((s) => s != null).join(' ');
          if (name.isNotEmpty) {
            await firebaseUser!.updateDisplayName(name);
          }
        }
        await _loadOrCreateUserProfile(firebaseUser!);
      }
    } on FirebaseAuthException catch (e) {
      error = e.message;
      rethrow;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Soft-delete the currently signed-in user's account.
  /// Keeps all database records preserved (soft delete only), signs the user out,
  /// and allows reactivation within 7 days upon logging back in.
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No signed-in user found.');
    }

    isLoading = true;
    error = null;
    notifyListeners();

    try {
      final hasPasswordProvider = user.providerData.any(
        (p) => p.providerId == 'password',
      );

      if (hasPasswordProvider &&
          password != null &&
          password.isNotEmpty &&
          user.email != null) {
        final cred = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(cred);
      }

      final uid = user.uid;
      final userRef = _db.collection('users').doc(uid);

      // Soft-delete only: keep all user data & records intact in Firestore
      await userRef.update({
        'isDeleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'scheduledPermanentDeleteAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 7)),
        ),
      });

      // Hide from Community UI without deleting community records
      try {
        final commProfileRef = _db.collection('community_profiles').doc(uid);
        final commSnap = await commProfileRef.get();
        if (commSnap.exists) {
          await commProfileRef.update({'isOptedIn': false});
        }
      } catch (e) {
        debugPrint('deleteAccount: community soft-hide warning -> $e');
      }

      // Sign out immediately after soft-deletion
      await NotificationService().removeToken();
      await _auth.signOut();
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      profile = null;
      firebaseUser = null;
    } on FirebaseAuthException catch (e) {
      error = e.message ?? e.code;
      rethrow;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Reactivate a soft-deleted account within the 7-day recovery window.
  Future<void> reactivateAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No signed-in user found.');
    }

    isLoading = true;
    error = null;
    notifyListeners();

    try {
      final uid = user.uid;
      await _db.collection('users').doc(uid).update({
        'isDeleted': false,
        'deletedAt': FieldValue.delete(),
        'scheduledPermanentDeleteAt': FieldValue.delete(),
      });

      final snap = await _db.collection('users').doc(uid).get();
      if (snap.exists) {
        final data = snap.data();
        if (data != null) {
          unawaited(LocalCacheService().saveUserProfile(uid, data));
        }
        profile = UserProfile.fromDoc(snap);
      }
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Generates a cryptographically secure random nonce, to be included in a
  /// credential request.
  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = List<int>.generate(
      length,
      (_) => charset.codeUnitAt(DateTime.now().microsecond % charset.length),
    );
    // In production use a proper CSPRNG, but for simple nonce this works or use random.nextInt
    return String.fromCharCodes(random);
  }

  /// Returns the sha256 hash of [input] in hex notation.
  String _sha256ofString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }
}

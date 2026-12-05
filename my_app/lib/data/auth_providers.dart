import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Exposes the app's [FirebaseAuth] instance (overridable in tests).
final firebaseAuthProvider = Provider<FirebaseAuth>((ref) {
  return FirebaseAuth.instance;
});

/// Emits the current Firebase [User] whenever auth state changes.
final authUserProvider = StreamProvider<User?>((ref) {
  return ref.watch(firebaseAuthProvider).authStateChanges();
});

/// Ensures the device has a signed-in Firebase user and returns its `uid`.
///
/// First-time anonymous sign-in requires network once. On subsequent launches,
/// Firebase Auth restores the cached user locally so Firestore offline
/// persistence continues to work without network.
final authUidProvider = FutureProvider<String>((ref) async {
  final auth = ref.watch(firebaseAuthProvider);

  // Check currentUser first, then wait for the initial authStateChanges()
  // emission before creating a new anonymous account. Avoid `ref.watch` on
  // authUserProvider here so signInAnonymously() does not self-invalidate this
  // FutureProvider mid-flight.
  final current = auth.currentUser;
  if (current != null) {
    return current.uid;
  }

  final restored = await auth.authStateChanges().first;
  if (restored != null) {
    return restored.uid;
  }

  final credential = await auth.signInAnonymously();
  final user = credential.user;
  if (user == null) {
    throw StateError('Firebase anonymous sign-in returned a null user.');
  }
  return user.uid;
});

/// Supplies a Google [AuthCredential] for linking an anonymous account.
/// Overridable in tests to avoid invoking platform Google Sign-In UI.
typedef GoogleCredentialFactory = Future<AuthCredential?> Function();

final googleCredentialFactoryProvider = Provider<GoogleCredentialFactory>((ref) {
  return () async {
    final googleSignIn = GoogleSignIn.instance;
    await googleSignIn.initialize();
    final account = await googleSignIn.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google Sign-In did not return an ID token.');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  };
});

/// Links the current anonymous Firebase user to a Google account so limits,
/// sessions, and stats survive app reinstalls (M7).
class GoogleLinkNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<void> linkWithGoogle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final auth = ref.read(firebaseAuthProvider);
      var user = auth.currentUser;
      if (user == null) {
        await ref.read(authUidProvider.future);
        user = auth.currentUser;
      }
      if (user == null) {
        throw StateError('No signed-in user available to link.');
      }
      if (!user.isAnonymous) {
        return;
      }

      final credential = await ref.read(googleCredentialFactoryProvider)();
      if (credential == null) return;

      await user.linkWithCredential(credential);
      ref.invalidate(authUserProvider);
    });
  }
}

final googleLinkProvider = AsyncNotifierProvider<GoogleLinkNotifier, void>(
  GoogleLinkNotifier.new,
);

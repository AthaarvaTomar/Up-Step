import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_options.dart';

/// Exposes the initialized [SupabaseClient], or `null` when running in widget
/// tests or before [SupabaseOptions] credentials are pasted.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

/// Emits the current Supabase [User] whenever auth state changes.
final authUserProvider = StreamProvider<User?>((ref) async* {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    yield null;
    return;
  }

  yield client.auth.currentUser;
  await for (final authState in client.auth.onAuthStateChange) {
    yield authState.session?.user ?? client.auth.currentUser;
  }
});

/// Ensures the device has a signed-in Supabase user and returns its UUID.
///
/// First-time anonymous sign-in requires network once. On subsequent launches,
/// `supabase_flutter` restores the cached session locally from SharedPreferences
/// so local-first enforcement works even when offline.
final authUidProvider = FutureProvider<String>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError(
      'Supabase is not initialized yet. Add SUPABASE_URL and SUPABASE_ANON_KEY '
      'in lib/supabase_options.dart.',
    );
  }

  final current = client.auth.currentUser ?? client.auth.currentSession?.user;
  if (current != null) {
    return current.id;
  }

  final response = await client.auth.signInAnonymously();
  final user = response.user;
  if (user == null) {
    throw StateError('Supabase anonymous sign-in returned a null user.');
  }
  return user.id;
});

/// Triggers OAuth identity linking for the active anonymous user.
/// Overridable in tests to avoid launching a system browser.
typedef GoogleIdentityLinker = Future<bool> Function(GoTrueClient auth);

final googleIdentityLinkerProvider = Provider<GoogleIdentityLinker>((ref) {
  return (GoTrueClient auth) {
    return auth.linkIdentity(
      OAuthProvider.google,
      redirectTo: SupabaseOptions.oauthRedirectUrl,
    );
  };
});

/// Links the current anonymous Supabase user to a Google account so limits,
/// sessions, and stats keep the same UUID and survive app reinstalls (M7).
class GoogleLinkNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<void> linkWithGoogle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = ref.read(supabaseClientProvider);
      if (client == null) {
        throw StateError(
          'Supabase is not configured. Paste your URL and anon key in '
          'lib/supabase_options.dart.',
        );
      }

      var user = client.auth.currentUser;
      if (user == null) {
        await ref.read(authUidProvider.future);
        user = client.auth.currentUser;
      }
      if (user == null) {
        throw StateError('No signed-in user available to link.');
      }
      if (!user.isAnonymous) {
        return;
      }

      final launched = await ref.read(googleIdentityLinkerProvider)(
        client.auth,
      );
      if (!launched) {
        throw StateError('Could not launch Google Sign-In browser flow.');
      }
    });
  }
}

final googleLinkProvider = AsyncNotifierProvider<GoogleLinkNotifier, void>(
  GoogleLinkNotifier.new,
);

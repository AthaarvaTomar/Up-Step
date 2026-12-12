import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_limit.dart';
import '../../data/auth_providers.dart';
import '../../data/limits_repository.dart';
import '../../native/blocker_channel.dart';
import '../../native/blocker_sync_service.dart';
import '../../native/installed_app.dart';
import '../../data/supabase_limits_repository.dart';
import 'limit_rules.dart';
import 'limits_stream_provider.dart';

final limitsRepositoryProvider = Provider<LimitsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    final stub = StubLimitsRepository();
    ref.onDispose(stub.dispose);
    return stub;
  }
  return SupabaseLimitsRepository(client);
});

final blockerChannelProvider = Provider<BlockerChannel>((ref) {
  return BlockerChannel();
});

final blockerSyncServiceProvider = Provider<BlockerSyncService>((ref) {
  final service = BlockerSyncService(ref.watch(blockerChannelProvider));
  ref.onDispose(service.dispose);
  return service;
});

/// Streams the local-first mirror of limits held in [blockerSyncServiceProvider].
final localLimitsStreamProvider = StreamProvider<List<AppLimit>>((ref) {
  return ref.watch(blockerSyncServiceProvider).watchLocalLimits();
});

/// Keeps native Android storage synced whenever [limitsStreamProvider] emits
/// remote Firestore updates (e.g. changes made in the Firebase Console), and
/// resolves any limits whose `pendingFrom` date has arrived.
final limitsNativeSyncProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<List<AppLimit>>>(limitsStreamProvider, (_, next) {
    final limits = next.value;
    if (limits != null) {
      ref.read(blockerSyncServiceProvider).syncLimitsFromStream(limits);
      final now = DateTime.now();
      final hasDuePending = limits.any(
        (l) => resolvePendingLimitForDate(l, now: now) != l,
      );
      if (hasDuePending) {
        unawaited(
          ref.read(limitsActionsProvider.notifier).applyDuePendingLimits(limits),
        );
      }
    }
  }, fireImmediately: true);
});

/// Loads the list of launchable apps installed on the Android device.
///
/// Returns an empty list on Web, where the Limits screen falls back to manual
/// package-name input.
final installedAppsProvider = FutureProvider<List<InstalledApp>>((ref) {
  return ref.watch(blockerChannelProvider).getInstalledApps();
});

/// Maps `packageName -> AppLimit` from [limitsStreamProvider] (falling back to
/// local-first [localLimitsStreamProvider] if Firestore is offline/failing).
final limitsByPackageProvider = Provider<Map<String, AppLimit>>((ref) {
  final remote = ref.watch(limitsStreamProvider).value;
  final local = ref.watch(localLimitsStreamProvider).value;
  final limits = (remote != null && remote.isNotEmpty)
      ? remote
      : (local ?? remote ?? const <AppLimit>[]);
  return <String, AppLimit>{
    for (final limit in limits) limit.packageName: limit,
  };
});

/// Handles add, update, and delete mutations on app limits and exposes
/// loading/error state for the UI via [AsyncValue].
///
/// Local-first (PRD section 6): pushes the change to native Android via
/// [blockerSyncServiceProvider] immediately, before attempting Firestore sync,
/// so a Firestore failure never blocks native enforcement.
class LimitsActionsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Saves a new [AppLimit] locally to native first, then backs up to Firestore.
  Future<void> addLimit(AppLimit limit) async {
    ref.read(blockerSyncServiceProvider).applyLocalLimit(limit);

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final uid = await ref.read(authUidProvider.future);
      await ref.read(limitsRepositoryProvider).addLimit(uid, limit);
    });
  }

  /// Updates an existing [AppLimit] using the M7 raise-tomorrow rule:
  /// lower/tightening applies now; raises schedule `pendingMinutes` for tomorrow.
  Future<void> updateLimit(AppLimit limit) async {
    final existing = ref.read(limitsByPackageProvider)[limit.packageName];
    final effective = existing == null
        ? limit
        : applyLimitEditRule(existing, limit);

    ref.read(blockerSyncServiceProvider).applyLocalLimit(effective);

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final uid = await ref.read(authUidProvider.future);
      await ref.read(limitsRepositoryProvider).updateLimit(uid, effective);
    });
  }

  /// Schedules removal of [packageName] for tomorrow (M7 raise-tomorrow rule)
  /// so the active limit remains enforced for the rest of today.
  Future<void> deleteLimit(String packageName) async {
    final existing = ref.read(limitsByPackageProvider)[packageName];
    if (existing == null) {
      ref.read(blockerSyncServiceProvider).removeLocalLimit(packageName);
      state = const AsyncLoading();
      state = await AsyncValue.guard(() async {
        final uid = await ref.read(authUidProvider.future);
        await ref.read(limitsRepositoryProvider).deleteLimit(uid, packageName);
      });
      return;
    }

    final pending = applyLimitDeleteRule(existing);
    ref.read(blockerSyncServiceProvider).applyLocalLimit(pending);

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final uid = await ref.read(authUidProvider.future);
      await ref.read(limitsRepositoryProvider).updateLimit(uid, pending);
    });
  }

  /// Resolves any limits whose `pendingFrom` date has arrived (today or earlier).
  Future<void> applyDuePendingLimits(List<AppLimit> limits) async {
    final now = DateTime.now();
    final repo = ref.read(limitsRepositoryProvider);
    final syncService = ref.read(blockerSyncServiceProvider);
    String? uid;

    for (final limit in limits) {
      final resolved = resolvePendingLimitForDate(limit, now: now);
      if (resolved == limit) continue;

      final resolvedUid = (uid ??= await ref.read(authUidProvider.future))!;
      if (resolved == null) {
        syncService.removeLocalLimit(limit.packageName);
        await repo.deleteLimit(resolvedUid, limit.packageName);
      } else {
        syncService.applyLocalLimit(resolved);
        await repo.updateLimit(resolvedUid, resolved);
      }
    }
  }
}

/// Exposes [LimitsActionsNotifier] for saving, editing, and deleting limits.
final limitsActionsProvider =
    AsyncNotifierProvider<LimitsActionsNotifier, void>(
      LimitsActionsNotifier.new,
    );

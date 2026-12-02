import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../native/blocker_models.dart';
import '../limits/limits_providers.dart';

/// Tracks live Android permission and service status (`accessibilityEnabled`,
/// `usageAccessGranted`, `batteryOptimizationIgnored`, `serviceRunning`) and
/// automatically re-checks whenever the app resumes from system Settings.
class PermissionStatusNotifier extends AsyncNotifier<BlockerStatus> {
  @override
  Future<BlockerStatus> build() async {
    final listener = AppLifecycleListener(
      onResume: () {
        unawaited(refresh());
      },
    );
    ref.onDispose(listener.dispose);

    return ref.watch(blockerChannelProvider).status();
  }

  /// Re-queries native Android for the latest permission states.
  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(blockerChannelProvider).status(),
    );
  }
}

/// Exposes [PermissionStatusNotifier] for Onboarding and the Home banner.
final permissionStatusProvider =
    AsyncNotifierProvider<PermissionStatusNotifier, BlockerStatus>(
      PermissionStatusNotifier.new,
    );

/// Returns `true` when Accessibility blocking is currently disabled so Home
/// can display the "Blocking is off" `MaterialBanner` (PRD feature F9).
final isBlockingOffProvider = Provider<bool>((ref) {
  final status = ref.watch(permissionStatusProvider).value;
  if (status == null) return false;
  return !status.accessibilityEnabled;
});

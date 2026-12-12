import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/auth_providers.dart';
import '../../data/meme_manifest_repository.dart';
import '../../features/limits/limits_providers.dart';
import '../../native/blocker_models.dart';
import 'meme_sync_service.dart';

/// Provides the active [MemeManifestRepository] backed by Supabase Postgres.
final memeManifestRepositoryProvider = Provider<MemeManifestRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return StubMemeManifestRepository();
  }
  return SupabaseMemeManifestRepository(client);
});

/// Provides the Supabase Storage downloader for meme files.
final memeFileDownloaderProvider = Provider<MemeFileDownloader>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseStorageMemeDownloader(client: client);
});

/// Provides [MemeSyncService] for downloading and pruning sectioned memes.
final memeSyncServiceProvider = Provider<MemeSyncService>((ref) {
  return MemeSyncService(
    manifestRepository: ref.watch(memeManifestRepositoryProvider),
    downloader: ref.watch(memeFileDownloaderProvider),
  );
});

/// UI and sync state for the Settings screen.
class SettingsState {
  const SettingsState({
    this.wifiOnlySync = true,
    this.farewellMemeOn = true,
    this.cacheSizeBytes = 0,
    this.isSyncing = false,
    this.lastSyncMessage,
    this.sectionFileCounts = const <String, int>{},
  });

  final bool wifiOnlySync;
  final bool farewellMemeOn;
  final int cacheSizeBytes;
  final bool isSyncing;
  final String? lastSyncMessage;
  final Map<String, int> sectionFileCounts;

  SettingsState copyWith({
    bool? wifiOnlySync,
    bool? farewellMemeOn,
    int? cacheSizeBytes,
    bool? isSyncing,
    String? lastSyncMessage,
    bool clearMessage = false,
    Map<String, int>? sectionFileCounts,
  }) {
    return SettingsState(
      wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
      farewellMemeOn: farewellMemeOn ?? this.farewellMemeOn,
      cacheSizeBytes: cacheSizeBytes ?? this.cacheSizeBytes,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncMessage: clearMessage
          ? null
          : (lastSyncMessage ?? this.lastSyncMessage),
      sectionFileCounts: sectionFileCounts ?? this.sectionFileCounts,
    );
  }
}

/// Manages user settings (Wi-Fi-only sync, farewell meme toggle) and meme
/// cache sync actions.
class SettingsNotifier extends Notifier<SettingsState> {
  static const String _prefWifiOnlySync = 'settings_wifi_only_sync';
  static const String _prefFarewellMemeOn = 'settings_farewell_meme_on';

  bool _initialized = false;

  @override
  SettingsState build() {
    if (!_initialized) {
      _initialized = true;
      unawaited(_loadInitial());
    }
    return const SettingsState();
  }

  Future<void> _loadInitial() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final wifiOnly = prefs.getBool(_prefWifiOnlySync) ?? true;
      final farewellOn = prefs.getBool(_prefFarewellMemeOn) ?? true;
      final cacheSize = await ref
          .read(memeSyncServiceProvider)
          .computeCacheSizeBytes();

      state = state.copyWith(
        wifiOnlySync: wifiOnly,
        farewellMemeOn: farewellOn,
        cacheSizeBytes: cacheSize,
      );
      _pushSettingsToNative();
    } catch (_) {
      // Keep default state if SharedPreferences or file system is unavailable.
    }
  }

  /// Toggles Wi-Fi-only meme sync and persists the preference.
  Future<void> setWifiOnlySync(bool value) async {
    state = state.copyWith(wifiOnlySync: value);
    _pushSettingsToNative();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefWifiOnlySync, value);
    } catch (_) {}
  }

  /// Toggles the uninstall farewell meme and syncs it to native storage.
  Future<void> setFarewellMemeOn(bool value) async {
    state = state.copyWith(farewellMemeOn: value);
    _pushSettingsToNative();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefFarewellMemeOn, value);
    } catch (_) {}
  }

  /// Triggers a meme sync now and updates cache size and status message.
  Future<void> syncNow() async {
    if (state.isSyncing) return;
    state = state.copyWith(isSyncing: true, clearMessage: true);

    final result = await ref
        .read(memeSyncServiceProvider)
        .sync(wifiOnlySync: state.wifiOnlySync, force: true);

    state = state.copyWith(
      isSyncing: false,
      cacheSizeBytes: result.cacheSizeBytes,
      lastSyncMessage: _describeSyncResult(result),
      sectionFileCounts: result.sectionFileCounts,
    );
  }

  /// Refreshes the displayed cache size from disk.
  Future<void> refreshCacheSize() async {
    final size = await ref
        .read(memeSyncServiceProvider)
        .computeCacheSizeBytes();
    state = state.copyWith(cacheSizeBytes: size);
  }

  void _pushSettingsToNative() {
    ref.read(blockerSyncServiceProvider).updateSettings(
      BlockerSettings(
        farewellMemeOn: state.farewellMemeOn,
        wifiOnlySync: state.wifiOnlySync,
      ),
    );
  }

  String _describeSyncResult(MemeSyncResult result) {
    switch (result.status) {
      case MemeSyncStatus.skippedWifiOnly:
        return 'Skipped: Wi-Fi-only sync is enabled.';
      case MemeSyncStatus.noManifest:
        return 'No remote meme manifest found.';
      case MemeSyncStatus.upToDate:
        return 'Already up to date.';
      case MemeSyncStatus.synced:
        final capNote = result.hitCacheCap ? ' (100 MB cap reached)' : '';
        return 'Synced: ${result.downloadedCount} added, '
            '${result.deletedCount} removed$capNote.';
      case MemeSyncStatus.failed:
        return 'Sync failed: ${result.error}';
    }
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);

/// Formats a byte count into a short human-readable label (e.g. `12.4 MB`).
String formatMemeCacheSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}

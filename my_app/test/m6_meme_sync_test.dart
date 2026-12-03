import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusmeme/app/settings_screen.dart';
import 'package:focusmeme/data/meme_manifest.dart';
import 'package:focusmeme/data/meme_manifest_repository.dart';
import 'package:focusmeme/features/limits/limits_providers.dart';
import 'package:focusmeme/features/memes/meme_sync_service.dart';
import 'package:focusmeme/features/memes/settings_providers.dart';
import 'package:focusmeme/native/blocker_channel.dart';
import 'package:focusmeme/native/blocker_models.dart';
import 'package:focusmeme/native/blocker_sync_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDownloader implements MemeFileDownloader {
  _FakeDownloader(this.payloadSizes);

  final Map<String, int> payloadSizes;
  final List<String> downloadedPaths = <String>[];

  @override
  Future<void> download(String storagePath, File destination) async {
    downloadedPaths.add(storagePath);
    await destination.parent.create(recursive: true);
    final size = payloadSizes[storagePath] ?? 8;
    await destination.writeAsBytes(List<int>.filled(size, 65));
  }
}

class _FakeBlockerChannel extends BlockerChannel {
  @override
  Future<void> sync(NativeSyncPayload payload) async {}
}

class _FakeMemeSyncService extends MemeSyncService {
  _FakeMemeSyncService()
    : super(
        manifestRepository: StubMemeManifestRepository(),
        downloader: _FakeDownloader({}),
      );

  int _cacheBytes = 0;

  @override
  Future<int> computeCacheSizeBytes() async => _cacheBytes;

  @override
  Future<MemeSyncResult> sync({
    required bool wifiOnlySync,
    bool force = false,
  }) async {
    _cacheBytes = 1024;
    return const MemeSyncResult(
      status: MemeSyncStatus.synced,
      manifestVersion: 1,
      downloadedCount: 1,
      deletedCount: 0,
      cacheSizeBytes: 1024,
    );
  }
}

void main() {
  group('MemeManifest', () {
    test('parses and serializes sections and entries', () {
      final raw = <String, dynamic>{
        'version': 3,
        'sections': {
          'limit_hit': [
            {'id': 'm1', 'file': 'bonk.mp4', 'size': 1024},
          ],
          'general': [
            {'id': 'g1', 'file': 'memes/general/shrug.gif', 'size': 512},
          ],
        },
      };

      final manifest = MemeManifest.fromMap(raw);
      expect(manifest.version, 3);
      expect(manifest.sections['limit_hit']!.single.storagePathFor('limit_hit'),
          'memes/limit_hit/bonk.mp4');
      expect(manifest.sections['general']!.single.localFileName, 'shrug.gif');
      expect(MemeManifest.fromMap(manifest.toMap()), manifest);
    });
  });

  group('MemeSyncService', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('focusmeme_m6_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('skips sync on mobile data when wifiOnlySync is enabled', () async {
      final downloader = _FakeDownloader({});
      final service = MemeSyncService(
        manifestRepository: StubMemeManifestRepository(
          manifest: const MemeManifest(
            version: 1,
            sections: {
              'general': [
                MemeManifestEntry(id: 'g1', file: 'a.png', size: 10),
              ],
            },
          ),
        ),
        downloader: downloader,
        checkConnectivity: () async => [ConnectivityResult.mobile],
        getBaseDirectory: () async => tempDir,
      );

      final result = await service.sync(wifiOnlySync: true);
      expect(result.status, MemeSyncStatus.skippedWifiOnly);
      expect(downloader.downloadedPaths, isEmpty);
    });

    test('downloads only new files and prunes removed ones', () async {
      // Pre-populate one kept file and one stale file.
      final keptFile = File('${tempDir.path}/memes/general/keep.png');
      await keptFile.parent.create(recursive: true);
      await keptFile.writeAsBytes(List<int>.filled(10, 1));

      final staleFile = File('${tempDir.path}/memes/general/old.png');
      await staleFile.writeAsBytes(List<int>.filled(10, 2));

      final staleSectionDir = Directory('${tempDir.path}/memes/old_section');
      await staleSectionDir.create(recursive: true);
      await File('${staleSectionDir.path}/x.png').writeAsBytes([1, 2, 3]);

      final downloader = _FakeDownloader({
        'memes/general/new.png': 12,
      });

      final service = MemeSyncService(
        manifestRepository: StubMemeManifestRepository(
          manifest: const MemeManifest(
            version: 2,
            sections: {
              'general': [
                MemeManifestEntry(id: 'k', file: 'keep.png', size: 10),
                MemeManifestEntry(id: 'n', file: 'new.png', size: 12),
              ],
            },
          ),
        ),
        downloader: downloader,
        checkConnectivity: () async => [ConnectivityResult.wifi],
        getBaseDirectory: () async => tempDir,
      );

      final result = await service.sync(wifiOnlySync: true);
      expect(result.status, MemeSyncStatus.synced);
      expect(result.downloadedCount, 1);
      expect(result.skippedExistingCount, 1);
      expect(result.deletedCount, 2);
      expect(result.cacheSizeBytes, 22);
      expect(downloader.downloadedPaths, ['memes/general/new.png']);
      expect(await staleFile.exists(), isFalse);
      expect(await staleSectionDir.exists(), isFalse);
      expect(await File('${tempDir.path}/memes/general/new.png').exists(),
          isTrue);
    });

    test('enforces maxCacheBytes cap', () async {
      final downloader = _FakeDownloader({
        'memes/limit_hit/a.mp4': 60,
        'memes/limit_hit/b.mp4': 60,
      });

      final service = MemeSyncService(
        manifestRepository: StubMemeManifestRepository(
          manifest: const MemeManifest(
            version: 1,
            sections: {
              'limit_hit': [
                MemeManifestEntry(id: 'a', file: 'a.mp4', size: 60),
                MemeManifestEntry(id: 'b', file: 'b.mp4', size: 60),
              ],
            },
          ),
        ),
        downloader: downloader,
        checkConnectivity: () async => [ConnectivityResult.wifi],
        getBaseDirectory: () async => tempDir,
        maxCacheBytes: 100,
      );

      final result = await service.sync(wifiOnlySync: true);
      expect(result.downloadedCount, 1);
      expect(result.hitCacheCap, isTrue);
      expect(result.cacheSizeBytes, 60);
    });
  });

  group('SettingsScreen', () {
    testWidgets('renders toggles, cache size, and Sync now button', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final syncService = _FakeMemeSyncService();

      final fakeSyncBridge = BlockerSyncService(
        _FakeBlockerChannel(),
        debounceDuration: Duration.zero,
      );
      addTearDown(fakeSyncBridge.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memeSyncServiceProvider.overrideWithValue(syncService),
            blockerSyncServiceProvider.overrideWithValue(fakeSyncBridge),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Wi-Fi only meme sync'), findsOneWidget);
      expect(find.text('Uninstall farewell meme'), findsOneWidget);
      expect(find.text('0 B / 100 MB'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();

      expect(find.textContaining('1.0 KB / 100 MB'), findsOneWidget);
      expect(find.textContaining('Synced: 1 added, 0 removed.'), findsOneWidget);
    });
  });
}

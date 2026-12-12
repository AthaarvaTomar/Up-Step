import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/meme_manifest.dart';
import '../../data/meme_manifest_repository.dart';
import '../../supabase_options.dart';

/// Default ~100 MB local meme cache cap (PRD section 4.4).
const int defaultMaxMemeCacheBytes = 100 * 1024 * 1024;

/// Abstraction for downloading a meme file to [destination].
abstract interface class MemeFileDownloader {
  Future<void> download(String storagePath, File destination);
}

/// Supabase Storage (and direct HTTPS URL) implementation of [MemeFileDownloader].
///
/// Downloads objects from the [bucket] (`memes` by default), stripping any
/// leading `memes/` prefix produced by [MemeManifestEntry.storagePathFor] so
/// folders live directly at `<section>/<file>` inside the bucket.
class SupabaseStorageMemeDownloader implements MemeFileDownloader {
  SupabaseStorageMemeDownloader({
    this.client,
    this.bucket = SupabaseOptions.memesBucket,
  });

  final SupabaseClient? client;
  final String bucket;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  @override
  Future<void> download(String storagePath, File destination) async {
    await destination.parent.create(recursive: true);
    final tempFile = File('${destination.path}.tmp');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    if (storagePath.startsWith('http://') ||
        storagePath.startsWith('https://')) {
      final httpClient = HttpClient();
      try {
        final request = await httpClient.getUrl(Uri.parse(storagePath));
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'Meme download failed (${response.statusCode})',
            uri: Uri.parse(storagePath),
          );
        }
        final sink = tempFile.openWrite();
        await response.pipe(sink);
      } finally {
        httpClient.close();
      }
    } else {
      final prefix = '$bucket/';
      final objectPath = storagePath.startsWith(prefix)
          ? storagePath.substring(prefix.length)
          : storagePath;
      final bytes = await _supabase.storage.from(bucket).download(objectPath);
      await tempFile.writeAsBytes(bytes, flush: true);
    }

    await tempFile.rename(destination.path);
  }
}

/// Outcome status of a meme sync run.
enum MemeSyncStatus {
  synced,
  skippedWifiOnly,
  noManifest,
  upToDate,
  failed,
}

/// Summary of a [MemeSyncService.sync] run.
class MemeSyncResult {
  const MemeSyncResult({
    required this.status,
    this.manifestVersion = 0,
    this.downloadedCount = 0,
    this.deletedCount = 0,
    this.skippedExistingCount = 0,
    this.cacheSizeBytes = 0,
    this.hitCacheCap = false,
    this.sectionFileCounts = const <String, int>{},
    this.error,
  });

  final MemeSyncStatus status;
  final int manifestVersion;
  final int downloadedCount;
  final int deletedCount;
  final int skippedExistingCount;
  final int cacheSizeBytes;
  final bool hitCacheCap;
  final Map<String, int> sectionFileCounts;
  final Object? error;
}

typedef ConnectivityChecker = Future<List<ConnectivityResult>> Function();
typedef BaseDirectoryProvider = Future<Directory> Function();

/// Downloads and prunes sectioned memes under
/// `getApplicationSupportDirectory()/memes/<section>/` (matching Android
/// `context.filesDir/memes/<section>/`).
class MemeSyncService {
  MemeSyncService({
    required this.manifestRepository,
    required this.downloader,
    ConnectivityChecker? checkConnectivity,
    BaseDirectoryProvider? getBaseDirectory,
    this.maxCacheBytes = defaultMaxMemeCacheBytes,
  }) : _checkConnectivity =
           checkConnectivity ?? (() => Connectivity().checkConnectivity()),
       _getBaseDirectory = getBaseDirectory ?? getApplicationSupportDirectory;

  final MemeManifestRepository manifestRepository;
  final MemeFileDownloader downloader;
  final ConnectivityChecker _checkConnectivity;
  final BaseDirectoryProvider _getBaseDirectory;
  final int maxCacheBytes;

  static const String _localManifestFileName = 'local_manifest.json';

  /// Returns the root `memes/` directory inside application support storage.
  Future<Directory> memesRootDirectory() async {
    final baseDir = await _getBaseDirectory();
    return Directory('${baseDir.path}${Platform.pathSeparator}memes');
  }

  /// Computes total bytes currently used by cached meme files (excluding `.tmp`).
  Future<int> computeCacheSizeBytes() async {
    final root = await memesRootDirectory();
    if (!await root.exists()) return 0;

    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File &&
          !entity.path.endsWith('.tmp') &&
          entity.uri.pathSegments.last != _localManifestFileName) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// Counts cached meme files per section inside `memes/<section>/`.
  Future<Map<String, int>> computeSectionFileCounts() async {
    final root = await memesRootDirectory();
    if (!await root.exists()) return const <String, int>{};

    final counts = <String, int>{};
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final sectionName = entity.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .last;
      var fileCount = 0;
      await for (final child in entity.list(followLinks: false)) {
        if (child is File && !child.path.endsWith('.tmp')) {
          fileCount++;
        }
      }
      counts[sectionName] = fileCount;
    }
    return Map<String, int>.unmodifiable(counts);
  }

  /// Reads the last synced local manifest version, or `0` if none is saved.
  Future<int> readLocalManifestVersion() async {
    final root = await memesRootDirectory();
    final file = File('${root.path}${Platform.pathSeparator}$_localManifestFileName');
    if (!await file.exists()) return 0;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return (decoded['version'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {
      // Ignore corrupt local metadata; next sync will rewrite it.
    }
    return 0;
  }

  /// Syncs local meme cache with the remote manifest.
  ///
  /// - When [wifiOnlySync] is `true`, skips unless connected to Wi-Fi.
  /// - Deletes local files/sections removed from the manifest first.
  /// - Downloads only missing/changed files up to [maxCacheBytes] (~100 MB).
  Future<MemeSyncResult> sync({
    required bool wifiOnlySync,
    bool force = false,
  }) async {
    try {
      if (wifiOnlySync) {
        final results = await _checkConnectivity();
        if (!results.contains(ConnectivityResult.wifi)) {
          return MemeSyncResult(
            status: MemeSyncStatus.skippedWifiOnly,
            cacheSizeBytes: await computeCacheSizeBytes(),
          );
        }
      }

      final manifest = await manifestRepository.fetchManifest();
      if (manifest == null) {
        return MemeSyncResult(
          status: MemeSyncStatus.noManifest,
          cacheSizeBytes: await computeCacheSizeBytes(),
        );
      }

      final root = await memesRootDirectory();
      await root.create(recursive: true);

      final localVersion = await readLocalManifestVersion();
      final deletedCount = await _pruneRemovedFiles(root, manifest);

      var currentBytes = await computeCacheSizeBytes();
      var downloadedCount = 0;
      var skippedExistingCount = 0;
      var hitCacheCap = false;
      final sectionCounts = <String, int>{};

      for (final entry in manifest.sections.entries) {
        final section = entry.key;
        final items = entry.value;
        var cachedInSection = 0;
        final sectionDir = Directory(
          '${root.path}${Platform.pathSeparator}$section',
        );
        await sectionDir.create(recursive: true);

        for (final item in items) {
          final targetFile = File(
            '${sectionDir.path}${Platform.pathSeparator}${item.localFileName}',
          );

          if (await _isAlreadyCached(targetFile, item)) {
            skippedExistingCount++;
            cachedInSection++;
            continue;
          }

          final expectedBytes = item.size > 0 ? item.size : 0;
          if (currentBytes + expectedBytes > maxCacheBytes) {
            hitCacheCap = true;
            continue;
          }

          await downloader.download(item.storagePathFor(section), targetFile);
          final exists = await targetFile.exists();
          final actualBytes = exists ? await targetFile.length() : 0;
          if (exists) {
            cachedInSection++;
          }
          currentBytes += actualBytes;
          downloadedCount++;
        }
        sectionCounts[section] = cachedInSection;
      }

      await _writeLocalManifest(root, manifest);

      final finalSize = await computeCacheSizeBytes();
      final nothingChanged =
          !force &&
          localVersion == manifest.version &&
          downloadedCount == 0 &&
          deletedCount == 0;

      return MemeSyncResult(
        status: nothingChanged ? MemeSyncStatus.upToDate : MemeSyncStatus.synced,
        manifestVersion: manifest.version,
        downloadedCount: downloadedCount,
        deletedCount: deletedCount,
        skippedExistingCount: skippedExistingCount,
        cacheSizeBytes: finalSize,
        hitCacheCap: hitCacheCap,
        sectionFileCounts: Map<String, int>.unmodifiable(sectionCounts),
      );
    } catch (error) {
      return MemeSyncResult(
        status: MemeSyncStatus.failed,
        cacheSizeBytes: await computeCacheSizeBytes(),
        error: error,
      );
    }
  }

  Future<bool> _isAlreadyCached(File file, MemeManifestEntry entry) async {
    if (!await file.exists()) return false;
    final length = await file.length();
    if (length <= 0) return false;
    if (entry.size > 0 && length != entry.size) return false;
    return true;
  }

  Future<int> _pruneRemovedFiles(Directory root, MemeManifest manifest) async {
    var deleted = 0;
    if (!await root.exists()) return 0;

    final children = await root.list(followLinks: false).toList();
    for (final entity in children) {
      if (entity is! Directory) continue;
      final sectionName = entity.uri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .last;
      final expectedEntries = manifest.sections[sectionName];

      if (expectedEntries == null || expectedEntries.isEmpty) {
        await for (final inner in entity.list(recursive: true)) {
          if (inner is File) deleted++;
        }
        await entity.delete(recursive: true);
        continue;
      }

      final expectedNames = expectedEntries
          .map((item) => item.localFileName)
          .toSet();
      await for (final file in entity.list(followLinks: false)) {
        if (file is File) {
          final fileName = file.uri.pathSegments.last;
          if (!expectedNames.contains(fileName)) {
            await file.delete();
            deleted++;
          }
        }
      }
    }

    return deleted;
  }

  Future<void> _writeLocalManifest(Directory root, MemeManifest manifest) async {
    final file = File(
      '${root.path}${Platform.pathSeparator}$_localManifestFileName',
    );
    await file.writeAsString(jsonEncode(manifest.toMap()));
  }
}

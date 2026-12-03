import 'package:flutter/foundation.dart';

/// Supported meme section names in PRD priority order (section 4.4).
class MemeSection {
  MemeSection._();

  static const String uninstallAttempt = 'uninstall_attempt';
  static const String repeatOffender = 'repeat_offender';
  static const String strictSession = 'strict_session';
  static const String lateNight = 'late_night';
  static const String limitHit = 'limit_hit';
  static const String general = 'general';

  /// All six sections, ordered by PRD priority.
  static const List<String> all = <String>[
    uninstallAttempt,
    repeatOffender,
    strictSession,
    lateNight,
    limitHit,
    general,
  ];
}

/// A single meme file entry in `memes/manifest` (PRD section 7).
class MemeManifestEntry {
  const MemeManifestEntry({
    required this.id,
    required this.file,
    required this.size,
  });

  /// Stable identifier for the meme.
  final String id;

  /// File name (e.g. `bonk.mp4`) or relative Storage path.
  final String file;

  /// Expected file size in bytes.
  final int size;

  /// Local basename stored inside `memes/<section>/<localFileName>`.
  String get localFileName {
    final slash = file.lastIndexOf('/');
    return slash >= 0 ? file.substring(slash + 1) : file;
  }

  /// Firebase Storage path for this entry inside [section].
  String storagePathFor(String section) {
    if (file.contains('/')) {
      return file;
    }
    return 'memes/$section/$file';
  }

  factory MemeManifestEntry.fromMap(Map<String, dynamic> map) {
    return MemeManifestEntry(
      id: (map['id'] as String?) ?? '',
      file: (map['file'] as String?) ?? '',
      size: (map['size'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'file': file,
      'size': size,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MemeManifestEntry &&
            other.id == id &&
            other.file == file &&
            other.size == size;
  }

  @override
  int get hashCode => Object.hash(id, file, size);
}

/// Remote meme manifest stored at `memes/manifest` in Firestore (PRD section 7):
/// `{ version, sections: { <section>: [{ id, file, size }] } }`
class MemeManifest {
  const MemeManifest({
    required this.version,
    required this.sections,
  });

  const MemeManifest.empty()
    : version = 0,
      sections = const <String, List<MemeManifestEntry>>{};

  final int version;
  final Map<String, List<MemeManifestEntry>> sections;

  factory MemeManifest.fromMap(Map<String, dynamic> map) {
    final rawSections = map['sections'];
    final parsedSections = <String, List<MemeManifestEntry>>{};

    if (rawSections is Map) {
      for (final entry in rawSections.entries) {
        final sectionName = entry.key.toString();
        final rawList = entry.value;
        if (rawList is List) {
          final items = rawList
              .whereType<Map>()
              .map(
                (item) => MemeManifestEntry.fromMap(
                  item.map((k, v) => MapEntry(k.toString(), v)),
                ),
              )
              .where((item) => item.file.isNotEmpty)
              .toList(growable: false);
          parsedSections[sectionName] = List<MemeManifestEntry>.unmodifiable(
            items,
          );
        }
      }
    }

    return MemeManifest(
      version: (map['version'] as num?)?.toInt() ?? 0,
      sections: Map<String, List<MemeManifestEntry>>.unmodifiable(
        parsedSections,
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'version': version,
      'sections': <String, dynamic>{
        for (final entry in sections.entries)
          entry.key: entry.value.map((item) => item.toMap()).toList(),
      },
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MemeManifest || other.version != version) return false;
    if (other.sections.length != sections.length) return false;
    for (final entry in sections.entries) {
      final otherList = other.sections[entry.key];
      if (otherList == null || !listEquals(otherList, entry.value)) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(version, sections.length);
}

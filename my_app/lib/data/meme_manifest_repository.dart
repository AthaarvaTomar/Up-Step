import 'package:cloud_firestore/cloud_firestore.dart';

import 'meme_manifest.dart';

/// Contract for reading the remote meme manifest (`memes/manifest`).
abstract interface class MemeManifestRepository {
  /// Fetches the current [MemeManifest], or `null` if no manifest doc exists.
  Future<MemeManifest?> fetchManifest();
}

/// In-memory [MemeManifestRepository] stub used until Firestore manifest read
/// is implemented by you in M6 (and useful in unit tests).
class StubMemeManifestRepository implements MemeManifestRepository {
  StubMemeManifestRepository({this.manifest});

  final MemeManifest? manifest;

  @override
  Future<MemeManifest?> fetchManifest() async => manifest;
}

/// Firestore implementation of [MemeManifestRepository] — owned by you ([ME] in M6).
///
/// Target document path (PRD section 7):
/// `memes/manifest`
///
/// Expected shape:
/// `{ version: int, sections: { <section>: [{ id, file, size }] } }`
class FirestoreMemeManifestRepository implements MemeManifestRepository {
  FirestoreMemeManifestRepository(this.firestore);

  final FirebaseFirestore firestore;

  @override
  Future<MemeManifest?> fetchManifest() {
    throw UnimplementedError(
      'TODO [ME]: read memes/manifest from Firestore and return '
      'MemeManifest.fromMap(snapshot.data()!)',
    );
  }
}

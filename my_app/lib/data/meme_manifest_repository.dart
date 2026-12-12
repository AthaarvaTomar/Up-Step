import 'package:supabase_flutter/supabase_flutter.dart';

import 'meme_manifest.dart';

/// Contract for reading the remote meme manifest (`public.meme_manifest`).
abstract interface class MemeManifestRepository {
  /// Fetches the current [MemeManifest], or `null` if no manifest row exists.
  Future<MemeManifest?> fetchManifest();
}

/// In-memory [MemeManifestRepository] stub used in unit and widget tests.
class StubMemeManifestRepository implements MemeManifestRepository {
  StubMemeManifestRepository({this.manifest});

  final MemeManifest? manifest;

  @override
  Future<MemeManifest?> fetchManifest() async => manifest;
}

/// Supabase Postgres implementation of [MemeManifestRepository].
///
/// Reads the single `id = 'manifest'` row from `public.meme_manifest`:
/// `{ id: 'manifest', version: int, sections: { <section>: [{ id, file, size }] } }`.
class SupabaseMemeManifestRepository implements MemeManifestRepository {
  SupabaseMemeManifestRepository([this._client]);

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<MemeManifest?> fetchManifest() async {
    final row = await _db
        .from('meme_manifest')
        .select('version, sections')
        .eq('id', 'manifest')
        .maybeSingle();
    if (row == null) {
      return null;
    }
    return MemeManifest.fromMap(row);
  }
}

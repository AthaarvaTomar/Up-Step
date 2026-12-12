import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_limit.dart';
import 'limits_repository.dart';

/// Supabase Postgres implementation of [LimitsRepository].
///
/// Target table: `public.limits` (`PRIMARY KEY (user_id, package_name)`).
class SupabaseLimitsRepository implements LimitsRepository {
  SupabaseLimitsRepository([this._client]);

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Stream<List<AppLimit>> watchLimits(String uid) {
    return _db
        .from('limits')
        .stream(primaryKey: const ['user_id', 'package_name'])
        .eq('user_id', uid)
        .map((rows) => rows.map(AppLimit.fromRow).toList());
  }

  @override
  Future<void> addLimit(String uid, AppLimit limit) async {
    await _db
        .from('limits')
        .upsert(limit.toRow(uid), onConflict: 'user_id,package_name');
  }

  @override
  Future<void> updateLimit(String uid, AppLimit limit) async {
    await _db
        .from('limits')
        .upsert(limit.toRow(uid), onConflict: 'user_id,package_name');
  }

  @override
  Future<void> deleteLimit(String uid, String packageName) async {
    await _db
        .from('limits')
        .delete()
        .eq('user_id', uid)
        .eq('package_name', packageName);
  }
}

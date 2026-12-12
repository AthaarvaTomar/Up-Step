import 'package:supabase_flutter/supabase_flutter.dart';

import 'focus_session.dart';
import 'sessions_repository.dart';

/// Supabase Postgres implementation of [SessionsRepository].
///
/// Target table: `public.sessions` (`PRIMARY KEY (user_id, id)`).
class SupabaseSessionsRepository implements SessionsRepository {
  SupabaseSessionsRepository([this._client]);

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Stream<List<FocusSession>> watchSessions(String uid) {
    return _db
        .from('sessions')
        .stream(primaryKey: const ['user_id', 'id'])
        .eq('user_id', uid)
        .order('started_at', ascending: false)
        .map((rows) => rows.map(FocusSession.fromRow).toList());
  }

  @override
  Future<void> saveSession(String uid, FocusSession session) async {
    await _db
        .from('sessions')
        .upsert(session.toRow(uid), onConflict: 'user_id,id');
  }
}

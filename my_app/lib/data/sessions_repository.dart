import 'dart:async';

import 'focus_session.dart';

/// Contract for persisting and streaming a user's Pomodoro study sessions.
///
/// Firestore path (PRD section 7): `users/{uid}/sessions/{id}`.
abstract interface class SessionsRepository {
  /// Streams all saved sessions for [uid], newest first.
  Stream<List<FocusSession>> watchSessions(String uid);

  /// Saves a completed or broken session under `users/{uid}/sessions/{id}`.
  Future<void> saveSession(String uid, FocusSession session);
}

/// In-memory [SessionsRepository] stub used until Firestore is wired by you in M4
/// (and useful in widget/unit tests without needing live Firebase).
class StubSessionsRepository implements SessionsRepository {
  StubSessionsRepository({List<FocusSession> initialSessions = const []}) {
    for (final session in initialSessions) {
      _store[session.id] = session;
    }
  }

  final Map<String, FocusSession> _store = <String, FocusSession>{};
  final StreamController<List<FocusSession>> _controller =
      StreamController<List<FocusSession>>.broadcast();

  List<FocusSession> _snapshot() {
    final items = _store.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return List<FocusSession>.unmodifiable(items);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_snapshot());
    }
  }

  @override
  Stream<List<FocusSession>> watchSessions(String uid) async* {
    yield _snapshot();
    yield* _controller.stream;
  }

  @override
  Future<void> saveSession(String uid, FocusSession session) async {
    _store[session.id] = session;
    _emit();
  }

  void dispose() {
    _controller.close();
  }
}

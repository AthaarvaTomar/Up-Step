import 'package:cloud_firestore/cloud_firestore.dart';

import 'focus_session.dart';
import 'sessions_repository.dart';

/// Firestore implementation of [SessionsRepository] — owned by you ([ME]).
///
/// Target collection path:
/// `users/{uid}/sessions/{id}`
class FirestoreSessionsRepository implements SessionsRepository {
  FirestoreSessionsRepository(this.firestore);

  final FirebaseFirestore firestore;

  @override
  Stream<List<FocusSession>> watchSessions(String uid) {
    throw UnimplementedError(
      'TODO [ME]: stream users/$uid/sessions ordered by startedAt descending '
      'and map each doc with FocusSession.fromMap(doc.id, doc.data())',
    );
  }

  @override
  Future<void> saveSession(String uid, FocusSession session) {
    throw UnimplementedError(
      'TODO [ME]: write session.toMap() to users/$uid/sessions/${session.id}',
    );
  }
}

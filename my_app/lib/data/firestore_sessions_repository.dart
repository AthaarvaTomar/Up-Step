import 'package:cloud_firestore/cloud_firestore.dart';

import 'focus_session.dart';
import 'sessions_repository.dart';

/// Firestore implementation of [SessionsRepository] — owned by you ([ME]).
///
/// Target collection path (PRD section 7):
/// `users/{uid}/sessions/{id}`
///
/// Document fields (handled by [FocusSession.toMap] and [FocusSession.fromMap]):
/// `{ subject, focusMin, breakMin, cycles, startedAt, status, focusMinutesDone }`
class FirestoreSessionsRepository implements SessionsRepository {
  FirestoreSessionsRepository(this.firestore);

  final FirebaseFirestore firestore;

  CollectionReference<Map<String, dynamic>> _sessionsCollection(String uid) {
    return firestore.collection('users').doc(uid).collection('sessions');
  }

  @override
  Stream<List<FocusSession>> watchSessions(String uid) {
    return _sessionsCollection(uid)
        .orderBy('startedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => FocusSession.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> saveSession(String uid, FocusSession session) {
    return _sessionsCollection(uid).doc(session.id).set(session.toMap());
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import 'app_limit.dart';
import 'limits_repository.dart';

/// Firestore implementation of [LimitsRepository] — owned by you ([ME] in M1).
///
/// Target collection path (PRD section 7):
/// `users/{uid}/limits/{pkg}`
///
/// Document fields (handled by [AppLimit.toMap] and [AppLimit.fromMap]):
/// `{ limitMinutes, focusOnly, pendingMinutes?, pendingRemove?, pendingFrom? }`
class FirestoreLimitsRepository implements LimitsRepository {
  FirestoreLimitsRepository(this.firestore);

  final FirebaseFirestore firestore;

  CollectionReference<Map<String, dynamic>> _limitsCollection(String uid) {
    return firestore.collection('users').doc(uid).collection('limits');
  }

  @override
  Stream<List<AppLimit>> watchLimits(String uid) {
    return _limitsCollection(uid).snapshots().map(
      (snapshot) => snapshot.docs
          .map((doc) => AppLimit.fromMap(doc.id, doc.data()))
          .toList(),
    );
  }

  @override
  Future<void> addLimit(String uid, AppLimit limit) {
    return _limitsCollection(uid).doc(limit.packageName).set(limit.toMap());
  }

  @override
  Future<void> updateLimit(String uid, AppLimit limit) {
    return _limitsCollection(uid).doc(limit.packageName).set(limit.toMap());
  }

  @override
  Future<void> deleteLimit(String uid, String packageName) {
    return _limitsCollection(uid).doc(packageName).delete();
  }
}

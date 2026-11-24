import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Reads the signed-in user's role from Firestore.
// Uses the role field in the user document.
class UserRoleService {
  UserRoleService._();

  static String? get currentUserId {
    return FirebaseAuth.instance.currentUser?.uid;
  }

  // Watches whether the signed-in user is an admin.
  static Stream<bool> watchIsAdmin() {
    final String? userId = currentUserId;

    if (userId == null) {
      return Stream.value(false);
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((snapshot) {
          final Map<String, dynamic>? data = snapshot.data();

          return data?['role'] == 'admin' || data?['admin'] == true;
        });
  }
}

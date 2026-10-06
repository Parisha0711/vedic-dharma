import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vedic_dharma/models/prayer_set.dart';

// Handles prayer sets created by normal signed-in users.
// These are private and stored under the user's own Firebase account.
class UserPrayerSetService {
  UserPrayerSetService._();

  // Gets currently signed-in user's id
  static String get currentUserId {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User must be signed in to use personal prayer sets');
    }

    return user.uid;
  }

  // Points to signed-in user's private prayer_sets collection
  static CollectionReference<Map<String, dynamic>>
  get userPrayerSetsCollection {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('prayer_sets');
  }

  // Saves or updates one private prayer set
  static Future<void> savePrayerSet(PrayerSet prayerSet) async {
    await userPrayerSetsCollection.doc(prayerSet.id).set(prayerSet.toMap());
  }

  // Deletes one private prayer set by id
  static Future<void> deletePrayerSet(String prayerSetId) async {
    await userPrayerSetsCollection.doc(prayerSetId).delete();
  }

  // Watches all private prayer sets created by the signed-in user
  static Stream<List<PrayerSet>> watchPrayerSets() {
    return userPrayerSetsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return PrayerSet.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Loads one private prayer set by id.
  static Future<PrayerSet?> getPrayerSetById(String prayerSetId) async {
    final doc = await userPrayerSetsCollection.doc(prayerSetId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return PrayerSet.fromMap(doc.id, doc.data()!);
  }
}

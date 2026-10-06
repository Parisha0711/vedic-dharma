import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Holds the real progress numbers shown on Learning Progress screen.
class LearningProgressStats {
  final int savedMantras;
  final int savedBhajans;
  final int offlineItems;
  final int personalPrayerSets;

  const LearningProgressStats({
    required this.savedMantras,
    required this.savedBhajans,
    required this.offlineItems,
    required this.personalPrayerSets,
  });
}

// Reads learning/progress data from the signed-in user's Firebase account.
class LearningProgressService {
  LearningProgressService._();

  // Gets the signed-in user's Firebase id.
  static String get currentUserId {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User must be signed in to view progress');
    }

    return user.uid;
  }

  // Points to the current user's document.
  static DocumentReference<Map<String, dynamic>> get userDocument {
    return FirebaseFirestore.instance.collection('users').doc(currentUserId);
  }

  // Counts documents in Firebase without downloading all of them.
  static Future<int> countQuery(Query<Map<String, dynamic>> query) async {
    final AggregateQuerySnapshot snapshot = await query.count().get();
    return snapshot.count ?? 0;
  }

  // Loads real learning progress numbers for the current user.
  static Future<LearningProgressStats> loadStats() async {
    final CollectionReference<Map<String, dynamic>> bookmarks = userDocument
        .collection('bookmarks');

    final CollectionReference<Map<String, dynamic>> downloads = userDocument
        .collection('offline_downloads');

    final CollectionReference<Map<String, dynamic>> prayerSets = userDocument
        .collection('prayer_sets');

    final int savedMantras = await countQuery(
      bookmarks.where('type', isEqualTo: 'mantra'),
    );

    final int savedBhajans = await countQuery(
      bookmarks.where('type', isEqualTo: 'bhajan'),
    );

    final int offlineItems = await countQuery(downloads);

    final int personalPrayerSets = await countQuery(prayerSets);

    return LearningProgressStats(
      savedMantras: savedMantras,
      savedBhajans: savedBhajans,
      offlineItems: offlineItems,
      personalPrayerSets: personalPrayerSets,
    );
  }
}

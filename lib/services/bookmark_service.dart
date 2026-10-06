import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';

class BookmarkService {
  BookmarkService._();

  // Gets signed-in user's Firebase id so bookmarks are saved under correct account.
  static String get currentUserId {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User must be signed in to use bookmarks');
    }

    return user.uid;
  }

  // Points to signed-in user's personal bookmarks collection in Firestore.
  static CollectionReference<Map<String, dynamic>> get bookmarksCollection {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('bookmarks');
  }

  // Builds one unique bookmark document id using resource type and resource id.
  static String bookmarkDocumentId({
    required String type,
    required String resourceId,
  }) {
    return '${type}_$resourceId';
  }

  // Saves one mantra under signed-in user's bookmarks.
  static Future<void> saveMantraBookmark(Mantra mantra) async {
    await bookmarksCollection
        .doc(bookmarkDocumentId(type: 'mantra', resourceId: mantra.id))
        .set({
          'type': 'mantra',
          'resourceId': mantra.id,
          'title': mantra.displayTitle,
          'category': mantra.category,
          'savedAt': FieldValue.serverTimestamp(),
        });
  }

  // Saves one bhajan under signed-in user's bookmarks.
  static Future<void> saveBhajanBookmark(Bhajan bhajan) async {
    await bookmarksCollection
        .doc(bookmarkDocumentId(type: 'bhajan', resourceId: bhajan.id))
        .set({
          'type': 'bhajan',
          'resourceId': bhajan.id,
          'title': bhajan.title,
          'category': bhajan.category,
          'savedAt': FieldValue.serverTimestamp(),
        });
  }

  // Saves one prayer set under signed-in user's bookmarks.
  static Future<void> savePrayerSetBookmark(PrayerSet prayerSet) async {
    await bookmarksCollection
        .doc(bookmarkDocumentId(type: 'prayerSet', resourceId: prayerSet.id))
        .set({
          'type': 'prayerSet',
          'resourceId': prayerSet.id,
          'title': prayerSet.title,
          'category': prayerSet.category,
          'savedAt': FieldValue.serverTimestamp(),
        });
  }

  // Saves one PDF resource under signed-in user's bookmarks.
  static Future<void> savePdfResourceBookmark(PdfResource resource) async {
    await bookmarksCollection
        .doc(bookmarkDocumentId(type: 'pdf_resource', resourceId: resource.id))
        .set({
          'type': 'pdf_resource',
          'resourceId': resource.id,
          'title': resource.title,
          'category': resource.category,
          'savedAt': FieldValue.serverTimestamp(),
        });
  }

  // Removes one saved resource from bookmarks.
  static Future<void> removeBookmark({
    required String type,
    required String resourceId,
  }) async {
    await bookmarksCollection
        .doc(bookmarkDocumentId(type: type, resourceId: resourceId))
        .delete();
  }

  // Watches whether one resource is currently saved by the signed-in user.
  static Stream<bool> isBookmarked({
    required String type,
    required String resourceId,
  }) {
    return bookmarksCollection
        .doc(bookmarkDocumentId(type: type, resourceId: resourceId))
        .snapshots()
        .map((snapshot) {
          return snapshot.exists;
        });
  }

  // Watches all bookmarks saved by the signed-in user.
  static Stream<List<Map<String, dynamic>>> watchBookmarks() {
    return bookmarksCollection
        .orderBy('savedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return doc.data();
          }).toList();
        });
  }
}

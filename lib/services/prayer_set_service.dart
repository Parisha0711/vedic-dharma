import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/prayer_set.dart';

// Talks to prayer_sets collection in Firestore
class PrayerSetService {
  PrayerSetService._();
  // Points to Firestore collection that stores prepared prayer sequences
  static final CollectionReference<Map<String, dynamic>> _prayerSetsCollection =
      FirebaseFirestore.instance.collection('prayer_sets');

  // Lets Firestore create a safe unique id for a new prayer set.
  static String createPrayerSetId() => _prayerSetsCollection.doc().id;

  // Saves or updates one prayer set document in Firestore.
  static Future<void> savePrayerSet(PrayerSet prayerSet) async {
    await _prayerSetsCollection.doc(prayerSet.id).set(prayerSet.toMap());
  }

  // Deletes one prayer set document from Firestore by id.
  static Future<void> deletePrayerSet(String prayerSetId) async {
    await _prayerSetsCollection.doc(prayerSetId).delete();
  }

  // Listens to all prayer sets stored in Firestore.
  static Stream<List<PrayerSet>> watchPrayerSets() {
    return _prayerSetsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return PrayerSet.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Listens only to prayer sets marked as featured
  static Stream<List<PrayerSet>> watchFeaturedPrayerSets() {
    return _prayerSetsCollection
        .where('isFeatured', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return PrayerSet.fromMap(doc.id, doc.data());
          }).toList();
        });
  }

  // Loads one PrayerSet document by its Firestore id
  static Future<PrayerSet?> getPrayerSetById(String prayerSetId) async {
    final doc = await _prayerSetsCollection.doc(prayerSetId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return PrayerSet.fromMap(doc.id, doc.data()!);
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/mantra.dart';

class MantraService {
  MantraService._();
  static final CollectionReference<Map<String, dynamic>> _mantrasCollection =
      FirebaseFirestore.instance.collection('mantras');

  // Lets Firestore create a safe unique id when a mantra has no written title.
  static String createMantraId() => _mantrasCollection.doc().id;

  // Saves or updates one mantra document in Firestore.
  static Future<void> saveMantra(Mantra mantra) async {
    await _mantrasCollection.doc(mantra.id).set(mantra.toMap());
  }

  // Deletes one mantra document from Firestore by id
  static Future<void> deleteMantra(String mantraId) async {
    await _mantrasCollection.doc(mantraId).delete();
  }

  // Firebase will keep sending updated list of mantras whenever the database changes
  static Stream<List<Mantra>> watchMantras() {
    return _mantrasCollection.snapshots().map((snapshot) {
      // All documents Firebase gives us
      return snapshot.docs.map((doc) {
        // doc.id : Firestore document id
        // doc.data() : Fields inside document( title, sanskrit text,translations,etc)
        //Converts Firebase data into our clean Dart mantra object
        return Mantra.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Only the special mantras we want to show on home such as Daily Mantra
  static Stream<List<Mantra>> watchFeaturedMantras() {
    return _mantrasCollection
        .where('isFeatured', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return Mantra.fromMap(doc.id, doc.data());
          }).toList();
        });
  }

  // Loads one mantra document by its Firestore id
  static Future<Mantra?> getMantraById(String mantraId) async {
    final doc = await _mantrasCollection.doc(mantraId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return Mantra.fromMap(doc.id, doc.data()!);
  }
}

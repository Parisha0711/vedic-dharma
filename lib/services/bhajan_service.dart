import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/bhajan.dart';

class BhajanService {
  BhajanService._();

  static final CollectionReference<Map<String, dynamic>> _bhajansCollection =
      FirebaseFirestore.instance.collection('bhajans');

  // Listens to all bhajans stored in Firestore
  static Stream<List<Bhajan>> watchBhajans() {
    return _bhajansCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return Bhajan.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Loads one bhajan document by its Firestore id
  static Future<Bhajan?> getBhajanById(String bhajanId) async {
    final doc = await _bhajansCollection.doc(bhajanId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return Bhajan.fromMap(doc.id, doc.data()!);
  }

  // Deletes one bhajan document from Firestore by id.
  static Future<void> deleteBhajan(String bhajanId) async {
    await _bhajansCollection.doc(bhajanId).delete();
  }

  // Saves or updates one bhajan document in Firestore
  static Future<void> saveBhajan(Bhajan bhajan) async {
    await _bhajansCollection.doc(bhajan.id).set(bhajan.toMap());
  }
}

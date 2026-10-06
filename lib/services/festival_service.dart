import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/festival.dart';

// Handles reading and writing festival calendar data in Firestore.
class FestivalService {
  FestivalService._();

  static final CollectionReference<Map<String, dynamic>> _festivalsCollection =
      FirebaseFirestore.instance.collection('festivals');

  // Watches all festivals ordered by date.
  static Stream<List<Festival>> watchFestivals() {
    return _festivalsCollection.orderBy('date').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return Festival.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Watches festivals in one visible month.
  static Stream<List<Festival>> watchFestivalsForMonth(DateTime month) {
    final DateTime monthStart = DateTime(month.year, month.month, 1);
    final DateTime nextMonthStart = DateTime(month.year, month.month + 1, 1);

    return _festivalsCollection
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart))
        .where('date', isLessThan: Timestamp.fromDate(nextMonthStart))
        .orderBy('date')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return Festival.fromMap(doc.id, doc.data());
          }).toList();
        });
  }

  // Saves or updates one festival.
  static Future<void> saveFestival(Festival festival) async {
    await _festivalsCollection.doc(festival.id).set(festival.toMap());
  }

  // Deletes one festival by id.
  static Future<void> deleteFestival(String festivalId) async {
    await _festivalsCollection.doc(festivalId).delete();
  }
}

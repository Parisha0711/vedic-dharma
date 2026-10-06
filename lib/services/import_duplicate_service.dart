import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/import_candidate.dart';

// Checks Firebase before saving imported content.
// This prevents admin from accidentally adding the same item twice.
class ImportDuplicateService {
  ImportDuplicateService._();

  static Future<ImportDuplicateMatch?> findDuplicate({
    required String collectionPath,
    required String documentId,
    required String title,
  }) async {
    if (collectionPath.isEmpty || documentId.isEmpty) {
      return null;
    }

    final CollectionReference<Map<String, dynamic>> collection =
        FirebaseFirestore.instance.collection(collectionPath);

    final DocumentSnapshot<Map<String, dynamic>> idMatch = await collection
        .doc(documentId)
        .get();

    if (idMatch.exists) {
      return ImportDuplicateMatch(
        documentId: documentId,
        reason: 'Same document id already exists',
      );
    }

    final String cleanTitle = title.trim();

    if (cleanTitle.isEmpty) {
      return null;
    }

    final QuerySnapshot<Map<String, dynamic>> titleMatch = await collection
        .where('title', isEqualTo: cleanTitle)
        .limit(1)
        .get();

    if (titleMatch.docs.isNotEmpty) {
      return ImportDuplicateMatch(
        documentId: titleMatch.docs.first.id,
        reason: 'Same title already exists',
      );
    }

    return null;
  }
}

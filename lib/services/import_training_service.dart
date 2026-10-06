import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/import_training_example.dart';

// Saves corrected import examples so we can train our own extraction model later.
class ImportTrainingService {
  ImportTrainingService._();

  static final CollectionReference<Map<String, dynamic>> _trainingCollection =
      FirebaseFirestore.instance.collection('import_training_examples');

  static Future<void> saveExamples(List<ImportTrainingExample> examples) async {
    if (examples.isEmpty) {
      return;
    }

    WriteBatch batch = FirebaseFirestore.instance.batch();
    int writesInBatch = 0;

    for (final ImportTrainingExample example in examples) {
      final DocumentReference<Map<String, dynamic>> document =
          _trainingCollection.doc();

      batch.set(document, {
        ...example.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      writesInBatch++;

      if (writesInBatch == 450) {
        await batch.commit();
        batch = FirebaseFirestore.instance.batch();
        writesInBatch = 0;
      }
    }

    if (writesInBatch > 0) {
      await batch.commit();
    }
  }
}

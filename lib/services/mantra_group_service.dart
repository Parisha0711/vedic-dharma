import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/models/mantra_group.dart';

class MantraGroupService {
  MantraGroupService._();

  static final CollectionReference<Map<String, dynamic>> _groupsCollection =
      FirebaseFirestore.instance.collection('mantra_groups');

  // Lets Firestore create a safe unique id for a new named mantra group.
  static String createMantraGroupId() => _groupsCollection.doc().id;

  // Listens to all mantra groups stored in Firestore.
  static Stream<List<MantraGroup>> watchMantraGroups() {
    return _groupsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return MantraGroup.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Loads one mantra group document by id.
  static Future<MantraGroup?> getMantraGroupById(String groupId) async {
    final doc = await _groupsCollection.doc(groupId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return MantraGroup.fromMap(doc.id, doc.data()!);
  }

  // Saves or updates one mantra group.
  static Future<void> saveMantraGroup(MantraGroup group) async {
    await _groupsCollection.doc(group.id).set(group.toMap());
  }

  // Deletes one mantra group.
  static Future<void> deleteMantraGroup(String groupId) async {
    await _groupsCollection.doc(groupId).delete();
  }
}

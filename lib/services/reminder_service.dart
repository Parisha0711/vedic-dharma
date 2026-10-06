import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Handles reminders created by signed-in users.
// Reminders are private and stored under the user's own account.
class ReminderService {
  ReminderService._();

  // Gets the currently signed-in user's Firebase id.
  static String get currentUserId {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User must be signed in to use reminders');
    }

    return user.uid;
  }

  // Points to the signed-in user's private reminders collection.
  static CollectionReference<Map<String, dynamic>> get remindersCollection {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('reminders');
  }

  // Saves one reminder for the signed-in user and returns its Firestore id.
  static Future<String> saveReminder({
    required String title,
    required DateTime date,
    String type = 'custom',
  }) async {
    final DocumentReference<Map<String, dynamic>> reminderDocument =
        await remindersCollection.add({
          'title': title,
          'type': type,
          'date': Timestamp.fromDate(date),
          'createdAt': FieldValue.serverTimestamp(),
          'isCompleted': false,
        });

    return reminderDocument.id;
  }

  // Watches all reminders for the signed-in user.
  static Stream<List<Map<String, dynamic>>> watchReminders() {
    return remindersCollection.orderBy('date').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final Map<String, dynamic> data = doc.data();
        return {'id': doc.id, ...data};
      }).toList();
    });
  }

  // Updates an existing reminder for the signed-in user.
  static Future<void> updateReminder({
    required String reminderId,
    required String title,
    required DateTime date,
    required String type,
  }) async {
    await remindersCollection.doc(reminderId).update({
      'title': title,
      'type': type,
      'date': Timestamp.fromDate(date),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // Marks a reminder as completed or not completed.
  static Future<void> updateReminderCompleted({
    required String reminderId,
    required bool isCompleted,
  }) async {
    await remindersCollection.doc(reminderId).update({
      'isCompleted': isCompleted,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // Deletes all completed reminders for the signed-in user.
  static Future<void> deleteCompletedReminders() async {
    final completedReminders = await remindersCollection
        .where('isCompleted', isEqualTo: true)
        .get();

    final WriteBatch batch = FirebaseFirestore.instance.batch();

    for (final doc in completedReminders.docs) {
      batch.delete(doc.reference);
    }

    await batch.commit();
  }

  // Deletes one reminder by id.
  static Future<void> deleteReminder(String reminderId) async {
    await remindersCollection.doc(reminderId).delete();
  }
}

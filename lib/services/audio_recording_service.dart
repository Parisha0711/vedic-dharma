import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:vedic_dharma/models/audio_recording.dart';

class AudioRecordingService {
  AudioRecordingService._();

  static final CollectionReference<Map<String, dynamic>>
  _audioRecordingsCollection = FirebaseFirestore.instance.collection(
    'audio_recordings',
  );

  // Loads recordings once so Guided Mode can play them automatically.
  static Future<List<AudioRecording>> getRecordingsForContent({
    required String contentType,
    required String contentId,
  }) async {
    final snapshot = await _audioRecordingsCollection
        .where('contentType', isEqualTo: contentType)
        .where('contentId', isEqualTo: contentId)
        .get();

    return snapshot.docs.map((doc) {
      return AudioRecording.fromMap(doc.id, doc.data());
    }).toList();
  }

  static final Reference _audioStorageFolder = FirebaseStorage.instance
      .ref()
      .child('audio_recordings');

  static Stream<List<AudioRecording>> watchRecordingsForContent({
    required String contentType,
    required String contentId,
  }) {
    return _audioRecordingsCollection
        .where('contentType', isEqualTo: contentType)
        .where('contentId', isEqualTo: contentId)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return AudioRecording.fromMap(doc.id, doc.data());
          }).toList();
        });
  }

  // Watches all uploaded audio recordings for the admin audio screen.
  static Stream<List<AudioRecording>> watchAudioRecordings() {
    return _audioRecordingsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return AudioRecording.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  static Future<void> uploadAudioRecording({
    required String id,
    required String contentType,
    required String contentId,
    required String title,
    required String fileName,
    required Uint8List bytes,
    required String speakerName,
    required String language,
    required int durationSeconds,
    required bool isPrimary,
  }) async {
    final Reference fileReference = _audioStorageFolder.child('$id-$fileName');

    await fileReference.putData(
      bytes,
      SettableMetadata(contentType: 'audio/mpeg'),
    );

    final String audioUrl = await fileReference.getDownloadURL();

    final AudioRecording recording = AudioRecording(
      id: id,
      contentType: contentType,
      contentId: contentId,
      title: title,
      audioUrl: audioUrl,
      fileName: fileName,
      speakerName: speakerName,
      language: language,
      durationSeconds: durationSeconds,
      isPrimary: isPrimary,
    );

    await _audioRecordingsCollection.doc(id).set(recording.toMap());
  }

  // Deletes the audio file from Firebase Storage and removes its Firestore record.
  static Future<void> deleteAudioRecording(AudioRecording recording) async {
    try {
      final Reference fileReference = FirebaseStorage.instance.refFromURL(
        recording.audioUrl,
      );

      await fileReference.delete();
    } catch (_) {
      // Still removes the Firestore record if deleting the audio file fails.
    }

    await _audioRecordingsCollection.doc(recording.id).delete();
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';
import 'package:vedic_dharma/models/audio_recording.dart';

// Tracks which resources the signed-in user wants available offline.
// Stores download records in Firebase and saves files locally on this device.
class OfflineDownloadService {
  OfflineDownloadService._();

  // Gets the currently signed-in user's Firebase id.
  static String get currentUserId {
    final User? user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('User must be signed in to use offline downloads');
    }

    return user.uid;
  }

  // Points to the signed-in user's offline downloads collection.
  static CollectionReference<Map<String, dynamic>> get downloadsCollection {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('offline_downloads');
  }

  // Builds a stable document id using resource type and id.
  static String downloadDocumentId({
    required String type,
    required String resourceId,
  }) {
    return '${type}_$resourceId';
  }

  // Gives this app a private local folder for saved PDFs.
  static Future<Directory> get offlinePdfFolder async {
    final Directory appDirectory = await getApplicationDocumentsDirectory();

    final Directory pdfFolder = Directory(
      '${appDirectory.path}/vedic_dharma_pdfs',
    );

    if (!await pdfFolder.exists()) {
      await pdfFolder.create(recursive: true);
    }

    return pdfFolder;
  }

  // Creates the exact local file path for one PDF resource.
  static Future<String> getLocalPdfPath(String resourceId) async {
    final Directory folder = await offlinePdfFolder;
    return '${folder.path}/$resourceId.pdf';
  }

  // Gives this app a private local folder for saved audio recordings.
  static Future<Directory> get offlineAudioFolder async {
    final Directory appDirectory = await getApplicationDocumentsDirectory();

    final Directory audioFolder = Directory(
      '${appDirectory.path}/vedic_dharma_audio',
    );

    if (!await audioFolder.exists()) {
      await audioFolder.create(recursive: true);
    }

    return audioFolder;
  }

  // Creates the exact local file path for one audio recording.
  static Future<String> getLocalAudioPath(AudioRecording recording) async {
    final Directory folder = await offlineAudioFolder;

    final String safeFileName = recording.fileName.replaceAll('/', '_');

    return '${folder.path}/${recording.id}_$safeFileName';
  }

  // Downloads one audio recording and saves it on this device.
  static Future<String> downloadAudioRecording(AudioRecording recording) async {
    final Uri audioUri = Uri.parse(recording.audioUrl);
    final http.Response response = await http.get(audioUri);

    if (response.statusCode != 200) {
      throw Exception('Unable to download audio');
    }

    final String localPath = await getLocalAudioPath(recording);
    final File localFile = File(localPath);

    await localFile.writeAsBytes(response.bodyBytes);

    return localPath;
  }

  // Deletes one local audio file from this device.
  static Future<void> removeLocalAudioFile(AudioRecording recording) async {
    final String localPath = await getLocalAudioPath(recording);
    final File localFile = File(localPath);

    if (await localFile.exists()) {
      await localFile.delete();
    }
  }

  // Downloads one PDF from Firebase Storage URL and saves it on this device.
  static Future<void> downloadPdfResource(PdfResource resource) async {
    final Uri pdfUri = Uri.parse(resource.pdfUrl);
    final http.Response response = await http.get(pdfUri);

    if (response.statusCode != 200) {
      throw Exception('Unable to download PDF');
    }

    final String localPath = await getLocalPdfPath(resource.id);
    final File localFile = File(localPath);

    await localFile.writeAsBytes(response.bodyBytes);

    await saveDownload(
      type: 'pdf_resource',
      resourceId: resource.id,
      title: resource.title,
      category: resource.category,
    );
  }

  // Checks whether the actual PDF file exists on this device.
  static Future<bool> localPdfExists(String resourceId) async {
    final String localPath = await getLocalPdfPath(resourceId);
    return File(localPath).exists();
  }

  // Deletes the local PDF file from this device if it exists.
  static Future<void> removeLocalPdfFile(String resourceId) async {
    final String localPath = await getLocalPdfPath(resourceId);
    final File localFile = File(localPath);

    if (await localFile.exists()) {
      await localFile.delete();
    }
  }

  // Marks one resource as downloaded or requested for offline use.
  static Future<void> saveDownload({
    required String type,
    required String resourceId,
    required String title,
    required String category,
    bool includesAudio = false,
    int audioCount = 0,
  }) async {
    await downloadsCollection
        .doc(downloadDocumentId(type: type, resourceId: resourceId))
        .set({
          'type': type,
          'resourceId': resourceId,
          'title': title,
          'category': category,
          'downloadedAt': FieldValue.serverTimestamp(),
          'includesAudio': includesAudio,
          'audioCount': audioCount,
        });
  }

  // Removes one offline download record.
  static Future<void> removeDownload({
    required String type,
    required String resourceId,
  }) async {
    if (type == 'pdf_resource') {
      await removeLocalPdfFile(resourceId);
    }

    await downloadsCollection
        .doc(downloadDocumentId(type: type, resourceId: resourceId))
        .delete();
  }

  // Watches whether one resource is marked for offline use.
  static Stream<bool> isDownloaded({
    required String type,
    required String resourceId,
  }) {
    return downloadsCollection
        .doc(downloadDocumentId(type: type, resourceId: resourceId))
        .snapshots()
        .map((snapshot) {
          return snapshot.exists;
        });
  }

  // Watches all resources marked for offline use.
  static Stream<List<Map<String, dynamic>>> watchDownloads() {
    return downloadsCollection
        .orderBy('downloadedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return doc.data();
          }).toList();
        });
  }
}

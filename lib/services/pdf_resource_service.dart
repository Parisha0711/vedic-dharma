import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';

class PdfResourceService {
  PdfResourceService._();

  // Points to the Firestore collection where PDF resources are stored.
  static final CollectionReference<Map<String, dynamic>>
  _pdfResourcesCollection = FirebaseFirestore.instance.collection(
    'pdf_resources',
  );

  // Points to Firebase Storage folder where PDF files are uploaded.
  static final Reference _pdfStorageFolder = FirebaseStorage.instance
      .ref()
      .child('pdf_resources');

  // Watches all PDF resources so the app updates when Firebase changes.
  static Stream<List<PdfResource>> watchPdfResources() {
    return _pdfResourcesCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return PdfResource.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  // Watches only PDFs that should be highlighted in the app.
  static Stream<List<PdfResource>> watchFeaturedPdfResources() {
    return _pdfResourcesCollection
        .where('isFeatured', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            return PdfResource.fromMap(doc.id, doc.data());
          }).toList();
        });
  }

  // Saves or updates one PDF resource document.
  static Future<void> savePdfResource(PdfResource resource) async {
    await _pdfResourcesCollection.doc(resource.id).set(resource.toMap());
  }

  // Uploads the PDF file to Firebase Storage, then saves its details in Firestore.
  static Future<void> uploadPdfResource({
    required String id,
    required String title,
    required String description,
    required String category,
    required String fileName,
    required Uint8List bytes,
    required String source,
    required bool isDownloadable,
    required bool isFeatured,
  }) async {
    final Reference fileReference = _pdfStorageFolder.child('$id.pdf');

    await fileReference.putData(
      bytes,
      SettableMetadata(contentType: 'application/pdf'),
    );

    final String pdfUrl = await fileReference.getDownloadURL();

    final PdfResource resource = PdfResource(
      id: id,
      title: title,
      description: description,
      category: category,
      fileName: fileName,
      pdfUrl: pdfUrl,
      source: source,
      isDownloadable: isDownloadable,
      isFeatured: isFeatured,
    );

    await savePdfResource(resource);
  }

  // Deletes one PDF resource document.
  static Future<void> deletePdfResource(String resourceId) async {
    await _pdfResourcesCollection.doc(resourceId).delete();
  }

  // Loads one PDF resource document by its Firestore id.
  static Future<PdfResource?> getPdfResourceById(String resourceId) async {
    final doc = await _pdfResourcesCollection.doc(resourceId).get();

    if (!doc.exists || doc.data() == null) {
      return null;
    }

    return PdfResource.fromMap(doc.id, doc.data()!);
  }
}

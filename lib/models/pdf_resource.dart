// Model representing one PDF resource stored in Firebase Firestore.
// Example: a book, booklet, prayer guide, or downloadable PDF.
class PdfResource {
  // Firestore document id.
  final String id;

  // Human-readable title shown in the app.
  final String title;

  // Short explanation of what the PDF contains.
  final String description;

  // Helps group PDFs, for example Vedas, Bhajans, Hawan, Books.
  final String category;

  // Original uploaded file name.
  final String fileName;

  // Firebase Storage download URL for opening the PDF.
  final String pdfUrl;

  // Where the PDF came from, for example Grandpa book, Arya Samaj booklet.
  final String source;

  // Whether normal users are allowed to save it offline.
  final bool isDownloadable;

  // Whether this PDF should be highlighted in the app.
  final bool isFeatured;

  const PdfResource({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.fileName,
    required this.pdfUrl,
    required this.source,
    required this.isDownloadable,
    required this.isFeatured,
  });

  // Converts Firestore data into a PdfResource object.
  factory PdfResource.fromMap(String id, Map<String, dynamic> data) {
    return PdfResource(
      id: id,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? '',
      fileName: data['fileName'] as String? ?? '',
      pdfUrl: data['pdfUrl'] as String? ?? '',
      source: data['source'] as String? ?? '',
      isDownloadable: data['isDownloadable'] as bool? ?? true,
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  // Converts a PdfResource object into data Firebase can store.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'category': category,
      'fileName': fileName,
      'pdfUrl': pdfUrl,
      'source': source,
      'isDownloadable': isDownloadable,
      'isFeatured': isFeatured,
    };
  }
}

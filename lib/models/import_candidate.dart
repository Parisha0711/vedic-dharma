// Represents the type of content the importer thinks it found.
enum ImportContentType {
  auto('Auto Detect', 'auto', ''),
  mantra('Mantra', 'mantra', 'mantras'),
  bhajan('Bhajan', 'bhajan', 'bhajans'),
  prayerSet('Prayer Set', 'prayerset', 'prayer_sets'),
  mantraGroup('Mantra Group', 'mantragroup', 'mantra_groups'),
  festival('Festival', 'festival', 'festivals'),
  pdfResource('PDF Resource', 'pdfresource', 'pdf_resources'),
  instruction('Instruction', 'instruction', 'instructions');

  const ImportContentType(this.label, this.importKey, this.collectionPath);

  final String label;
  final String importKey;
  final String collectionPath;
}

// Represents what admin wants to do with one imported row.
enum ImportReviewAction { save, skip, replace }

// One raw item extracted from PDF, CSV, JSON, or pasted text before saving.
class ImportCandidate {
  final ImportContentType type;
  final Map<String, dynamic> data;
  final String? error;

  const ImportCandidate({required this.type, required this.data, this.error});

  bool get hasError {
    return error != null;
  }
}

// One possible duplicate found in Firebase.
class ImportDuplicateMatch {
  final String documentId;
  final String reason;

  const ImportDuplicateMatch({required this.documentId, required this.reason});
}

// One row shown to admin during review before saving.
class ImportReviewRow {
  final ImportCandidate candidate;
  final ImportDuplicateMatch? duplicate;
  final ImportReviewAction action;
  final bool saved;

  const ImportReviewRow({
    required this.candidate,
    required this.duplicate,
    required this.action,
    this.saved = false,
  });

  List<ImportReviewAction> get availableActions {
    if (candidate.hasError) {
      return const [ImportReviewAction.skip];
    }

    if (duplicate != null) {
      return const [ImportReviewAction.skip, ImportReviewAction.replace];
    }

    return const [ImportReviewAction.save, ImportReviewAction.skip];
  }

  ImportReviewRow copyWith({ImportReviewAction? action, bool? saved}) {
    return ImportReviewRow(
      candidate: candidate,
      duplicate: duplicate,
      action: action ?? this.action,
      saved: saved ?? this.saved,
    );
  }
}

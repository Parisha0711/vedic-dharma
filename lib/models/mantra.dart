// A model is a Dart class that describes one type of data in our app.
// This Mantra model represents one mantra saved in Firebase Firestore.
// Immutable means we create a Mantra object once, then do not change its fields.
class Mantra {
  // Firestore gives every document its own id.
  // We keep that id separately so the app can find, update, or bookmark this mantra later.
  final String id;

  // Main text shown in the app.
  final String title;
  final String sanskritText;
  final String romanTransliteration;
  final String hindiTranslation;
  final String englishTranslation;
  final String explanation;

  // Optional ritual action shown before or while reciting this mantra.
  final String practiceInstruction;

  // Extra information used for filtering, searching, and grouping mantras.
  final String category;
  final String source;

  // The audio file will live in Firebase Storage.
  // This stays null if we have not uploaded a recording yet.
  final String? audioUrl;
  final int durationSeconds;
  final List<String> tags;
  final bool isFeatured;

  // Uses the stored title when there is one. Some source books do not name
  // every verse, so lists need a readable fallback without inventing data in
  // Firestore. The detail page can still choose to hide this fallback.
  String get displayTitle {
    final String storedTitle = title.trim();

    if (storedTitle.isNotEmpty) {
      return storedTitle;
    }

    for (final String field in <String>[
      sanskritText,
      romanTransliteration,
      englishTranslation,
    ]) {
      final String firstLine = field
          .split('\n')
          .map((String line) => line.trim())
          .firstWhere((String line) => line.isNotEmpty, orElse: () => '');

      if (firstLine.isNotEmpty) {
        return firstLine.length > 72
            ? '${firstLine.substring(0, 69)}...'
            : firstLine;
      }
    }

    return 'Untitled mantra';
  }

  // Constructor: this is how we create a Mantra object in Dart.
  // required means the value must be provided whenever we create a Mantra.
  const Mantra({
    required this.id,
    required this.title,
    required this.sanskritText,
    required this.romanTransliteration,
    required this.hindiTranslation,
    required this.englishTranslation,
    required this.explanation,
    this.practiceInstruction = '',
    required this.category,
    required this.source,
    this.audioUrl,
    required this.durationSeconds,
    required this.tags,
    required this.isFeatured,
  });

  // Firestore gives data as a Map, which is like a dictionary:
  // key = field name, value = field data.
  // fromMap changes that raw Firebase Map into a proper Mantra object.
  factory Mantra.fromMap(String id, Map<String, dynamic> data) {
    return Mantra(
      id: id,
      title: data['title'] as String? ?? '',
      sanskritText: data['sanskritText'] as String? ?? '',
      romanTransliteration: data['romanTransliteration'] as String? ?? '',
      hindiTranslation: data['hindiTranslation'] as String? ?? '',
      englishTranslation: data['englishTranslation'] as String? ?? '',
      explanation: data['explanation'] as String? ?? '',
      practiceInstruction: data['practiceInstruction'] as String? ?? '',
      category: data['category'] as String? ?? '',
      source: data['source'] as String? ?? '',
      audioUrl: data['audioUrl'] as String?,
      durationSeconds: (data['durationSeconds'] as num? ?? 0).toInt(),
      tags: List<String>.from(data['tags'] ?? const []),
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  // toMap does the opposite of fromMap.
  // It changes our Mantra object back into a Map so Firebase can store it.
  // We do not save id here because Firestore stores the document id separately.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'sanskritText': sanskritText,
      'romanTransliteration': romanTransliteration,
      'hindiTranslation': hindiTranslation,
      'englishTranslation': englishTranslation,
      'explanation': explanation,
      'practiceInstruction': practiceInstruction,
      'category': category,
      'source': source,
      'audioUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'tags': tags,
      'isFeatured': isFeatured,
    };
  }
}

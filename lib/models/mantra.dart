// Represents one mantra stored in Firestore.
class Mantra {
  // Keeps the document ID separate from its stored fields.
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

  // Displays untitled verses without adding a title to Firestore.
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

  // Creates a mantra from Firestore document data.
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

  // Leaves the ID out because Firestore stores it separately.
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

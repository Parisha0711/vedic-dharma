// Model representing one bhajan stored in Firebase Firestore
class Bhajan {
  final String id;
  final String title;
  final String lyrics;
  final String romanTransliteration;
  final String hindiMeaning;
  final String meaning;
  final String category;
  final String source;
  final String? audioUrl;
  final int durationSeconds;
  final List<String> tags;
  final bool isFeatured;

  const Bhajan({
    required this.id,
    required this.title,
    required this.lyrics,
    this.romanTransliteration = '',
    this.hindiMeaning = '',
    required this.meaning,
    required this.category,
    required this.source,
    this.audioUrl,
    required this.durationSeconds,
    required this.tags,
    required this.isFeatured,
  });

  factory Bhajan.fromMap(String id, Map<String, dynamic> data) {
    return Bhajan(
      id: id,
      title: data['title'] as String? ?? '',
      lyrics: data['lyrics'] as String? ?? '',
      meaning: data['meaning'] as String? ?? '',
      romanTransliteration: data['romanTransliteration'] as String? ?? '',
      hindiMeaning: data['hindiMeaning'] as String? ?? '',
      category: data['category'] as String? ?? '',
      source: data['source'] as String? ?? '',
      audioUrl: data['audioUrl'] as String?,
      durationSeconds: (data['durationSeconds'] as num? ?? 0).toInt(),
      tags: List<String>.from(data['tags'] ?? const []),
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'lyrics': lyrics,
      'romanTransliteration': romanTransliteration,
      'hindiMeaning': hindiMeaning,
      'meaning': meaning,
      'category': category,
      'source': source,
      'audioUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'tags': tags,
      'isFeatured': isFeatured,
    };
  }
}

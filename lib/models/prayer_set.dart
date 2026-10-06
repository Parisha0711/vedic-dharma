// A model is a Dart class that describes one type of data in our app.
// This Prayer set model represents prayer sets saved in Firebase Firestore.
// Immutable means we create a PrayerSet object once, then do not change its fields.class PrayerSet {

// Represents one step inside a prayer set.
// A step can be a mantra, a bhajan, or a plain instruction.
class PrayerSetItem {
  final String type;
  final String id;
  final String instruction;

  const PrayerSetItem({
    required this.type,
    required this.id,
    required this.instruction,
  });

  // Converts one item from Firebase Map data into a Dart PrayerSetItem.
  factory PrayerSetItem.fromMap(Map<String, dynamic> data) {
    return PrayerSetItem(
      type: data['type'] as String? ?? 'instruction',
      id: data['id'] as String? ?? '',
      instruction: data['instruction'] as String? ?? '',
    );
  }

  // Converts one PrayerSetItem back into Firebase Map data.
  Map<String, dynamic> toMap() {
    return {'type': type, 'id': id, 'instruction': instruction};
  }
}

// Represents one full prayer sequence stored in Firebase Firestore.
// A prayer set can be opened as Guided Mode or Book Mode.
class PrayerSet {
  final String id;
  final String title;
  final String description;
  final String category;
  final List<PrayerSetItem> items;
  final bool isFeatured;

  // The pause after a recording finishes before Auto Guided Mode starts the
  // next recorded step. An administrator chooses this rhythm per prayer set.
  final int transitionDelaySeconds;

  // The reading time used when a prayer step has no recording. This keeps
  // Auto Guided Mode useful while audio is still being collected.
  final int textStepDurationSeconds;

  const PrayerSet({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.items,
    required this.isFeatured,
    this.transitionDelaySeconds = 1,
    this.textStepDurationSeconds = 20,
  });

  // Converts Firebase document data into a PrayerSet object.
  factory PrayerSet.fromMap(String id, Map<String, dynamic> data) {
    final List<dynamic> rawItems = data['items'] as List<dynamic>? ?? [];
    final List<dynamic> oldMantraIds =
        data['mantraIds'] as List<dynamic>? ?? [];

    return PrayerSet(
      id: id,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? '',
      items: rawItems.isNotEmpty
          ? rawItems.map((item) {
              return PrayerSetItem.fromMap(Map<String, dynamic>.from(item));
            }).toList()
          : oldMantraIds.map((mantraId) {
              return PrayerSetItem(
                type: 'mantra',
                id: mantraId.toString(),
                instruction: '',
              );
            }).toList(),
      isFeatured: data['isFeatured'] as bool? ?? false,
      transitionDelaySeconds:
          ((data['transitionDelaySeconds'] as num? ?? 1).clamp(0, 30)).toInt(),
      textStepDurationSeconds:
          ((data['textStepDurationSeconds'] as num? ?? 20).clamp(
            5,
            300,
          )).toInt(),
    );
  }

  // Converts the PrayerSet object back into Firebase document data.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'category': category,
      'items': items.map((item) => item.toMap()).toList(),
      'isFeatured': isFeatured,
      'transitionDelaySeconds': transitionDelaySeconds,
      'textStepDurationSeconds': textStepDurationSeconds,
    };
  }
}

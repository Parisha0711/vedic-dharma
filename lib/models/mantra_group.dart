// Represents a named collection of related mantras.
// Example: Swasti Vachan can contain many mantra ids under one title.
class MantraGroup {
  final String id;
  final String title;
  final String description;
  final String category;
  final List<String> mantraIds;
  final bool isFeatured;

  const MantraGroup({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.mantraIds,
    required this.isFeatured,
  });

  // Converts Firebase document data into a MantraGroup object.
  factory MantraGroup.fromMap(String id, Map<String, dynamic> data) {
    return MantraGroup(
      id: id,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? '',
      mantraIds: List<String>.from(data['mantraIds'] ?? const []),
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  // Converts this MantraGroup into Firebase document data.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'category': category,
      'mantraIds': mantraIds,
      'isFeatured': isFeatured,
    };
  }
}

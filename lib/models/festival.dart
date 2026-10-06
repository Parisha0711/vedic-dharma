import 'package:cloud_firestore/cloud_firestore.dart';

// Represents one festival or important Vedic calendar date.
class Festival {
  final String id;
  final String title;
  final String description;
  final String preparationNotes;
  final DateTime date;
  final String category;
  final bool isFeatured;

  const Festival({
    required this.id,
    required this.title,
    required this.description,
    required this.preparationNotes,
    required this.date,
    required this.category,
    required this.isFeatured,
  });

  // Converts Firestore document data into a Festival object.
  factory Festival.fromMap(String id, Map<String, dynamic> data) {
    final dynamic rawDate = data['date'];

    DateTime parsedDate = DateTime.now();

    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate();
    }

    return Festival(
      id: id,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      preparationNotes: data['preparationNotes'] as String? ?? '',
      date: parsedDate,
      category: data['category'] as String? ?? 'festival',
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  // Converts this Festival object into Firestore document data.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'preparationNotes': preparationNotes,
      'date': Timestamp.fromDate(date),
      'category': category,
      'isFeatured': isFeatured,
    };
  }
}

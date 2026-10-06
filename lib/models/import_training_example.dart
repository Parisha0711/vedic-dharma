// One corrected import example used later to train our extraction model.
// Example: raw PDF section -> corrected type -> corrected Firestore fields.
class ImportTrainingExample {
  final String rawText;
  final String predictedType;
  final String correctedType;
  final Map<String, dynamic> correctedData;
  final String source;
  final String rowAction;
  final String? duplicateDocumentId;

  const ImportTrainingExample({
    required this.rawText,
    required this.predictedType,
    required this.correctedType,
    required this.correctedData,
    required this.source,
    required this.rowAction,
    this.duplicateDocumentId,
  });

  Map<String, dynamic> toMap() {
    return {
      'rawText': rawText,
      'predictedType': predictedType,
      'correctedType': correctedType,
      'correctedData': correctedData,
      'source': source,
      'rowAction': rowAction,
      'duplicateDocumentId': duplicateDocumentId,
    };
  }
}

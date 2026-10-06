// Model representing one audio recording uploaded by an admin.
// Example: mantra pronunciation, bhajan singing, or prayer instructions.
class AudioRecording {
  final String id;

  // What kind of content this audio belongs to: mantra, bhajan, prayer_set, instruction.
  final String contentType;

  // Id of the mantra, bhajan, or prayer set this recording belongs to.
  final String contentId;

  final String title;
  final String audioUrl;
  final String fileName;
  final String speakerName;
  final String language;
  final int durationSeconds;
  final bool isPrimary;

  const AudioRecording({
    required this.id,
    required this.contentType,
    required this.contentId,
    required this.title,
    required this.audioUrl,
    required this.fileName,
    required this.speakerName,
    required this.language,
    required this.durationSeconds,
    required this.isPrimary,
  });

  factory AudioRecording.fromMap(String id, Map<String, dynamic> data) {
    return AudioRecording(
      id: id,
      contentType: data['contentType'] as String? ?? '',
      contentId: data['contentId'] as String? ?? '',
      title: data['title'] as String? ?? '',
      audioUrl: data['audioUrl'] as String? ?? '',
      fileName: data['fileName'] as String? ?? '',
      speakerName: data['speakerName'] as String? ?? '',
      language: data['language'] as String? ?? '',
      durationSeconds: (data['durationSeconds'] as num? ?? 0).toInt(),
      isPrimary: data['isPrimary'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'contentType': contentType,
      'contentId': contentId,
      'title': title,
      'audioUrl': audioUrl,
      'fileName': fileName,
      'speakerName': speakerName,
      'language': language,
      'durationSeconds': durationSeconds,
      'isPrimary': isPrimary,
    };
  }
}

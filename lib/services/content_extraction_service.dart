import 'package:vedic_dharma/models/import_candidate.dart';

// This service is the "brain" that guesses what kind of content was imported.
// It does not save to Firebase. It only detects and prepares review candidates.
class ContentExtractionService {
  ContentExtractionService._();

  static ImportContentType inferType(Map<String, dynamic> data) {
    final String explicitType = _readString(data, [
      'type',
      'contentType',
      'content_type',
      'collection',
      'collectionPath',
    ]);
    for (final ImportContentType type in ImportContentType.values) {
      if (type != ImportContentType.auto &&
          _normalizeTypeName(explicitType) ==
              _normalizeTypeName(type.importKey)) {
        return type;
      }
    }

    if (_hasAny(data, ['sanskritText', 'romanTransliteration', 'mantra'])) {
      return ImportContentType.mantra;
    }

    if (_hasAny(data, ['lyrics', 'meaning', 'bhajan'])) {
      return ImportContentType.bhajan;
    }

    if (_hasAny(data, ['festivalDate', 'date', 'month', 'day'])) {
      return ImportContentType.festival;
    }

    if (_hasAny(data, ['pdfUrl', 'fileName'])) {
      return ImportContentType.pdfResource;
    }

    if (_hasAny(data, ['items', 'mantraIds', 'bhajanIds'])) {
      return ImportContentType.prayerSet;
    }

    if (_hasAny(data, ['groupTitle', 'mantras'])) {
      return ImportContentType.mantraGroup;
    }

    if (_hasAny(data, ['instruction', 'step', 'guidance'])) {
      return ImportContentType.instruction;
    }

    return ImportContentType.auto;
  }

  static ImportCandidate createPdfSectionCandidate({
    required String sectionText,
    required ImportContentType selectedType,
  }) {
    final String cleanedText = sectionText.trim();
    final String title = _firstUsefulLine(cleanedText);
    final String body = _bodyWithoutTitle(cleanedText, title);

    final ImportContentType detectedType =
        selectedType == ImportContentType.auto
        ? inferPdfSectionType(cleanedText)
        : selectedType;

    final Map<String, dynamic> data = {
      'title': title,
      'text': cleanedText,
      'description': body.isEmpty ? cleanedText : body,
      'source': 'PDF text import',
    };

    switch (detectedType) {
      case ImportContentType.mantra:
        data['sanskritText'] = body.isEmpty ? cleanedText : body;
        break;
      case ImportContentType.bhajan:
        data['lyrics'] = body.isEmpty ? cleanedText : body;
        break;
      case ImportContentType.festival:
        final String? dateText = _extractDateText(cleanedText);
        if (dateText != null) {
          data['date'] = dateText;
        }
        data['preparationNotes'] = body;
        break;
      case ImportContentType.prayerSet:
        data['items'] = const [];
        break;
      case ImportContentType.mantraGroup:
        data['mantraIds'] = const [];
        break;
      case ImportContentType.instruction:
        data['instruction'] = body.isEmpty ? cleanedText : body;
        break;
      case ImportContentType.pdfResource:
        break;
      case ImportContentType.auto:
        return ImportCandidate(
          type: detectedType,
          data: data,
          error: 'Could not detect content type',
        );
    }

    return ImportCandidate(type: detectedType, data: data);
  }

  static ImportContentType inferPdfSectionType(String sectionText) {
    final String text = sectionText.toLowerCase();

    if (text.contains('bhajan') ||
        text.contains('भजन') ||
        text.contains('chorus') ||
        text.contains('refrain')) {
      return ImportContentType.bhajan;
    }

    if (text.contains('festival') ||
        text.contains('purnima') ||
        text.contains('jayanti') ||
        text.contains('date:')) {
      return ImportContentType.festival;
    }

    if (text.contains('prayer set') ||
        text.contains('sequence') ||
        text.contains('hawan mode')) {
      return ImportContentType.prayerSet;
    }

    if (text.contains('group') ||
        text.contains('swastivachan') ||
        text.contains('स्वस्तिवाचन')) {
      return ImportContentType.mantraGroup;
    }

    if (text.contains('step') ||
        text.contains('instruction') ||
        text.contains('guidance') ||
        text.contains('hawan')) {
      return ImportContentType.instruction;
    }

    if (text.contains('pdf') ||
        text.contains('book') ||
        text.contains('resource')) {
      return ImportContentType.pdfResource;
    }

    if (text.contains('ॐ') ||
        text.contains('स्वाहा') ||
        text.contains('mantra') ||
        text.contains('rigveda') ||
        text.contains('yajurveda') ||
        text.contains('samaveda') ||
        text.contains('atharvaveda')) {
      return ImportContentType.mantra;
    }

    return ImportContentType.auto;
  }

  static String _firstUsefulLine(String text) {
    for (final String line in text.split('\n')) {
      final String cleanedLine = line.trim();

      if (cleanedLine.isEmpty) {
        continue;
      }

      final bool isOnlyPageNumber = RegExp(
        r'^(page\s*)?\d+$',
        caseSensitive: false,
      ).hasMatch(cleanedLine);

      if (isOnlyPageNumber) {
        continue;
      }

      return cleanedLine;
    }

    return 'Untitled PDF Section';
  }

  static String _bodyWithoutTitle(String text, String title) {
    final List<String> lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    if (lines.isNotEmpty && lines.first == title) {
      return lines.skip(1).join('\n').trim();
    }

    return lines.join('\n').trim();
  }

  static String? _extractDateText(String text) {
    final List<RegExp> patterns = [
      RegExp(r'\b\d{4}-\d{2}-\d{2}\b'),
      RegExp(r'\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b'),
      RegExp(
        r'\b\d{1,2}\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{4}\b',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{1,2},?\s+\d{4}\b',
        caseSensitive: false,
      ),
    ];

    for (final RegExp pattern in patterns) {
      final RegExpMatch? match = pattern.firstMatch(text);

      if (match != null) {
        return match.group(0);
      }
    }

    return null;
  }

  static String _normalizeTypeName(String value) {
    return value
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll('-', '')
        .replaceAll(' ', '');
  }

  static String _readString(Map<String, dynamic> data, List<String> keys) {
    for (final String key in keys) {
      final Object? value = data[key];

      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    return '';
  }

  static bool _hasAny(Map<String, dynamic> data, List<String> keys) {
    for (final String key in keys) {
      final Object? value = data[key];

      if (value == null) {
        continue;
      }

      if (value is String && value.trim().isEmpty) {
        continue;
      }

      return true;
    }

    return false;
  }
}
